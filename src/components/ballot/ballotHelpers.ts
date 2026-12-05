import type { Tables } from '@/database/supabaseTypes'
import type { FilmTone, FilmVM, MemberVM } from '@/types/film'

type Profile = Pick<Tables<'users'>, 'id' | 'display_name' | 'headshot_url'>

export function asMember(profile: Profile | null | undefined, id: string): MemberVM {
	return { id, name: profile?.display_name?.trim() || 'A club member', headshotUrl: profile?.headshot_url }
}

export function asFilm(movie: Tables<'movies'> | null, id: string, title: string): FilmVM {
	const tone = movie?.tone
	const filmTone: FilmTone | null = tone === 'red' || tone === 'gold' || tone === 'teal' || tone === 'ink' ? tone : null
	return {
		id: movie?.id ?? id,
		title: movie?.title ?? title,
		year: movie?.year,
		director: movie?.director,
		runtimeMinutes: movie?.runtime_minutes,
		backdropPath: movie?.backdrop_path,
		posterPath: movie?.poster_path,
		tone: filmTone,
		dominantColor: movie?.dominant_color,
	}
}

export function joinNames(names: string[]): string {
	if (names.length < 2) return names[0] ?? ''
	if (names.length === 2) return `${names[0]} and ${names[1]}`
	return `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`
}

export function errorMessage(error: unknown): string {
	return typeof error === 'object' && error !== null && 'message' in error && typeof error.message === 'string'
		? error.message : 'Something went wrong. Please try again.'
}

function partsAt(value: string | Date, timeZone: string, options: Intl.DateTimeFormatOptions) {
	return new Intl.DateTimeFormat('en-US', { ...options, timeZone }).formatToParts(new Date(value))
}

function part(parts: Intl.DateTimeFormatPart[], type: Intl.DateTimeFormatPartTypes): string {
	return parts.find(item => item.type === type)?.value ?? ''
}

export function weekdayAt(value: string, timeZone: string): string {
	return part(partsAt(value, timeZone, { weekday: 'long' }), 'weekday')
}

export function dayAndTime(value: string, timeZone: string): string {
	const parts = partsAt(value, timeZone, { weekday: 'long', hour: 'numeric', minute: '2-digit', hour12: true })
	const minute = part(parts, 'minute')
	return `${part(parts, 'weekday')} at ${part(parts, 'hour')}${minute && minute !== '00' ? `:${minute}` : ''}`
}

export function dateAndTime(value: string, timeZone: string): string {
	const date = new Intl.DateTimeFormat('en-US', { month: 'long', day: 'numeric', year: 'numeric', timeZone }).format(new Date(value))
	return `${dayAndTime(value, timeZone)}, ${date}`
}

// Calendar arithmetic is done on local calendar dates, not by adding 168 hours:
// that keeps a weekly club night on the same day across DST transitions.
export function upcomingRotationDates(
	weekday: number | null,
	screeningTime: string | null,
	timeZone: string,
	count: number,
	nextScreeningAt?: string | null,
): string[] {
	if (weekday === null) return []
	const anchor = nextScreeningAt ? new Date(nextScreeningAt) : new Date()
	const parts = partsAt(anchor, timeZone, { year: 'numeric', month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
	const date = new Date(Date.UTC(Number(part(parts, 'year')), Number(part(parts, 'month')) - 1, Number(part(parts, 'day'))))
	let days = (weekday - date.getUTCDay() + 7) % 7
	if (days === 0) {
		if (nextScreeningAt) {
			days = 7
		} else {
			const [hour, minute] = (screeningTime ?? '20:00').split(':').map(Number)
			const currentMinutes = Number(part(parts, 'hour')) * 60 + Number(part(parts, 'minute'))
			if (currentMinutes >= hour * 60 + minute) days = 7
		}
	}
	date.setUTCDate(date.getUTCDate() + days)
	const formatter = new Intl.DateTimeFormat('en-US', { weekday: 'short', month: 'short', day: 'numeric', timeZone: 'UTC' })
	return Array.from({ length: count }, (_, index) => {
		const night = new Date(date)
		night.setUTCDate(date.getUTCDate() + index * 7)
		return formatter.format(night)
	})
}
