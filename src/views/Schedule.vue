<template>
	<div class="mx-auto w-full max-w-[760px] px-5 pt-5 pb-8 sm:px-8">
		<header>
			<p class="mc-label">{{ club.currentClub?.name }}</p>
			<h1 class="font-display text-[38px] sm:text-[48px] font-semibold leading-none mt-3">The schedule.</h1>
		</header>

		<p v-if="loading" class="mt-8 text-mc-muted" role="status">Loading the schedule…</p>
		<div v-if="error" class="mt-5">
			<p class="mc-error" role="alert"><MovieClubIcon name="alert" :size="14"/>{{ error }}</p>
			<button type="button" class="mc-btn mc-btn--secondary mt-4" @click="loadSchedule()">Try again</button>
		</div>
		<template v-if="!loading && !error">
			<section class="mt-8" aria-labelledby="next-screening">
				<h2 id="next-screening" class="text-heading">Next screening</h2>
				<template v-if="nextScreening">
					<div class="mt-4 grid gap-5 sm:grid-cols-[minmax(0,1fr)_minmax(0,1fr)] sm:items-start">
						<FilmStill v-if="feature" :film="feature" size="w780" :credit="true"/>
						<div class="flex flex-col gap-2">
							<p class="text-meta text-mc-muted">Reel {{ nextScreening.reel_number }}</p>
							<h3 class="font-display text-[32px] font-semibold leading-none">{{ feature?.title ?? screeningTitle }}</h3>
							<p class="text-body-s text-mc-muted">{{ screeningWhen }}<template v-if="nextScreening.location">, {{ nextScreening.location }}</template></p>
							<RouterLink v-if="nextScreening.poll_id" :to="nextScreening.poll?.closed_at ? `/ballot/${nextScreening.poll_id}/result` : '/ballot'" class="mc-btn mc-btn--ghost !px-0 self-start">
								{{ nextScreening.poll?.closed_at ? 'See the result' : 'See the ballot' }} <MovieClubIcon name="arrow-right" :size="18"/>
							</RouterLink>
						</div>
					</div>
					<ScreeningRsvp class="mt-6 border-t border-mc-border pt-6" :session-id="nextScreening.id" :reel-number="nextScreening.reel_number" :screening-at="nextScreening.screening_at" :location="nextScreening.location" :film="feature"/>
				</template>
				<p v-else class="mt-3 text-body-s text-mc-muted">There's no upcoming screening on the calendar yet.</p>
			</section>

			<section class="mt-10" aria-labelledby="coming-up">
				<h2 id="coming-up" class="font-display text-[32px] font-semibold leading-none">Coming up.</h2>
				<p class="mt-2 text-body-s text-mc-muted">Who's picking next, in rotation.</p>
				<ul v-if="rotation.length" class="mt-5 border-t border-mc-border">
					<li v-for="(member, index) in rotation" :key="member.user_id" class="flex items-center gap-4 border-b border-mc-border py-4">
						<MovieClubAvatar :member="asMember(member.profile, member.user_id)" :size="36" :ring="member.user_id === currentNominatorId ? 'nominator' : null"/>
						<div class="min-w-0 flex-1">
							<p class="font-semibold">{{ asMember(member.profile, member.user_id).name }}</p>
							<p v-if="member.user_id === currentNominatorId" class="text-meta text-mc-spotlight">Next to pick</p>
						</div>
						<span class="text-meta text-mc-muted tabular-nums">{{ rotationDates[index] ?? 'Date to be decided' }}</span>
					</li>
				</ul>
				<p v-else class="mt-4 text-body-s text-mc-muted">This club hasn't set a rotation yet.</p>
			</section>
		</template>
	</div>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { supabase } from '@/database/supabaseClient'
import type { Tables } from '@/database/supabaseTypes'
import { useClubStore } from '@/stores/club'
import { asFilm, asMember, dateAndTime, errorMessage, upcomingRotationDates } from '@/components/ballot/ballotHelpers'
import ScreeningRsvp from '@/components/ballot/ScreeningRsvp.vue'
import FilmStill from '@/components/film/FilmStill.vue'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'

type Screening = Tables<'club_sessions'> & {
	movie: Tables<'movies'> | null
	poll: Pick<Tables<'polls'>, 'id' | 'closed_at' | 'winning_option_id'> | null
}

const club = useClubStore()
const nextScreening = ref<Screening | null>(null)
const currentNominatorId = ref<string | null>(null)
const loading = ref(true)
const error = ref('')
let request = 0

const feature = computed(() => nextScreening.value?.movie
	? asFilm(nextScreening.value.movie, nextScreening.value.movie.id, nextScreening.value.movie.title) : null)
const screeningTitle = computed(() => {
	if (!nextScreening.value?.poll) return 'Film to be decided'
	return nextScreening.value.poll.closed_at ? 'Tie waiting to be broken' : 'Ballot still open'
})
const screeningWhen = computed(() => nextScreening.value?.screening_at
	? dateAndTime(nextScreening.value.screening_at, club.currentClub?.timezone ?? 'UTC') : 'Date to be decided')
const rotation = computed(() => {
	const ordered = [...club.members].filter(member => member.rotation_position !== null)
		.sort((a, b) => a.rotation_position! - b.rotation_position!)
	const first = ordered.findIndex(member => member.user_id === currentNominatorId.value)
	return first < 0 ? ordered : [...ordered.slice(first), ...ordered.slice(0, first)]
})
const rotationDates = computed(() => club.currentClub
	? upcomingRotationDates(club.currentClub.screening_weekday, club.currentClub.screening_time, club.currentClub.timezone, rotation.value.length, nextScreening.value?.screening_at)
	: [])

async function loadSchedule(silent = false) {
	const clubId = club.currentClubId
	const version = ++request
	if (!clubId) {
		nextScreening.value = null
		currentNominatorId.value = null
		loading.value = false
		return
	}
	if (!silent) loading.value = true
	error.value = ''
	try {
		const [screening, nominator] = await Promise.all([
			supabase.from('club_sessions')
				.select('*, movie:movies!fk_club_sessions_movie(*), poll:polls!fk_club_sessions_poll(id, closed_at, winning_option_id)')
				.eq('club_id', clubId).gte('screening_at', new Date().toISOString())
				.order('screening_at').order('reel_number').limit(1).maybeSingle(),
			supabase.rpc('current_nominator', { club_id: clubId }),
		])
		if (screening.error) throw screening.error
		if (nominator.error) throw nominator.error
		let next = screening.data
		// A newly sent ballot may have no screening date, even after it closes.
		// Avoid treating undated legacy history as a future screening.
		if (!next) {
			const latest = await supabase.from('polls').select('id, closes_at, closed_at, active')
				.eq('club_id', clubId).order('created_at', { ascending: false, nullsFirst: false })
				.order('id', { ascending: false }).limit(1).maybeSingle()
			if (latest.error) throw latest.error
			if (latest.data && (latest.data.closes_at || (latest.data.active && !latest.data.closed_at))) {
				const unscheduled = await supabase.from('club_sessions')
					.select('*, movie:movies!fk_club_sessions_movie(*), poll:polls!fk_club_sessions_poll(id, closed_at, winning_option_id)')
					.eq('club_id', clubId).eq('poll_id', latest.data.id).is('screening_at', null).maybeSingle()
				if (unscheduled.error) throw unscheduled.error
				next = unscheduled.data
			}
		}
		if (version !== request || club.currentClubId !== clubId) return
		nextScreening.value = next
		currentNominatorId.value = nominator.data
	} catch (caught) {
		if (version === request) error.value = errorMessage(caught)
	} finally {
		if (version === request) loading.value = false
	}
}

watch(() => club.currentClubId, (clubId, _, onCleanup) => {
	request++
	nextScreening.value = null
	currentNominatorId.value = null
	void loadSchedule()
	if (!clubId) return
	const channel = supabase.channel(`schedule:${clubId}`)
		.on('postgres_changes', { event: '*', schema: 'public', table: 'polls', filter: `club_id=eq.${clubId}` }, () => void loadSchedule(true))
		.subscribe(status => { if (status === 'SUBSCRIBED') void loadSchedule(true) })
	onCleanup(() => { request++; void supabase.removeChannel(channel) })
}, { immediate: true })
watch(() => club.openBallot?.id, () => { if (club.currentClubId) void loadSchedule(true) })
</script>
