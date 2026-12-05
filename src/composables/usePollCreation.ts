import {supabase} from '@/database/supabaseClient'
import type {PollOption} from '@/types/pollTypes'

export async function createPoll(question: string, options: PollOption[]): Promise<void> {
	const {data: pollData} = await supabase
		.from('polls')
		.insert({question, active: true})
		.select()
		.single()
		.throwOnError()

	for (const option of options) {
		const text = option.text.trim()
		if (text !== '') {
			const {error} = await supabase
				.from('poll_options')
				.insert({poll_id: pollData.id, text: option.text})
			if (error) throw error
		}
	}
}
