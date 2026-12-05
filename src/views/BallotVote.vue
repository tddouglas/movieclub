<template>
	<div class="mx-auto w-full max-w-[1080px] px-5 pt-5 pb-28 sm:px-8 lg:pb-8">
		<p v-if="loading" class="py-12 text-mc-muted" role="status">Loading the ballot…</p>
		<div v-else-if="error && !poll" class="py-12">
			<p class="mc-error" role="alert"><MovieClubIcon name="alert" :size="14"/>{{ error }}</p>
			<button type="button" class="mc-btn mc-btn--secondary mt-5" @click="load()">Try again</button>
		</div>
		<template v-else-if="poll">
			<div class="lg:grid lg:grid-cols-[minmax(0,0.9fr)_minmax(0,1.1fr)] lg:items-start lg:gap-x-12">
				<div class="lg:col-start-1 lg:row-start-1">
					<header class="flex flex-col gap-2">
						<p v-if="session" class="mc-label">Reel {{ session.reel_number }}</p>
						<h1 class="font-display text-[36px] sm:text-[48px] font-semibold leading-none">{{ question }}</h1>
						<p class="text-[15px] leading-[1.45] text-mc-muted">{{ introduction }}</p>
					</header>

					<NominatorNote v-if="poll.note && nominator" class="mt-6" :member="nominator" :note="poll.note"/>
				</div>

				<fieldset :disabled="!editing || !votingOpen || saving" class="mt-6 grid grid-cols-2 gap-x-3 gap-y-5 sm:gap-x-6 sm:gap-y-7 lg:col-start-2 lg:row-start-1 lg:row-span-2 lg:mt-0" :class="editing && 'ballot-picking'">
					<legend class="sr-only">Choose a film</legend>
					<BallotCell v-for="option in options" :key="option.id" v-model="selected" :film="option.film" :name="`ballot-${poll.id}`" :value="option.id"/>
				</fieldset>

				<div class="lg:col-start-1 lg:row-start-2">
					<div class="mt-7 border-t border-mc-border pt-5">
						<VoteStatus :voted="votedMembers" :waiting="waitingMembers"/>
						<p v-if="poll.closes_at && votingOpen" class="mt-3 text-meta text-mc-muted">Nobody sees the votes until {{ dayAndTime(poll.closes_at, timeZone) }}.</p>
					</div>

					<div class="mt-6 flex flex-col items-start gap-2">
						<div class="fixed inset-x-0 bottom-[calc(58px+max(8px,env(safe-area-inset-bottom)))] z-40 border-t border-mc-border bg-mc-bg px-5 py-3 lg:static lg:w-full lg:border-0 lg:bg-transparent lg:p-0">
							<button v-if="editing" type="button" class="mc-btn mc-btn--primary w-full lg:w-auto" :disabled="!selected || saving || !votingOpen" @click="lockVote">
								{{ !votingOpen ? 'Voting is closed' : saving ? 'Saving your vote…' : selected ? 'Lock in my vote' : 'Pick a film first' }}
							</button>
							<div v-else class="flex items-center justify-between gap-4 lg:justify-start">
								<p class="text-body-s text-mc-muted">Your vote is locked in.</p>
								<button v-if="votingOpen" type="button" class="mc-btn mc-btn--ghost !px-0" @click="editing = true">Change my vote</button>
							</div>
						</div>
						<button v-if="canClose && !poll.closed_at" type="button" class="mc-btn mc-btn--ghost !px-0 text-mc-danger" @click="confirmClose = true">Close voting now</button>
					</div>
					<p v-if="error" role="alert" class="mc-error mt-4"><MovieClubIcon name="alert" :size="14"/>{{ error }}</p>
				</div>
			</div>
		</template>
		<section v-else class="py-10">
			<p class="mc-label">The next ballot</p>
			<h1 class="font-display text-[36px] sm:text-[48px] font-semibold leading-none mt-3">
				{{ emptyTitle }}
			</h1>
			<p v-if="emptyError" class="mc-error mt-4" role="alert"><MovieClubIcon name="alert" :size="14"/>{{ emptyError }}</p>
			<p v-else class="text-mc-muted mt-4">The next ballot isn't open yet.</p>
			<div class="flex flex-wrap gap-3 mt-6">
				<RouterLink v-if="nextNominatorId && nextNominatorId === user.user?.id" to="/nominate" class="mc-btn mc-btn--spotlight">Start picking</RouterLink>
				<RouterLink v-if="latestResultId" :to="`/ballot/${latestResultId}/result`" class="mc-btn mc-btn--secondary">See the latest result</RouterLink>
			</div>
		</section>
		<MovieClubSheet :open="confirmClose" title="Close voting now?" @close="confirmClose = false">
			<p class="text-body-s text-mc-muted">Voting will end for everyone and the results will be revealed.</p>
			<div class="flex flex-wrap gap-3 mt-6">
				<button type="button" class="mc-btn mc-btn--danger" :disabled="closing" @click="closeNow">{{ closing ? 'Closing voting…' : 'Close voting' }}</button>
				<button type="button" class="mc-btn mc-btn--ghost" @click="confirmClose = false">Keep voting open</button>
			</div>
		</MovieClubSheet>
	</div>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { supabase } from '@/database/supabaseClient'
import { useBallot } from '@/composables/useBallot'
import { useToast } from '@/composables/useToast'
import { useClubStore } from '@/stores/club'
import { useUserStore } from '@/stores/user'
import { asMember, dayAndTime, errorMessage, weekdayAt } from '@/components/ballot/ballotHelpers'
import BallotCell from '@/components/film/BallotCell.vue'
import NominatorNote from '@/components/film/NominatorNote.vue'
import VoteStatus from '@/components/film/VoteStatus.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import MovieClubSheet from '@/components/movieClubUI/MovieClubSheet.vue'

const club = useClubStore()
const user = useUserStore()
const router = useRouter()
const toast = useToast()
const { poll, options, session, nominator, members, votedIds, myVote, loading, error, votingOpen, load, castVote, closeBallot } = useBallot(() => club.currentClubId)
const selected = ref<string | undefined>()
const editing = ref(true)
const saving = ref(false)
const closing = ref(false)
const confirmClose = ref(false)
const nextNominatorId = ref<string | null>(null)
const latestResultId = ref<string | null>(null)
const emptyError = ref('')
let emptyRequest = 0

const timeZone = computed(() => club.currentClub?.timezone ?? 'UTC')
const question = computed(() => session.value?.screening_at
	? `What are we watching ${weekdayAt(session.value.screening_at, timeZone.value)}?` : 'What are we watching?')
const votedMembers = computed(() => members.value.filter(member => votedIds.value.includes(member.user_id)).map(member => asMember(member.profile, member.user_id)))
const waitingMembers = computed(() => members.value.filter(member => !votedIds.value.includes(member.user_id)).map(member => asMember(member.profile, member.user_id)))
const introduction = computed(() => {
	const picks = nominator.value ? `${nominator.value.name}'s picks.` : 'The picks are in.'
	const votes = `${votedMembers.value.length} of ${members.value.length} have voted`
	if (poll.value?.closes_at && votingOpen.value) return `${picks} ${votes}, and it closes ${dayAndTime(poll.value.closes_at, timeZone.value)}.`
	return `${picks} ${votes}. ${votingOpen.value ? 'Voting is open.' : 'Voting is closed.'}`
})
const canClose = computed(() => club.isAdmin || (!!poll.value?.nominator_id && poll.value.nominator_id === user.user?.id))
const emptyTitle = computed(() => {
	if (nextNominatorId.value && nextNominatorId.value === user.user?.id) return "You're picking this week."
	const next = members.value.find(member => member.user_id === nextNominatorId.value)
	return next?.profile?.display_name ? `${next.profile.display_name}'s picking this week.` : 'The next ballot is on its way.'
})

watch(poll, (ballot, previous) => {
	if (ballot?.id !== previous?.id) {
		selected.value = myVote.value ?? undefined
		editing.value = !myVote.value
		confirmClose.value = false
	}
	if (ballot?.closed_at && ballot.club_id === club.currentClubId) void router.replace(`/ballot/${ballot.id}/result`)
}, { immediate: true })
watch(myVote, value => { if (!editing.value) selected.value = value ?? undefined })

watch([() => club.currentClubId, () => poll.value?.id, loading], async ([clubId, pollId, isLoading]) => {
	const version = ++emptyRequest
	if (!clubId || pollId || isLoading) return
	nextNominatorId.value = null
	latestResultId.value = null
	emptyError.value = ''
	const [next, latest] = await Promise.all([
		supabase.rpc('current_nominator', { club_id: clubId }),
		supabase.from('polls').select('id').eq('club_id', clubId).not('closed_at', 'is', null)
			.order('closed_at', { ascending: false }).limit(1).maybeSingle(),
	])
	if (version !== emptyRequest) return
	if (next.error || latest.error) emptyError.value = (next.error ?? latest.error)!.message
	else {
		nextNominatorId.value = next.data
		latestResultId.value = latest.data?.id ?? null
	}
}, { immediate: true })

async function lockVote() {
	if (!selected.value || saving.value || !poll.value) return
	const ballot = poll.value
	saving.value = true
	try {
		await castVote(selected.value)
		if (club.currentClubId !== ballot.club_id) return
		editing.value = false
		toast.show(ballot.closes_at ? `Vote cast. Results ${dayAndTime(ballot.closes_at, timeZone.value)}.` : 'Vote cast. Results when voting closes.', { tone: 'going' })
	} catch (caught) {
		toast.show(errorMessage(caught), { tone: 'danger' })
	} finally {
		saving.value = false
	}
}

async function closeNow() {
	if (closing.value || !poll.value) return
	const idOfClub = poll.value.club_id
	closing.value = true
	try {
		const closed = await closeBallot()
		confirmClose.value = false
		if (club.currentClubId === idOfClub) await router.replace(`/ballot/${closed.id}/result`)
	} catch (caught) {
		toast.show(errorMessage(caught), { tone: 'danger' })
	} finally {
		closing.value = false
	}
}
</script>

<style scoped>
.ballot-picking :deep(.mc-ballot-pill--vote) { display: none; }
</style>
