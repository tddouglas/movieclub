import {supabase} from '@/database/supabaseClient'
import type {PollOption} from '@/types/pollTypes'

export async function updatePoll(
	pollId: string,
	newQuestion: string,
	originalQuestion: string,
	updatedOptions: PollOption[],
	originalOptions: PollOption[]
): Promise<boolean> {
	let updateOccurred = false

	if (newQuestion !== originalQuestion) {
		await supabase
			.from('polls')
			.update({question: newQuestion})
			.eq('id', pollId)
			.throwOnError()
		updateOccurred = true
	}

	const originalOptionMap = new Map(originalOptions.map(o => [o.id, o.text]))

	for (const option of updatedOptions) {
		const originalText = originalOptionMap.get(option.id)

		if (option.text && !originalText) {
			await supabase.from('poll_options').insert({poll_id: pollId, text: option.text})
			updateOccurred = true
		} else if (option.text && option.text !== originalText) {
			await supabase.from('poll_options').delete().eq('id', option.id)
			await supabase.from('poll_options').insert({poll_id: pollId, text: option.text})
			updateOccurred = true
		}
	}

	return updateOccurred
}
