import type { MovieRow, TmdbResult } from '@/composables/useTmdb'
import type { FilmVM } from '@/types/film'

export type ScheduleDefaults = { closes_at: string; screening_at: string | null; location: string | null }

export function draftFilm(movie: MovieRow): FilmVM {
	return {
		id: movie.id,
		title: movie.title,
		year: movie.year,
		backdropPath: movie.backdrop_path,
		posterPath: movie.poster_path,
		tone: movie.tone === 'red' || movie.tone === 'gold' || movie.tone === 'teal' || movie.tone === 'ink' ? movie.tone : undefined,
		dominantColor: movie.dominant_color ?? null,
		director: movie.director,
		runtimeMinutes: movie.runtime_minutes,
	}
}

export function searchFilm(hit: TmdbResult): FilmVM {
	return { ...hit, id: `tmdb-${hit.tmdbId}` }
}

export function runtimeLabel(minutes?: number | null): string | undefined {
	if (!minutes) return
	const hours = Math.floor(minutes / 60)
	const remainder = minutes % 60
	return [hours && `${hours}h`, remainder && `${remainder}m`].filter(Boolean).join(' ')
}

// Drops AM/PM, as the design reference ("Thursday at 6") and the ballot screen do.
export function clubDateTimeLabel(iso: string, timeZone: string, showDate = false): string {
	const date = new Date(iso)
	const day = new Intl.DateTimeFormat('en-US', {
		timeZone, weekday: 'long', ...(showDate ? { month: 'short', day: 'numeric' } : {}),
	}).format(date)
	const parts = new Intl.DateTimeFormat('en-US', { timeZone, hour: 'numeric', minute: '2-digit', hour12: true }).formatToParts(date)
	const hour = parts.find(part => part.type === 'hour')?.value
	const minutes = parts.find(part => part.type === 'minute')?.value
	return `${day} at ${hour}${minutes === '00' ? '' : `:${minutes}`}`
}

const numberWords = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve']

export function countWord(count: number): string {
	return numberWords[count] ?? String(count)
}

export function clubInputValue(iso: string | null, timeZone: string): string {
	if (!iso) return ''
	const parts = new Intl.DateTimeFormat('en-CA', {
		timeZone, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
	}).formatToParts(new Date(iso))
	const values = Object.fromEntries(parts.map(part => [part.type, part.value]))
	return `${values.year}-${values.month}-${values.day}T${values.hour}:${values.minute}`
}

export function clubInputToIso(value: string, timeZone: string, carryAcrossGap = false): string | null {
	const wallTime = Date.parse(`${value}Z`)
	if (!Number.isFinite(wallTime)) return null
	// PostgreSQL uses the post-transition offset in a fold, and the pre-transition offset in a gap.
	const dayMs = 24 * 60 * 60 * 1000
	let candidate = ''
	for (const reference of [wallTime + dayMs, wallTime - dayMs]) {
		const offset = Date.parse(`${clubInputValue(new Date(reference).toISOString(), timeZone)}Z`) - reference
		candidate = new Date(wallTime - offset).toISOString()
		if (clubInputValue(candidate, timeZone) === value) return candidate
	}
	return carryAcrossGap ? candidate : null
}

export function nextClubScreening(closesAt: string, settings: { timezone: string; screening_weekday: number | null; screening_time: string | null }): string | null {
	const { timezone, screening_weekday, screening_time } = settings
	if (screening_weekday == null) return null
	const after = clubInputValue(closesAt, timezone)
	const day = new Date(`${after.slice(0, 10)}T00:00Z`)
	const time = (screening_time ?? '20:00').slice(0, 5)
	day.setUTCDate(day.getUTCDate() + (screening_weekday - day.getUTCDay() + 7) % 7)
	if (`${day.toISOString().slice(0, 10)}T${time}` <= after) day.setUTCDate(day.getUTCDate() + 7)
	return clubInputToIso(`${day.toISOString().slice(0, 10)}T${time}`, timezone, true)
}
