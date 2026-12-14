import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2.48.1'
import { catalogMovie, matchTitle, movieMetadata, searchTmdb, TmdbError, tmdbFetch, upsertMovieByTmdbId } from '../_shared/tmdb.ts'

const cors = {
	'Access-Control-Allow-Origin': '*',
	'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
	'Access-Control-Allow-Methods': 'POST, OPTIONS',
}
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const batchLimit = 20
const concurrency = 3

type Title = { title: string; year?: number }
type LegacyMovie = { id: string; title: string; year: number | null }

function json(value: unknown, status = 200) {
	return Response.json(value, { status, headers: cors })
}

function text(value: unknown, max: number): string | undefined {
	if (typeof value !== 'string') return undefined
	const trimmed = value.trim()
	return trimmed && trimmed.length <= max ? trimmed : undefined
}

// TMDB tolerates short bursts. Three lookups at a time keeps long batches quick without hammering it.
async function mapLimit<T, R>(items: readonly T[], run: (item: T) => Promise<R>): Promise<R[]> {
	const results = new Array<R>(items.length)
	let next = 0
	let failed = false
	await Promise.all(Array.from({ length: Math.min(concurrency, items.length) }, async () => {
		while (!failed && next < items.length) {
			const index = next++
			try {
				results[index] = await run(items[index])
			} catch (error) {
				failed = true
				throw error
			}
		}
	}))
	return results
}

function titles(items: unknown): Title[] {
	if (!Array.isArray(items)) throw new TmdbError('Send a list of films to match.', 400)
	if (items.length > batchLimit) throw new TmdbError(`Send at most ${batchLimit} films at a time.`, 400)
	return items.map((item: Partial<Title> | null) => {
		const title = text(item?.title, 250)
		const year = item?.year
		if (!title || (year != null && (!Number.isInteger(year) || year < 1 || year > 9999))) {
			throw new TmdbError('Each film needs a title and, if known, a release year.', 400)
		}
		return { title, year: year ?? undefined }
	})
}

async function search(user: SupabaseClient, query: string) {
	const hits = await searchTmdb(query)
	if (!hits.length) return hits
	const { data, error } = await user.from('movies').select('tmdb_id, runtime_minutes').in('tmdb_id', hits.map(hit => hit.tmdbId))
	if (error) throw new TmdbError('Could not read the film catalog.', 500)
	const runtimes = new Map<number, number | null>(data.map(row => [row.tmdb_id, row.runtime_minutes]))
	const missing = hits.filter(hit => !runtimes.has(hit.tmdbId))
	// Search doesn't return runtimes. Look them up for visible hits only, without writing them to the catalog.
	await mapLimit(missing, async ({ tmdbId }) => {
		try {
			const { runtime } = await tmdbFetch<{ runtime: number | null }>(`/movie/${tmdbId}`)
			runtimes.set(tmdbId, runtime)
		} catch {
			// The title is still useful if TMDB doesn't have its runtime.
		}
	})
	return hits.map(hit => ({ ...hit, runtimeMinutes: runtimes.get(hit.tmdbId) || undefined }))
}

function match(admin: SupabaseClient, items: Title[]) {
	return mapLimit(items, async (item) => {
		const tmdbId = await matchTitle(item.title, item.year)
		const movie = tmdbId == null ? null : await upsertMovieByTmdbId(admin, tmdbId)
		return { ...item, tmdbId, movie }
	})
}

async function legacyFilms(user: SupabaseClient, clubId: string) {
	const movies = new Map<string, LegacyMovie>()
	const size = 200
	for (let from = 0, sessionsDone = false, optionsDone = false; !sessionsDone || !optionsDone; from += size) {
		if (!sessionsDone) {
			const { data, error } = await user.from('club_sessions')
				.select('movie:movies!fk_club_sessions_movie!inner(id, title, year)')
				.eq('club_id', clubId).is('movie.tmdb_id', null).order('id').range(from, from + size - 1)
			if (error) throw new TmdbError('Could not read this club’s screenings.', 500)
			for (const { movie } of data as unknown as { movie: LegacyMovie }[]) movies.set(movie.id, movie)
			sessionsDone = data.length < size
		}
		if (!optionsDone) {
			const { data, error } = await user.from('poll_options')
				.select('movie:movies!poll_options_movie_id_fkey!inner(id, title, year), poll:polls!fk_poll_options_poll!inner(club_id)')
				.eq('poll.club_id', clubId).is('movie.tmdb_id', null).order('id').range(from, from + size - 1)
			if (error) throw new TmdbError('Could not read this club’s ballot picks.', 500)
			for (const { movie } of data as unknown as { movie: LegacyMovie }[]) movies.set(movie.id, movie)
			optionsDone = data.length < size
		}
	}
	return movies.values()
}

async function linkLegacyFilm(admin: SupabaseClient, clubId: string, legacy: LegacyMovie, tmdbId: number) {
	if (!await catalogMovie(admin, tmdbId)) {
		// Nobody has used this TMDB film yet, so the past film keeps its id and takes on the TMDB identity.
		const { error } = await admin.from('movies').update(await movieMetadata(tmdbId)).eq('id', legacy.id).is('tmdb_id', null)
		if (!error) return
		if (error.code !== '23505') throw new TmdbError('Could not update a past film.', 500)
	}

	// The catalog already has this film, from an import or a newer pick. Point this club's history at it so reviews and stats line up.
	const { id } = await upsertMovieByTmdbId(admin, tmdbId)
	const { error: sessionError } = await admin.from('club_sessions')
		.update({ winning_movie_id: id }).eq('club_id', clubId).eq('winning_movie_id', legacy.id)
	if (sessionError) throw new TmdbError('Could not update a past screening.', 500)
	const { data: options, error: optionError } = await admin.from('poll_options')
		.select('id, poll:polls!fk_poll_options_poll!inner(club_id)').eq('movie_id', legacy.id).eq('poll.club_id', clubId)
	if (optionError) throw new TmdbError('Could not read a past ballot.', 500)
	for (const option of options) {
		const { error } = await admin.from('poll_options').update({ movie_id: id }).eq('id', option.id)
		// A ballot that already lists the catalog film keeps its older option as it was.
		if (error && error.code !== '23505') throw new TmdbError('Could not update a past ballot.', 500)
	}
}

async function matchMissing(user: SupabaseClient, admin: SupabaseClient, clubId: string) {
	const { data: allowed, error } = await user.rpc('is_club_admin', { club_id: clubId })
	if (error) throw new TmdbError(error.message, 500)
	if (!allowed) throw new TmdbError('Only a club admin can match past films.', 403)

	const films = [...await legacyFilms(user, clubId)]
	const linked = await mapLimit(films, async (legacy) => {
		const tmdbId = await matchTitle(legacy.title, legacy.year ?? undefined)
		if (tmdbId == null) return false
		await linkLegacyFilm(admin, clubId, legacy, tmdbId)
		return true
	})
	return { matched: linked.filter(Boolean).length, unmatched: films.filter((_, index) => !linked[index]).map(film => film.title) }
}

Deno.serve(async (request) => {
	if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })

	try {
		const token = request.headers.get('Authorization')?.match(/^Bearer (\S+)$/i)?.[1]
		if (!token) return json({ error: 'Sign in to look up films.' }, 401)
		const url = Deno.env.get('SUPABASE_URL')!
		const auth = { persistSession: false, autoRefreshToken: false }
		const user = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
			auth, global: { headers: { Authorization: `Bearer ${token}` } },
		})
		const { data: identity, error: authError } = await user.auth.getUser(token)
		if (authError || !identity.user) return json({ error: 'Sign in to look up films.' }, 401)
		if (request.method !== 'POST') return json({ error: 'Send a POST request.' }, 405)

		const body = await request.json().catch(() => null) as Record<string, unknown> | null
		if (body?.action === 'search') {
			const query = text(body.query, 200)
			return json(query ? await search(user, query) : [])
		}
		const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth })
		switch (body?.action) {
			case 'movie': {
				const id = body.tmdb_id
				if (typeof id !== 'number' || !Number.isInteger(id) || id <= 0 || id > 2147483647) {
					return json({ error: 'Choose a film from TMDB.' }, 400)
				}
				return json(await upsertMovieByTmdbId(admin, id))
			}
			case 'match':
				return json(await match(admin, titles(body.items)))
			case 'match_missing': {
				const clubId = body.club_id
				if (typeof clubId !== 'string' || !uuid.test(clubId)) return json({ error: 'Choose a club first.' }, 400)
				return json(await matchMissing(user, admin, clubId))
			}
			default:
				return json({ error: 'Choose a TMDB action.' }, 400)
		}
	} catch (error) {
		if (error instanceof TmdbError) return json({ error: error.message }, error.status)
		console.error('tmdb function failed', error)
		return json({ error: 'Could not look up films. Try again in a moment.' }, 500)
	}
})
