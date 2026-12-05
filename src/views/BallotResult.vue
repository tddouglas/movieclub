<template>
	<div class="mx-auto w-full max-w-[760px] pb-8">
		<p v-if="loading" class="px-5 py-12 text-mc-muted" role="status">Loading the results…</p>
		<div v-else-if="error && !poll" class="px-5 py-12">
			<p class="mc-error" role="alert"><MovieClubIcon name="alert" :size="14"/>{{ error }}</p>
			<RouterLink to="/ballot" class="mc-btn mc-btn--secondary mt-5">Back to the ballot</RouterLink>
		</div>
		<template v-else-if="poll?.closed_at">
			<Transition appear enter-active-class="transition-opacity duration-dissolve motion-reduce:duration-0" enter-from-class="opacity-0" enter-to-class="opacity-100">
				<TitleCard v-if="winner" :film="winner.film" :kicker="featureKicker">
					<template #header>
						<div class="flex items-center justify-between">
							<span v-if="session" class="mc-label !text-mc-text">Reel {{ session.reel_number }}</span>
							<RouterLink to="/club" aria-label="Back to club" class="mc-icon-btn ml-auto"><MovieClubIcon name="close" :size="22"/></RouterLink>
						</div>
					</template>
				</TitleCard>
			</Transition>
			<header v-if="!winner" class="px-5 sm:px-8 pt-4">
				<p v-if="session" class="mc-label">Reel {{ session.reel_number }}</p>
				<h1 class="font-display text-[38px] sm:text-[48px] font-semibold leading-none mt-3">{{ tied.length ? "It's a tie." : 'The result is not available yet.' }}</h1>
				<p v-if="tied.length && !canBreakTie" class="text-mc-muted mt-3">{{ tieWaiting }}</p>
				<p v-else-if="tied.length" class="text-mc-muted mt-3">Choose the feature from the tied films.</p>
			</header>

			<div class="px-5 sm:px-8 pt-6">
				<section v-if="tied.length && canBreakTie" class="mb-8" aria-labelledby="tie-heading">
					<h2 id="tie-heading" class="text-heading">Break the tie</h2>
					<fieldset class="mt-3 border-t border-mc-border">
						<legend class="sr-only">Choose one of the tied films</legend>
						<label v-for="option in tied" :key="option.id" class="flex items-center gap-3 py-3 border-b border-mc-border cursor-pointer">
							<input v-model="tieChoice" type="radio" name="tie-break" :value="option.id" class="h-5 w-5 shrink-0 accent-mc-spotlight"/>
							<span aria-hidden="true" class="w-[88px] shrink-0"><FilmStill :film="option.film" size="w300"/></span>
							<span class="font-display text-film-title">{{ option.film.title }}</span>
						</label>
					</fieldset>
					<button type="button" class="mc-btn mc-btn--primary mt-5 w-full sm:w-auto" :disabled="!tieChoice || breaking" @click="resolveTie">{{ breaking ? 'Choosing the feature…' : tieChoice ? 'Break the tie' : 'Pick a tied film first' }}</button>
				</section>

				<section aria-labelledby="results-heading">
					<h2 id="results-heading" class="text-heading mb-3">The results</h2>
					<ul class="border-t border-mc-border">
						<li v-for="option in rankedOptions" :key="option.id" class="py-3 border-b border-mc-border">
							<div class="flex items-baseline justify-between gap-4">
								<span class="text-[15px]" :class="option.id === poll.winning_option_id ? 'font-semibold text-mc-text' : 'text-mc-muted'">{{ option.film.title }}</span>
								<span class="text-body-s tabular-nums" :class="option.id === poll.winning_option_id ? 'text-mc-spotlight' : 'text-mc-muted'" :aria-label="`${counts.get(option.id) ?? 0} ${counts.get(option.id) === 1 ? 'vote' : 'votes'}`">{{ counts.get(option.id) || 'none' }}</span>
							</div>
							<div class="mt-2 h-[3px] bg-mc-border" aria-hidden="true">
								<div class="h-full" :class="option.id === poll.winning_option_id ? 'bg-mc-spotlight' : 'bg-mc-border-strong'" :style="{ width: `${barWidth(option.id)}%` }"></div>
							</div>
							<p v-if="voterNames(option.id)" class="mt-2 text-meta text-mc-muted">{{ voterNames(option.id) }}</p>
						</li>
					</ul>
					<p v-if="resultSentence" class="mt-3 text-meta italic text-mc-muted">{{ resultSentence }}</p>
				</section>

				<ScreeningRsvp v-if="session && upcoming" class="mt-8 border-t border-mc-border pt-6" :session-id="session.id" :reel-number="session.reel_number" :screening-at="session.screening_at" :location="session.location" :film="winner?.film ?? null"/>
				<p v-if="error" class="mc-error mt-5" role="alert"><MovieClubIcon name="alert" :size="14"/>{{ error }}</p>
			</div>
		</template>
	</div>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useBallot } from '@/composables/useBallot'
import { useToast } from '@/composables/useToast'
import { useClubStore } from '@/stores/club'
import { useUserStore } from '@/stores/user'
import { asMember, errorMessage, joinNames, weekdayAt } from '@/components/ballot/ballotHelpers'
import FilmStill from '@/components/film/FilmStill.vue'
import TitleCard from '@/components/film/TitleCard.vue'
import ScreeningRsvp from '@/components/ballot/ScreeningRsvp.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'

const route = useRoute()
const router = useRouter()
const club = useClubStore()
const user = useUserStore()
const toast = useToast()
const { poll, options, session, nominator, members, resultVotes, loading, error, breakTie } = useBallot(
	() => club.currentClubId,
	() => typeof route.params.pollId === 'string' ? route.params.pollId : null,
)
const tieChoice = ref<string | null>(null)
const breaking = ref(false)
const winner = computed(() => options.value.find(option => option.id === poll.value?.winning_option_id) ?? null)
const counts = computed(() => {
	const totals = new Map<string, number>()
	for (const option of options.value) totals.set(option.id, 0)
	for (const vote of resultVotes.value) totals.set(vote.poll_option_id, (totals.get(vote.poll_option_id) ?? 0) + 1)
	return totals
})
const maximum = computed(() => Math.max(0, ...counts.value.values()))
const rankedOptions = computed(() => [...options.value].sort((a, b) => {
	return Number(b.id === poll.value?.winning_option_id) - Number(a.id === poll.value?.winning_option_id)
		|| (counts.value.get(b.id) ?? 0) - (counts.value.get(a.id) ?? 0) || a.position - b.position
}))
const tied = computed(() => poll.value?.closed_at && !poll.value.winning_option_id
	? options.value.filter(option => (counts.value.get(option.id) ?? 0) === maximum.value) : [])
const canBreakTie = computed(() => club.isAdmin || (!!poll.value?.nominator_id && poll.value.nominator_id === user.user?.id))
const tieWaiting = computed(() => nominator.value ? `${nominator.value.name}'s breaking it.` : 'A club admin can break it.')
const featureKicker = computed(() => session.value?.screening_at
	? `${weekdayAt(session.value.screening_at, club.currentClub?.timezone ?? 'UTC')}'s feature` : 'The feature')
// Same "not screened yet" test as the rsvps policies (is_upcoming_session): RSVPs on past nights are refused.
const upcoming = computed(() => {
	const current = session.value
	if (!current) return false
	return current.screening_at ? new Date(current.screening_at).getTime() > Date.now() : current.date > new Date().toISOString().slice(0, 10)
})
const resultSentence = computed(() => {
	if (!winner.value || !poll.value) return ''
	const winningCount = counts.value.get(winner.value.id) ?? 0
	const runners = options.value.filter(option => option.id !== winner.value?.id).map(option => counts.value.get(option.id) ?? 0)
	const runnerUp = runners.length ? Math.max(...runners) : null
	let sentence: string
	if (runnerUp === null) sentence = `Won with ${winningCount} ${winningCount === 1 ? 'vote' : 'votes'}.`
	else if (winningCount === runnerUp) sentence = 'The tie was broken.'
	else if (winningCount - runnerUp === 1) sentence = 'Won by one vote.'
	else sentence = `Won ${winningCount} votes to ${runnerUp}.`
	const voted = new Set(resultVotes.value.map(vote => vote.user_id))
	const closedAt = new Date(poll.value.closed_at!).getTime()
	const nonvoters = members.value.filter(member => !voted.has(member.user_id) && new Date(member.joined_at).getTime() <= closedAt)
	if (nonvoters.length) sentence += ` ${joinNames(nonvoters.map(member => asMember(member.profile, member.user_id).name))} didn't vote.`
	return sentence
})

function voterNames(optionId: string) {
	const voters = resultVotes.value.filter(vote => vote.poll_option_id === optionId).map(vote => {
		const member = members.value.find(item => item.user_id === vote.user_id)
		return asMember(member?.profile ?? vote.profile, vote.user_id).name
	})
	return joinNames(voters)
}

function barWidth(optionId: string) {
	return maximum.value ? ((counts.value.get(optionId) ?? 0) / maximum.value) * 100 : 0
}

watch(poll, ballot => {
	if (ballot && !ballot.closed_at && ballot.club_id === club.currentClubId) void router.replace('/ballot')
}, { immediate: true })
watch([() => club.currentClubId, () => route.params.pollId], () => { tieChoice.value = null })

async function resolveTie() {
	if (!tieChoice.value || breaking.value || !poll.value) return
	breaking.value = true
	try {
		await breakTie(tieChoice.value)
	} catch (caught) {
		toast.show(errorMessage(caught), { tone: 'danger' })
	} finally {
		breaking.value = false
	}
}
</script>
