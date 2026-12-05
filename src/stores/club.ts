import {computed, onScopeDispose, ref, watch} from 'vue'
import {defineStore} from 'pinia'
import {supabase} from '@/database/supabaseClient'
import type {Tables} from '@/database/supabaseTypes'
import {getSignedUrls} from '@/composables/useSignedUrls'
import {useUserStore} from '@/stores/user'

type Club = Tables<'clubs'>
type Membership = Tables<'club_members'>
type Member = Membership & {profile: Tables<'users'> | null}
type OpenBallot = Pick<Tables<'polls'>, 'id' | 'nominator_id' | 'closes_at'> & {
	session: Pick<Tables<'club_sessions'>, 'reel_number' | 'screening_at' | 'location'> | null
	my_vote: {user_id: string}[]
}
const storageKey = 'mc.currentClubId'

async function clubMembers(id: string): Promise<Member[]> {
	const {data, error} = await supabase.from('club_members')
		.select('*, profile:users!club_members_user_id_fkey(*)')
		.eq('club_id', id).eq('active', true)
		.order('rotation_position', {nullsFirst: false}).order('joined_at')
	if (error) throw new Error(error.message)
	const urls = data.flatMap(({profile}) => profile?.headshot_url ? [profile.headshot_url] : [])
	const signed = await getSignedUrls(urls)
	for (const {profile} of data) {
		if (profile?.headshot_url) profile.headshot_url = signed.get(profile.headshot_url) ?? profile.headshot_url
	}
	return data
}

export const useClubStore = defineStore('club', () => {
	const user = useUserStore()
	const memberships = ref<(Membership & {club: Club})[]>([])
	const currentClubId = ref<string | null>(null)
	const members = ref<Member[]>([])
	const clubVersion = ref(0)
	const openBallot = ref<OpenBallot | null>(null)
	const ballotReady = ref(false)
	const loadError = ref('')
	const clubs = computed(() => memberships.value.map(({club}) => club))
	const membership = computed(() => memberships.value.find(({club_id}) => club_id === currentClubId.value) ?? null)
	const currentClub = computed(() => membership.value?.club ?? null)
	const isAdmin = computed(() => membership.value?.role === 'admin')
	const needsVote = computed(() => !!openBallot.value && !openBallot.value.my_vote.length)
	let loadedFor: string | undefined
	let pending: Promise<void> | undefined
	let selectionRequest = 0
	let ballotRequest = 0

	watch(() => user.user?.id, () => {
		loadedFor = undefined
		pending = undefined
		selectionRequest++
		currentClubId.value = null
		memberships.value = []
		members.value = []
		loadError.value = ''
	}, {flush: 'sync'})

	function select(id: string | null, nextMembers: Member[]) {
		members.value = nextMembers
		currentClubId.value = id
		if (id) localStorage.setItem(storageKey, id)
		else localStorage.removeItem(storageKey)
		clubVersion.value++
	}

	async function refresh(preferredClubId?: string) {
		const uid = user.user?.id
		if (!uid) return
		const request = ++selectionRequest
		const {data, error} = await supabase.from('club_members')
			.select('*, club:clubs!inner(*)').eq('user_id', uid).eq('active', true)
			.order('joined_at').order('club_id')
		if (error) throw new Error(error.message)
		if (request !== selectionRequest) return
		const preferred = preferredClubId ?? currentClubId.value ?? localStorage.getItem(storageKey)
		const id = data.find(({club_id}) => club_id === preferred)?.club_id ?? data[0]?.club_id ?? null
		const nextMembers = id ? await clubMembers(id) : []
		if (request !== selectionRequest) return
		memberships.value = data
		select(id, nextMembers)
		loadedFor = uid
		loadError.value = ''
	}

	async function load() {
		const uid = user.user?.id
		if (!uid || uid === loadedFor) return
		if (pending) return pending
		const job = refresh().catch((error: {message: string}) => {
			if (uid === user.user?.id) loadError.value = error.message
		})
		pending = job
		try {
			await job
		} finally {
			if (pending === job) pending = undefined
		}
	}

	async function switchClub(id: string) {
		if (!memberships.value.some(({club_id}) => club_id === id)) throw new Error('You no longer belong to that club.')
		if (id === currentClubId.value) return
		const request = ++selectionRequest
		const nextMembers = await clubMembers(id)
		if (request === selectionRequest) select(id, nextMembers)
	}

	async function refreshBallot() {
		const clubId = currentClubId.value
		const uid = user.user?.id
		if (!clubId || !uid) return
		const request = ++ballotRequest
		const {data, error} = await supabase.from('polls')
			.select('id, nominator_id, closes_at, session:club_sessions!fk_club_sessions_poll(reel_number, screening_at, location), my_vote:poll_votes!fk_poll_votes_poll(user_id)')
			.eq('club_id', clubId).eq('active', true).is('closed_at', null)
			.eq('my_vote.user_id', uid).maybeSingle()
		if (error || request !== ballotRequest) return
		openBallot.value = data
		ballotReady.value = true
	}

	watch(currentClubId, () => {
		ballotRequest++
		openBallot.value = null
		ballotReady.value = false
	}, {flush: 'sync'})
	watch(clubVersion, () => void refreshBallot())
	watch(currentClubId, (id, _, onCleanup) => {
		const uid = user.user?.id
		if (!id || !uid) return
		const channel = supabase.channel(`club-overview:${id}:${clubVersion.value}`)
			.on('postgres_changes', {event: '*', schema: 'public', table: 'polls', filter: `club_id=eq.${id}`}, refreshBallot)
			.on('postgres_changes', {event: '*', schema: 'public', table: 'poll_votes', filter: `user_id=eq.${uid}`}, refreshBallot)
			.subscribe((status) => {
				if (status === 'SUBSCRIBED') void refreshBallot()
			})
		onCleanup(() => void supabase.removeChannel(channel))
	})
	onScopeDispose(() => { selectionRequest++; ballotRequest++ })

	return {
		clubs, currentClubId, currentClub, membership, isAdmin, members, clubVersion, loadError,
		openBallot, ballotReady, needsVote, load, refresh, switchClub, refreshBallot,
	}
})
