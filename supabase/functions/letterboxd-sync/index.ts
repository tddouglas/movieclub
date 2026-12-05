import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2.48.1'
import { TmdbError, upsertMovieByTmdbId } from '../_shared/tmdb.ts'
import { type Feed, parseFeed } from './feed.ts'
import { downloadPhoto, PhotoError, photoAddress, photoExtension } from './photo.ts'

const cors = {
	'Access-Control-Allow-Origin': '*',
	'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
	'Access-Control-Allow-Methods': 'POST, OPTIONS',
}
const feedLimit = 3_000_000
const lookupBatch = 4
const urlBatch = 20

interface ReviewRow {
	user_id: string
	movie_id: string
	rating: number | null
	body: string
	watched_on: string | null
	source: 'letterboxd'
	source_url: string
}
type SavedReview = Omit<ReviewRow, 'source' | 'user_id'> & { id: string }

class SyncError extends Error {
	constructor(message: string, readonly status: number) {
		super(message)
	}
}

function json(value: unknown, status = 200) {
	return Response.json(value, { status, headers: cors })
}

async function fetchFeed(username: string): Promise<string> {
	let response: Response
	try {
		response = await fetch(`https://letterboxd.com/${encodeURIComponent(username)}/rss/`, {
			headers: { accept: 'application/rss+xml, application/xml;q=0.9', 'user-agent': 'MovieClub/1.0 (review sync)' },
			signal: AbortSignal.timeout(10000),
		})
	} catch {
		throw new SyncError('Could not reach Letterboxd. Try again in a minute.', 502)
	}
	if (response.status === 404) {
		throw new SyncError(`Letterboxd has no member called ${username}. Check the username on your profile.`, 404)
	}
	if (!response.ok) throw new SyncError('Letterboxd didn’t answer. Try again in a minute.', 502)
	if (Number(response.headers.get('content-length')) > feedLimit) throw new SyncError('That Letterboxd feed is too big to read.', 502)
	const xml = await response.text()
	if (xml.length > feedLimit) throw new SyncError('That Letterboxd feed is too big to read.', 502)
	return xml
}

/** Finds or creates each film in the catalog. TMDB not knowing a film just leaves it out. */
async function resolveMovies(admin: SupabaseClient, tmdbIds: number[]): Promise<Map<number, string>> {
	const movies = new Map<number, string>()
	for (let start = 0; start < tmdbIds.length; start += lookupBatch) {
		await Promise.all(tmdbIds.slice(start, start + lookupBatch).map(async (tmdbId) => {
			try {
				movies.set(tmdbId, (await upsertMovieByTmdbId(admin, tmdbId)).id)
			} catch (error) {
				if (!(error instanceof TmdbError) || error.status !== 404) throw error
			}
		}))
	}
	return movies
}

/**
 * Writes the member's own rows through their own client, so row level security keeps the
 * sync from touching anyone else's reviews. A review is identified by its owner and its
 * Letterboxd URL: another member holding the same URL makes no difference.
 */
async function saveReviews(user: SupabaseClient, userId: string, rows: ReviewRow[]) {
	const saved = new Map<string, SavedReview>()
	for (let start = 0; start < rows.length; start += urlBatch) {
		const { data, error } = await user.from('reviews')
			.select('id, movie_id, rating, body, watched_on, source_url')
			.eq('user_id', userId).in('source_url', rows.slice(start, start + urlBatch).map(row => row.source_url))
		if (error) throw new SyncError('Could not read your saved reviews.', 500)
		for (const review of data as SavedReview[]) saved.set(review.source_url, review)
	}

	const fresh: ReviewRow[] = []
	const changed: { id: string; row: ReviewRow }[] = []
	let unchanged = 0
	for (const row of rows) {
		const existing = saved.get(row.source_url)
		if (!existing) fresh.push(row)
		else if (existing.movie_id !== row.movie_id || existing.rating !== row.rating
			|| existing.body !== row.body || existing.watched_on !== row.watched_on) changed.push({ id: existing.id, row })
		else unchanged++
	}

	let imported = 0
	if (fresh.length) {
		// A parallel sync may have added some of these already; ignore those.
		const { data, error } = await user.from('reviews')
			.upsert(fresh, { onConflict: 'user_id,source_url', ignoreDuplicates: true }).select('id')
		if (error) throw new SyncError('Could not save your reviews.', 500)
		imported += data.length
	}
	for (const { id, row } of changed) {
		const { movie_id, rating, body, watched_on } = row
		const { error } = await user.from('reviews').update({ movie_id, rating, body, watched_on }).eq('id', id)
		if (error) throw new SyncError('Could not update your reviews.', 500)
		imported++
	}
	return { imported, unchanged }
}

/** Fetches the photo at a pasted Letterboxd image address and makes it the member's photo. */
async function setPhoto(user: SupabaseClient, admin: SupabaseClient, userId: string, address: unknown) {
	try {
		const { bytes, type } = await downloadPhoto(photoAddress(address))
		const path = `${userId}/letterboxd-${Date.now()}.${photoExtension[type]}`
		const bucket = admin.storage.from('headshots')
		const { error: uploadError } = await bucket.upload(path, bytes, { contentType: type, upsert: false })
		if (uploadError) throw uploadError

		// The file goes up with the service role, but the member's own client attaches it: the RPC checks it is in their folder.
		const { data: earlier, error: attachError } = await user.rpc('set_my_headshot', { object_path: path })
		if (attachError) {
			await bucket.remove([path])
			// set_my_headshot words its refusals for the screen.
			if (['42501', 'PT404', 'P0001'].includes(attachError.code)) {
				throw new PhotoError(attachError.message, attachError.code === '42501' ? 403 : 400)
			}
			throw attachError
		}
		// Earlier files go through the Storage API, which deletes the file as well as its row.
		if (Array.isArray(earlier) && earlier.length) await bucket.remove(earlier)
		return { photo: true }
	} catch (error) {
		if (error instanceof PhotoError) throw error
		console.error('profile photo failed', error)
		throw new PhotoError('Could not save your photo. Try again in a moment.', 500)
	}
}

Deno.serve(async (request) => {
	if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })

	try {
		const token = request.headers.get('Authorization')?.match(/^Bearer (\S+)$/i)?.[1]
		if (!token) return json({ error: 'Sign in first.' }, 401)
		const url = Deno.env.get('SUPABASE_URL')!
		const auth = { persistSession: false, autoRefreshToken: false }
		const user = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
			auth, global: { headers: { Authorization: `Bearer ${token}` } },
		})
		const { data: identity, error: authError } = await user.auth.getUser(token)
		if (authError || !identity.user) return json({ error: 'Sign in first.' }, 401)
		if (request.method !== 'POST') return json({ error: 'Send a POST request.' }, 405)

		// No body is the review sync. { action: 'photo', url } sets the member's photo from a Letterboxd image address.
		const body = await request.json().catch(() => null) as { action?: unknown, url?: unknown } | null
		const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth })
		if (body?.action === 'photo') return json(await setPhoto(user, admin, identity.user.id, body.url))
		if (body?.action !== undefined && body.action !== 'reviews') return json({ error: 'Choose an action.' }, 400)

		const { data: profile, error: profileError } = await user.from('users')
			.select('letterboxd_username').eq('id', identity.user.id).maybeSingle()
		if (profileError) throw new SyncError('Could not read your profile.', 500)
		const username = profile?.letterboxd_username
		if (!username) return json({ error: 'Add your Letterboxd username to your profile first.' }, 400)

		const xml = await fetchFeed(username)
		let feed: Feed
		try {
			feed = parseFeed(xml)
		} catch {
			throw new SyncError('Letterboxd sent something that isn’t a feed. Try again in a minute.', 502)
		}

		const movies = await resolveMovies(admin, [...new Set(feed.reviews.map(review => review.tmdbId))])
		const rows = new Map<string, ReviewRow>()
		let skipped = feed.spoilers
		for (const review of feed.reviews) {
			const movieId = movies.get(review.tmdbId)
			if (!movieId || rows.has(review.url)) {
				skipped++
				continue
			}
			rows.set(review.url, {
				user_id: identity.user.id, movie_id: movieId, rating: review.rating, body: review.body,
				watched_on: review.watchedOn, source: 'letterboxd', source_url: review.url,
			})
		}

		const saved = await saveReviews(user, identity.user.id, [...rows.values()])
		return json({ imported: saved.imported, unchanged: saved.unchanged, skipped })
	} catch (error) {
		if (error instanceof SyncError || error instanceof PhotoError || error instanceof TmdbError) return json({ error: error.message }, error.status)
		console.error('letterboxd-sync failed', error)
		return json({ error: 'Could not sync your reviews. Try again in a moment.' }, 500)
	}
})
