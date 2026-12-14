import {ref, shallowRef} from 'vue'
import {supabase} from '@/database/supabaseClient'
import type {Json} from '@/database/supabaseTypes'
import type {FilmTone} from '@/types/film'

export interface StatsFilm {
	id: string
	title: string
	backdrop_path: string | null
	tone: FilmTone | null
	dominant_color: string | null
}

export interface MemberStats {
	nights: number
	missed: number
	attendance_pct: number
	current_streak: number
	picks_won: number
	picks_total: number
	last_nights: {session_id: string, reel_number: number, attended: boolean, film: StatsFilm | null}[]
	longest_sit: {title: string, runtime_minutes: number} | null
	top_nominated_director: {director: string, count: number} | null
	fell_asleep: {id: string, session_id: string, logged_by: string | null, created_at: string, reel_number: number, film: StatsFilm | null}[]
	color_script: {title: string, dominant_color: string | null, tone: FilmTone | null}[]
	latest_review: {body: string | null, rating: number | null, movie: StatsFilm, reel_number: number | null, source_url: string | null, watched_on: string | null} | null
	joined_at: string
	club_name: string
}

type Profile = {id: string, display_name: string | null, letterboxd_username: string | null, headshot_url: string | null}
type Upcoming = {date: string, screening_at: string | null}

// A link with anything else in it names nobody, so the database never sees it.
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function isNullableString(value: unknown): value is string | null {
	return value === null || typeof value === 'string'
}

function isTone(value: unknown): value is FilmTone | null {
	return value === null || value === 'red' || value === 'gold' || value === 'teal' || value === 'ink'
}

function isFilm(value: Json | undefined): value is Json & StatsFilm {
	return typeof value === 'object' && value !== null && !Array.isArray(value)
		&& typeof value.id === 'string' && typeof value.title === 'string'
		&& isNullableString(value.backdrop_path) && isTone(value.tone) && isNullableString(value.dominant_color)
}

function isMemberStats(value: Json): value is Json & MemberStats {
	if (typeof value !== 'object' || value === null || Array.isArray(value)) return false
	if (typeof value.nights !== 'number' || typeof value.missed !== 'number'
		|| typeof value.attendance_pct !== 'number' || typeof value.current_streak !== 'number'
		|| typeof value.picks_won !== 'number' || typeof value.picks_total !== 'number'
		|| typeof value.joined_at !== 'string' || typeof value.club_name !== 'string') return false
	if (!Array.isArray(value.last_nights) || !value.last_nights.every(night => typeof night === 'object'
		&& night !== null && !Array.isArray(night) && typeof night.session_id === 'string'
		&& typeof night.reel_number === 'number' && typeof night.attended === 'boolean'
		&& (night.film === null || isFilm(night.film)))) return false
	const sit = value.longest_sit
	if (sit !== null && (typeof sit !== 'object' || !sit || Array.isArray(sit)
		|| typeof sit.title !== 'string' || typeof sit.runtime_minutes !== 'number')) return false
	const director = value.top_nominated_director
	if (director !== null && (typeof director !== 'object' || !director || Array.isArray(director)
		|| typeof director.director !== 'string' || typeof director.count !== 'number')) return false
	if (!Array.isArray(value.fell_asleep) || !value.fell_asleep.every(nap => typeof nap === 'object'
		&& nap !== null && !Array.isArray(nap) && typeof nap.id === 'string' && typeof nap.session_id === 'string'
		&& isNullableString(nap.logged_by) && typeof nap.created_at === 'string' && typeof nap.reel_number === 'number'
		&& (nap.film === null || isFilm(nap.film)))) return false
	if (!Array.isArray(value.color_script) || !value.color_script.every(film => typeof film === 'object'
		&& film !== null && !Array.isArray(film) && typeof film.title === 'string'
		&& isNullableString(film.dominant_color) && isTone(film.tone))) return false
	const review = value.latest_review
	return review === null || (typeof review === 'object' && review !== null && !Array.isArray(review)
		&& isNullableString(review.body) && (review.rating === null || typeof review.rating === 'number')
		&& isFilm(review.movie) && (review.reel_number === null || typeof review.reel_number === 'number')
		&& isNullableString(review.source_url) && isNullableString(review.watched_on))
}

export function useMemberStats() {
	const stats = shallowRef<MemberStats | null>(null)
	const profile = shallowRef<Profile | null>(null)
	const upcoming = shallowRef<Upcoming | null>(null)
	const loading = ref(false)
	const error = ref('')
	let request = 0

	function clear() {
		request++
		stats.value = null
		profile.value = null
		upcoming.value = null
		loading.value = false
		error.value = ''
	}

	async function fetchStats(clubId: string, userId: string, timeZone: string) {
		if (!UUID.test(userId)) throw new Error('That member could not be found.')
		const [result, person] = await Promise.all([
			supabase.rpc('member_stats', {club_id: clubId, user_id: userId}),
			supabase.from('users').select('id, display_name, letterboxd_username, headshot_url').eq('id', userId).maybeSingle(),
		])
		if (result.error) throw result.error
		if (person.error) throw person.error
		if (!person.data) throw new Error('That member could not be found.')
		if (!isMemberStats(result.data)) throw new Error('The member stats could not be read.')
		const value = result.data
		let next: Upcoming | null = null
		// Someone with no nights yet is told when their first one is.
		if (!value.nights) {
			const parts = new Intl.DateTimeFormat('en-US', {timeZone, year: 'numeric', month: '2-digit', day: '2-digit'}).formatToParts(new Date())
			const part = (name: string) => parts.find(item => item.type === name)?.value ?? ''
			const today = `${part('year')}-${part('month')}-${part('day')}`
			const sessions = await supabase.from('club_sessions').select('date, screening_at')
				.eq('club_id', clubId).gte('date', today).order('date').limit(20)
			if (sessions.error) throw sessions.error
			next = sessions.data.find(session => !session.screening_at || Date.parse(session.screening_at) > Date.now()) ?? null
		}
		return {value, person: person.data, next}
	}

	/** Empties the page and shows the loading state until this member's stats arrive. */
	async function load(clubId: string, userId: string, timeZone: string) {
		clear()
		const current = request
		loading.value = true
		try {
			const result = await fetchStats(clubId, userId, timeZone)
			if (current !== request) return
			profile.value = result.person
			stats.value = result.value
			upcoming.value = result.next
		} catch (caught) {
			if (current === request) {
				error.value = caught && typeof caught === 'object' && 'message' in caught && typeof caught.message === 'string'
					? caught.message : 'Could not load these stats.'
			}
		} finally {
			if (current === request) loading.value = false
		}
	}

	/** Fetches again while the current numbers stay on screen, so the page doesn't jump. Rejects when it fails. */
	async function refresh(clubId: string, userId: string, timeZone: string) {
		const current = ++request
		const result = await fetchStats(clubId, userId, timeZone)
		if (current !== request) return
		profile.value = result.person
		stats.value = result.value
		upcoming.value = result.next
	}

	return {stats, profile, upcoming, loading, error, load, refresh, clear}
}
