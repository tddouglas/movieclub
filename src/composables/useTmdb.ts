import { FunctionsFetchError, FunctionsHttpError, FunctionsRelayError } from '@supabase/supabase-js'
import { supabase } from '@/database/supabaseClient'
import type { Tables } from '@/database/supabaseTypes'

export type MovieRow = Tables<'movies'>

export interface TmdbResult {
	tmdbId: number
	title: string
	year?: number
	runtimeMinutes?: number
	backdropPath?: string
	posterPath?: string
}

type WatchlistTitle = { title: string; year?: number }
type WatchlistMatch = WatchlistTitle & { movie: MovieRow | null }

async function invoke<T>(body: Record<string, unknown>): Promise<T> {
	const { data, error } = await supabase.functions.invoke<T>('tmdb', { body })
	if (error instanceof FunctionsHttpError) {
		const detail = await error.context.json().catch(() => null) as { error?: string } | null
		throw new Error(detail?.error ?? 'Film lookup failed. Try again in a moment.')
	}
	if (error instanceof FunctionsFetchError || error instanceof FunctionsRelayError) {
		throw new Error('Couldn’t reach film lookup. Check your connection and try again.')
	}
	if (error) throw error
	return data as T
}

export function searchFilms(q: string): Promise<TmdbResult[]> {
	const query = q.trim()
	return query ? invoke<TmdbResult[]>({ action: 'search', query }) : Promise.resolve([])
}

export function ensureMovie(tmdbId: number): Promise<MovieRow> {
	return invoke<MovieRow>({ action: 'movie', tmdb_id: tmdbId })
}

export async function matchWatchlist(rows: WatchlistTitle[]): Promise<WatchlistMatch[]> {
	const matches: WatchlistMatch[] = []
	for (let offset = 0; offset < rows.length; offset += 20) {
		const batch = await invoke<WatchlistMatch[]>({ action: 'match', items: rows.slice(offset, offset + 20) })
		for (const { title, year, movie } of batch) matches.push({ title, year, movie })
	}
	return matches
}

export function imageUrl(path: string, size: 'w92' | 'w300' | 'w780' | 'w1280'): string {
	return `https://image.tmdb.org/t/p/${size}${path}`
}

export function useTmdb() {
	return { searchFilms, ensureMovie, matchWatchlist, imageUrl }
}
