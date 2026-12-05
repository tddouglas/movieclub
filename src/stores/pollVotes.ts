import {defineStore} from 'pinia'
import {ref} from 'vue'
import {supabase} from '@/database/supabaseClient'
import {usePollSummaries} from '@/composables/fetchAllVotes.ts'
import type {PollSummary, PollVotesPerUser} from '@/types/pollTypes'
import type {RealtimeChannel} from '@supabase/supabase-js'

export const usePollVotesStore = defineStore('pollVotes', () => {
	const votes = ref<PollVotesPerUser[]>([])
	const allVotes = ref<Record<string, PollSummary>>({})
	let subscription: RealtimeChannel | null = null

	// Initialize composable at store setup level (not inside a method)
	const {pollSummaries, fetchPollData} = usePollSummaries()

	async function fetchPollVotes(poll_id: string) {
		const {data} = await supabase
			.from('poll_votes')
			.select(`
				id,
				cast_at,
				poll_option_id,
				poll_options (
					text
				),
				user_id,
				users (
					display_name
				)
			`)
			.eq('poll_id', poll_id)
			.order('cast_at', {ascending: false})
			.throwOnError()

		votes.value = data
	}

	async function fetchAllVotes() {
		await fetchPollData()
		allVotes.value = pollSummaries.value
	}

	async function subscribeToPollVotes(poll_id: string) {
		if (!subscription) {
			subscription = supabase
				.channel('poll_votes')
				.on('postgres_changes', {event: 'INSERT', schema: 'public', table: 'poll_votes'},
					(payload) => {
						if (payload.new.poll_id === poll_id) {
							fetchPollVotes(poll_id)
						}
					})
				.subscribe()
		}
	}

	async function unsubscribe() {
		if (subscription) {
			await supabase.removeChannel(subscription)
			subscription = null
		}
	}

	return {votes, allVotes, fetchVotes: fetchPollVotes, fetchAllVotes, subscribeToPollVotes, unsubscribe}
})
