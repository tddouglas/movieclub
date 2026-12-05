import {supabase} from '@/database/supabaseClient'
import type {PollVoteCount} from '@/types/pollTypes'

/** Fetch vote counts for a poll using the vote_counts_by_option DB view */
export async function fetchVoteCounts(pollId: string): Promise<PollVoteCount[]> {
	const {data: counts} = await supabase
		.from('vote_counts_by_option')
		.select('poll_option_id, count')
		.eq('poll_id', pollId)
		.throwOnError()

	// Fetch option texts for the returned option IDs
	const optionIds = counts!.map(c => c.poll_option_id)
	const {data: options} = await supabase
		.from('poll_options')
		.select('id, text')
		.in('id', optionIds)
		.throwOnError()

	const textMap = new Map(options!.map(o => [o.id, o.text]))

	return counts!.map(c => ({
		poll_option_id: c.poll_option_id,
		count: c.count,
		text: textMap.get(c.poll_option_id) ?? ''
	}))
}

/** Commit poll closure atomically via Postgres RPC — all-or-nothing */
export async function finalizePollClose(pollId: string, movieTitle: string): Promise<void> {
	const {error} = await supabase.rpc('finalize_poll_close', {
		p_poll_id: pollId,
		p_movie_title: movieTitle
	})
	if (error) throw error
}
