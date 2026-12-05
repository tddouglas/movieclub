import type {RouteLocationRaw} from 'vue-router'
import type {Tables} from '@/database/supabaseTypes'
import {clubMoment} from '@/components/club/clubDate'

export function notificationCopy(item: Tables<'notifications'>, timeZone?: string) {
	const payload = item.payload && typeof item.payload === 'object' && !Array.isArray(item.payload) ? item.payload : {}
	const clubName = typeof payload.club_name === 'string' ? payload.club_name : 'Movieclub'
	const nominator = typeof payload.nominator_name === 'string' ? payload.nominator_name : null
	// Only the nominator's own copy carries sent_by_name: an admin sent the ballot for them.
	const sentBy = typeof payload.sent_by_name === 'string' && payload.nominator_id === item.user_id ? payload.sent_by_name : null
	const reel = typeof payload.reel_number === 'number' ? `Reel ${payload.reel_number}` : null
	const deadline = typeof payload.closes_at === 'string' && timeZone ? clubMoment(payload.closes_at, timeZone) : null
	const screening = typeof payload.screening_at === 'string' && timeZone ? clubMoment(payload.screening_at, timeZone) : null
	const location = typeof payload.location === 'string' ? payload.location : null
	const movie = typeof payload.movie_title === 'string' ? payload.movie_title : null
	const result: RouteLocationRaw = typeof payload.poll_id === 'string'
		? {name: 'ballot-result', params: {pollId: payload.poll_id}}
		: {name: 'ballot'}
	let text: string
	let to: RouteLocationRaw

	switch (item.kind) {
		case 'ballot_open': {
			const opened = sentBy ? `${sentBy} sent your picks` : nominator ? `${nominator} sent the ballot` : 'The ballot is open'
			text = `${opened}${reel ? ` for ${reel}` : ''}.${deadline ? ` Voting closes ${deadline}.` : ''}`
			to = {name: 'ballot'}
			break
		}
		case 'ballot_closing':
			text = `Voting${reel ? ` for ${reel}` : ''} closes ${deadline ?? 'soon'}. You haven’t voted yet.`
			to = {name: 'ballot'}
			break
		case 'winner':
			text = movie ? `${movie} is ${reel ? `the feature for ${reel}` : 'the feature'}.` : 'The club picked a feature.'
			to = result
			break
		case 'tie_break':
			text = reel ? `${reel} ended in a tie. The ballot needs a tiebreaker.` : 'The ballot ended in a tie. It needs a tiebreaker.'
			to = result
			break
		case 'your_turn':
			text = typeof payload.previous_reel_number === 'number'
				? `You’re picking films for Reel ${payload.previous_reel_number + 1}.` : 'You’re up next to pick the films.'
			to = {name: 'nominate'}
			break
		case 'rsvp_reminder':
			text = `${movie ?? reel ?? 'The next screening'}${screening ? ` is ${screening}${location ? ` at ${location}` : ''}.` : ' is coming up.'} Are you in?`
			to = {name: 'schedule'}
			break
		default:
			text = 'There’s an update from your club.'
			to = {name: 'club'}
	}
	return {text, to, clubName}
}
