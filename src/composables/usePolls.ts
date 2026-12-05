import { supabase } from '@/database/supabaseClient'
import type { Tables } from '@/database/supabaseTypes'
import type { Poll } from '@/types/pollTypes'

type PollRow = Tables<'polls'>
type PollOptionRow = Tables<'poll_options'>

/** Active polls as raw DB rows — for Nominations view */
export async function fetchActivePolls(): Promise<PollRow[]> {
	const { data } = await supabase
		.from('polls')
		.select('*')
		.eq('active', true)
		.throwOnError()
	return data
}

/** Active polls with nested options — for AdminPage */
export async function fetchActivePollsWithOptions(): Promise<Poll[]> {
	const { data } = await supabase
		.from('polls')
		.select('id, question, poll_options!inner (id, text)')
		.eq('active', true)
		.throwOnError()

	return data.map((poll, _) => ({
		id: poll.id,
		question: poll.question,
		options: poll.poll_options.map((option, index) => ({
			...option,
			order: index
		}))
	}))
}

/** Options for a single poll — for Poll component */
export async function fetchPollOptions(
	pollId: string
): Promise<PollOptionRow[]> {
	const { data } = await supabase
		.from('poll_options')
		.select('*')
		.eq('poll_id', pollId)
		.throwOnError()
	return data
}
