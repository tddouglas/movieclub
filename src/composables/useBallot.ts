import { computed, onScopeDispose, ref, toValue, watch, type MaybeRefOrGetter } from 'vue'
import type { RealtimeChannel } from '@supabase/supabase-js'
import { supabase } from '@/database/supabaseClient'
import type { Tables } from '@/database/supabaseTypes'
import { useClubStore } from '@/stores/club'
import { useUserStore } from '@/stores/user'
import { asFilm, asMember, errorMessage } from '@/components/ballot/ballotHelpers'
import type { FilmVM } from '@/types/film'

type Poll = Tables<'polls'>
type Session = Tables<'club_sessions'>
type Profile = Pick<Tables<'users'>, 'id' | 'display_name' | 'headshot_url'>

export type BallotOption = Tables<'poll_options'> & { movie: Tables<'movies'> | null, film: FilmVM }
export type ResultVote = { user_id: string, poll_option_id: string, profile: Profile | null }

export function useBallot(
	clubId: MaybeRefOrGetter<string | null | undefined>,
	pollId?: MaybeRefOrGetter<string | null | undefined>,
) {
	const clubStore = useClubStore()
	const userStore = useUserStore()
	const poll = ref<Poll | null>(null)
	const options = ref<BallotOption[]>([])
	const session = ref<Session | null>(null)
	const nominatorProfile = ref<Profile | null>(null)
	const votedIds = ref<string[]>([])
	const myVote = ref<string | null>(null)
	// Option choices for other members are only loaded once voting has closed.
	const resultVotes = ref<ResultVote[]>([])
	const loading = ref(true)
	const error = ref('')
	const now = ref(Date.now())
	let channel: RealtimeChannel | null = null
	let channelPollId: string | null = null
	let channelClubId: string | null = null
	let request = 0
	let deadlineTimer: number | undefined
	let disposed = false

	const members = computed(() => clubStore.members)
	const nominator = computed(() => {
		const id = poll.value?.nominator_id
		if (!id) return null
		const profile = members.value.find(member => member.user_id === id)?.profile ?? nominatorProfile.value
		return asMember(profile, id)
	})
	const votingOpen = computed(() => !!poll.value && !poll.value.closed_at &&
		(!poll.value.closes_at || new Date(poll.value.closes_at).getTime() > now.value))

	function removeChannel() {
		const old = channel
		channel = null
		channelPollId = null
		channelClubId = null
		if (old) void supabase.removeChannel(old)
	}

	function clearBallot() {
		poll.value = null
		options.value = []
		session.value = null
		nominatorProfile.value = null
		votedIds.value = []
		myVote.value = null
		resultVotes.value = []
	}

	function subscribe(id: string, idOfClub: string) {
		if (channelPollId === id && channelClubId === idOfClub) return
		removeChannel()
		channelPollId = id
		channelClubId = idOfClub
		channel = supabase.channel(`ballot:${id}`)
			.on('postgres_changes', { event: '*', schema: 'public', table: 'poll_votes', filter: `poll_id=eq.${id}` }, () => {
				if (channelPollId === id) void load(true, true)
			})
			.on('postgres_changes', { event: 'UPDATE', schema: 'public', table: 'polls', filter: `id=eq.${id}` }, () => {
				if (channelPollId === id) void load(true, true)
			})
			.subscribe(status => {
				// Re-read after subscribing to cover changes between the first query and subscription.
				if (status === 'SUBSCRIBED' && channelPollId === id) void load(true, true)
			})
	}

	async function readVotes(id: string, closed: boolean) {
		if (closed) {
			const { data, error: voteError } = await supabase.from('poll_votes')
				.select('user_id, poll_option_id, profile:users!fk_poll_votes_user(id, display_name, headshot_url)')
				.eq('poll_id', id)
			if (voteError) throw voteError
			return {
				voters: data.map(vote => vote.user_id),
				mine: data.find(vote => vote.user_id === userStore.user?.id)?.poll_option_id ?? null,
				results: data,
			}
		}
		const [voters, mine] = await Promise.all([
			supabase.from('poll_votes').select('user_id').eq('poll_id', id),
			userStore.user?.id
				? supabase.from('poll_votes').select('poll_option_id').eq('poll_id', id).eq('user_id', userStore.user.id).maybeSingle()
				: Promise.resolve({ data: null, error: null }),
		])
		if (voters.error) throw voters.error
		if (mine.error) throw mine.error
		return { voters: voters.data.map(vote => vote.user_id), mine: mine.data?.poll_option_id ?? null, results: [] }
	}

	async function load(preservePoll = false, silent = false) {
		const version = ++request
		const idOfClub = toValue(clubId)
		const explicitId = pollId === undefined ? null : toValue(pollId)
		const targetId = explicitId || (preservePoll && channelClubId === idOfClub ? channelPollId : null)
		if (!idOfClub) {
			removeChannel()
			clearBallot()
			loading.value = false
			return
		}
		if (!silent) loading.value = true
		error.value = ''
		try {
			let query = supabase.from('polls').select('*').eq('club_id', idOfClub)
			query = targetId ? query.eq('id', targetId) : query.eq('active', true).is('closed_at', null)
			const { data: found, error: pollError } = await query.limit(1).maybeSingle()
			if (pollError) throw pollError
			if (version !== request || disposed) return
			if (!found) {
				removeChannel()
				clearBallot()
				if (explicitId) error.value = 'That ballot could not be found in this club.'
				return
			}
			subscribe(found.id, idOfClub)
			const [filmRows, screening, profile, votes] = await Promise.all([
				supabase.from('poll_options').select('*, movie:movies!poll_options_movie_id_fkey(*)')
					.eq('poll_id', found.id).order('position').order('id'),
				supabase.from('club_sessions').select('*').eq('club_id', idOfClub).eq('poll_id', found.id).maybeSingle(),
				found.nominator_id
					? supabase.from('users').select('id, display_name, headshot_url').eq('id', found.nominator_id).maybeSingle()
					: Promise.resolve({ data: null, error: null }),
				readVotes(found.id, !!found.closed_at),
			])
			if (filmRows.error) throw filmRows.error
			if (screening.error) throw screening.error
			if (profile.error) throw profile.error
			if (version !== request || disposed) return
			options.value = filmRows.data.map(option => ({ ...option, film: asFilm(option.movie, option.id, option.text) }))
			session.value = screening.data
			nominatorProfile.value = profile.data
			votedIds.value = votes.voters
			myVote.value = votes.mine
			resultVotes.value = votes.results
			poll.value = found
		} catch (caught) {
			if (version === request && !disposed) error.value = errorMessage(caught)
		} finally {
			if (version === request && !disposed) loading.value = false
		}
	}

	watch([() => toValue(clubId), () => pollId === undefined ? null : toValue(pollId), () => userStore.user?.id], () => {
		request++
		removeChannel()
		clearBallot()
		void load()
	}, { immediate: true })

	watch(() => clubStore.openBallot?.id, id => {
		if (pollId === undefined && id && id !== poll.value?.id && id !== channelPollId) void load()
	})

	watch(() => poll.value?.closed_at ? null : poll.value?.closes_at, value => {
		clearTimeout(deadlineTimer)
		function scheduleDeadline() {
			now.value = Date.now()
			if (!value) return
			const delay = new Date(value).getTime() - now.value
			if (delay <= 0) return
			deadlineTimer = window.setTimeout(() => {
				scheduleDeadline()
				if (new Date(value).getTime() <= now.value) void load(true, true)
			}, Math.min(delay + 10, 2_147_483_647))
		}
		scheduleDeadline()
	}, { immediate: true })

	async function castVote(optionId: string) {
		const ballot = poll.value
		if (!ballot) throw new Error('There is no open ballot.')
		const { data, error: voteError } = await supabase.rpc('cast_vote', { poll_id: ballot.id, option_id: optionId })
		if (voteError) {
			void load(true, true)
			throw voteError
		}
		if (poll.value?.id === ballot.id && toValue(clubId) === ballot.club_id) {
			myVote.value = data.poll_option_id
			if (!votedIds.value.includes(data.user_id)) votedIds.value = [...votedIds.value, data.user_id]
			void clubStore.refreshBallot()
			await load(true, true)
		}
	}

	async function closeBallot() {
		const ballot = poll.value
		if (!ballot) throw new Error('There is no open ballot.')
		const { data, error: closeError } = await supabase.rpc('close_ballot', { poll_id: ballot.id })
		if (closeError) throw closeError
		if (poll.value?.id === ballot.id && toValue(clubId) === ballot.club_id) poll.value = data
		void clubStore.refreshBallot()
		return data
	}

	async function breakTie(optionId: string) {
		const ballot = poll.value
		if (!ballot) throw new Error('That ballot could not be found.')
		const { data, error: tieError } = await supabase.rpc('break_tie', { poll_id: ballot.id, option_id: optionId })
		if (tieError) throw tieError
		if (poll.value?.id === ballot.id && toValue(clubId) === ballot.club_id) {
			poll.value = data
			await load(true, true)
		}
		return data
	}

	onScopeDispose(() => {
		disposed = true
		request++
		clearTimeout(deadlineTimer)
		removeChannel()
	})

	return { poll, options, session, nominator, members, votedIds, myVote, resultVotes, loading, error, votingOpen, load, castVote, closeBallot, breakTie }
}
