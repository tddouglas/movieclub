import type { SupabaseClient } from 'npm:@supabase/supabase-js@2.48.1'
import jpeg from 'npm:jpeg-js@0.4.4'

type FilmTone = 'red' | 'gold' | 'teal' | 'ink'

export interface MovieRow {
	id: string
	created_at: string
	tmdb_id: number | null
	title: string
	year: number | null
	director: string | null
	runtime_minutes: number | null
	backdrop_path: string | null
	poster_path: string | null
	overview: string | null
	dominant_color: string | null
	tone: string | null
}

type MovieMetadata = Omit<MovieRow, 'id' | 'created_at'>

interface TmdbMovie {
	id: number
	title: string
	original_title?: string
	release_date?: string
	backdrop_path: string | null
	poster_path: string | null
	popularity?: number
	adult?: boolean
}

type TmdbMultiHit = (TmdbMovie & { media_type: 'movie' })
	| { media_type: 'person'; id: number; name: string; original_name?: string }
	| { media_type: 'tv' }

interface TmdbDetails extends TmdbMovie {
	overview: string
	runtime: number | null
	credits?: { crew: { job: string; name: string }[] }
}

interface TmdbSearch<T> {
	results: T[]
}

export class TmdbError extends Error {
	constructor(message: string, readonly status: number) {
		super(message)
	}
}

export async function tmdbFetch<T>(path: string, params?: Record<string, string | number | undefined>): Promise<T> {
	const token = Deno.env.get('TMDB_READ_TOKEN')?.trim()
	if (!token) throw new TmdbError('TMDB is not configured.', 503)
	const url = new URL(`https://api.themoviedb.org/3${path}`)
	for (const [key, value] of Object.entries(params ?? {})) {
		if (value != null) url.searchParams.set(key, String(value))
	}
	const headers = new Headers({ accept: 'application/json' })
	if (/^[\w-]+\.[\w-]+\.[\w-]+$/.test(token)) headers.set('Authorization', `Bearer ${token}`)
	else url.searchParams.set('api_key', token)

	let response: Response
	try {
		response = await fetch(url, { headers, redirect: 'error', signal: AbortSignal.timeout(8000) })
	} catch {
		throw new TmdbError('Could not reach TMDB. Try again in a moment.', 502)
	}
	if (response.status === 404) throw new TmdbError('TMDB could not find that film.', 404)
	if (response.status === 429) throw new TmdbError('TMDB is getting too many requests. Try again in a moment.', 429)
	if (!response.ok) throw new TmdbError('TMDB could not answer that request.', 502)
	return await response.json() as T
}

function releaseYear(movie: TmdbMovie): number | undefined {
	const year = Number(movie.release_date?.slice(0, 4))
	return year || undefined
}

export async function searchTmdb(query: string) {
	const { results } = await tmdbFetch<TmdbSearch<TmdbMultiHit>>('/search/multi', { query, include_adult: 'false' })
	const title = normalizedTitle(query)
	let films: TmdbMovie[] = []
	const namesakes: number[] = []
	for (const hit of results) {
		if (hit.media_type === 'movie') films.push(hit)
		else if (hit.media_type === 'person' && (normalizedTitle(hit.name) === title || normalizedTitle(hit.original_name ?? '') === title)) namesakes.push(hit.id)
	}
	// Searching a director's name lists their films. TMDB files some directors under Writing or Acting, so check credits rather than department.
	for (const personId of namesakes.slice(0, 2)) {
		const { crew } = await tmdbFetch<{ crew: (TmdbMovie & { job: string })[] }>(`/person/${personId}/movie_credits`)
		const directed = crew.filter(movie => movie.job === 'Director' && !movie.adult)
			.sort((a, b) => (b.popularity ?? 0) - (a.popularity ?? 0))
		if (!directed.length) continue
		// A film can share its title with a director's name (Ed Wood). Keep that film first.
		films = [...films.filter(movie => normalizedTitle(movie.title) === title), ...directed]
		break
	}
	const seen = new Set<number>()
	return films.filter(movie => !seen.has(movie.id) && seen.add(movie.id)).slice(0, 8).map(movie => ({
		tmdbId: movie.id,
		title: movie.title,
		year: releaseYear(movie),
		backdropPath: movie.backdrop_path ?? undefined,
		posterPath: movie.poster_path ?? undefined,
	}))
}

function normalizedTitle(title: string) {
	return title.normalize('NFKD').toLowerCase().replace(/&/g, 'and').replace(/[^\p{L}\p{N}]/gu, '')
}

export async function matchTitle(title: string, year?: number): Promise<number | null> {
	const match = normalizedTitle(title)
	if (!match) return null
	const search = (filterYear?: number) => tmdbFetch<TmdbSearch<TmdbMovie>>('/search/movie', { query: title, year: filterYear, include_adult: 'false' })
	const sameTitle = (movie: TmdbMovie) => normalizedTitle(movie.title) === match || normalizedTitle(movie.original_title ?? '') === match

	const { results } = await search(year)
	const exact = results.find(movie => sameTitle(movie) && (year == null || releaseYear(movie) === year))
	if (exact || year == null) return exact?.id ?? null
	// Festival and general release years, or a member's typo, can be a year off. Accept that only for an identical title.
	const { results: anyYear } = await search()
	return anyYear.find(movie => sameTitle(movie) && Math.abs((releaseYear(movie) ?? Infinity) - year) <= 1)?.id ?? null
}

const toneHues = { red: 357, gold: 42, teal: 173 } as const

// Muted films are ink; anything with real color takes the nearest of red, gold and teal.
function toneFor(r: number, g: number, b: number): FilmTone {
	const max = Math.max(r, g, b)
	const min = Math.min(r, g, b)
	const delta = max - min
	if (delta === 0) return 'ink'
	const saturation = delta / (255 - Math.abs(max + min - 255))
	if (saturation < 0.25) return 'ink'
	const hue = (60 * (max === r ? (g - b) / delta : max === g ? 2 + (b - r) / delta : 4 + (r - g) / delta) + 360) % 360
	let tone: FilmTone = 'red'
	let nearest = 360
	for (const [candidate, reference] of Object.entries(toneHues) as [Exclude<FilmTone, 'ink'>, number][]) {
		const diff = Math.abs(hue - reference)
		const distance = Math.min(diff, 360 - diff)
		if (distance < nearest) {
			tone = candidate
			nearest = distance
		}
	}
	return tone
}

async function backdropColor(path: string | null): Promise<{ dominant_color: string | null; tone: FilmTone | null }> {
	const missing = { dominant_color: null, tone: null }
	if (!path) return missing
	try {
		const response = await fetch(`https://image.tmdb.org/t/p/w300${path}`, { signal: AbortSignal.timeout(5000) })
		if (!response.ok) return missing
		const { data } = jpeg.decode(new Uint8Array(await response.arrayBuffer()), {
			useTArray: true, maxResolutionInMP: 1, maxMemoryUsageInMB: 16,
		})
		let r = 0, g = 0, b = 0, count = 0
		for (let i = 0; i < data.length; i += 4) {
			const red = data[i], green = data[i + 1], blue = data[i + 2]
			const max = Math.max(red, green, blue)
			const min = Math.min(red, green, blue)
			const chroma = max - min
			const lightness = max + min
			if (lightness < 102 || lightness > 418 || chroma < 24 || chroma / Math.min(lightness, 510 - lightness) < 0.25) continue
			r += red
			g += green
			b += blue
			count++
		}
		if (!count) return missing
		const rgb = [r, g, b].map(sum => Math.round(sum / count)) as [number, number, number]
		return { dominant_color: `#${rgb.map(channel => channel.toString(16).padStart(2, '0')).join('')}`, tone: toneFor(...rgb) }
	} catch {
		return missing
	}
}

export async function movieMetadata(tmdbId: number): Promise<MovieMetadata> {
	const movie = await tmdbFetch<TmdbDetails>(`/movie/${tmdbId}`, { append_to_response: 'credits' })
	const directors = movie.credits?.crew.filter(person => person.job === 'Director').map(person => person.name)
	return {
		tmdb_id: tmdbId,
		title: movie.title,
		year: releaseYear(movie) ?? null,
		director: directors?.length ? [...new Set(directors)].join(', ') : null,
		runtime_minutes: movie.runtime || null,
		backdrop_path: movie.backdrop_path,
		poster_path: movie.poster_path,
		overview: movie.overview,
		...await backdropColor(movie.backdrop_path),
	}
}

export async function catalogMovie(client: SupabaseClient, tmdbId: number): Promise<MovieRow | null> {
	const { data, error } = await client.from('movies').select('*').eq('tmdb_id', tmdbId).maybeSingle()
	if (error) throw new TmdbError('Could not read the film catalog.', 500)
	return data
}

export async function upsertMovieByTmdbId(admin: SupabaseClient, tmdbId: number): Promise<MovieRow> {
	const cached = await catalogMovie(admin, tmdbId)
	// Seeded catalog entries have basic fields but no overview; hydrate them on first use.
	if (cached?.overview != null) return cached

	const metadata = await movieMetadata(tmdbId)
	const { data, error } = await admin.from('movies').upsert(metadata, { onConflict: 'tmdb_id' }).select().single()
	if (error) throw new TmdbError('Could not save that film.', 500)
	return data
}
