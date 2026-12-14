<template>
	<div v-if="club.currentClub" class="px-5 py-8 md:px-8 md:py-14">
		<header class="border-b border-mc-border pb-8 md:pb-10">
			<p v-if="overviewReady || club.openBallot?.session" class="mc-label mb-3">Reel {{ reelNumber }}</p>
			<h1 class="max-w-[22ch] break-words font-display text-display-m md:text-display-l">{{ club.currentClub.name }}</h1>
			<dl class="mt-6 grid max-w-[860px] grid-cols-2 gap-x-4 gap-y-4 sm:grid-cols-[1fr_1fr_1.5fr] sm:gap-x-8">
				<div v-if="nominating">
					<dt class="text-meta text-mc-muted">Nominating</dt>
					<dd class="mt-1 text-body font-semibold">{{ nominating }}</dd>
				</div>
				<div v-if="comingUp">
					<dt class="text-meta text-mc-muted">Coming up</dt>
					<dd class="mt-1 text-body font-semibold">{{ comingUp }}</dd>
				</div>
				<div class="col-span-2 sm:col-span-1">
					<dt class="text-meta text-mc-muted">{{ nextNight ? 'Next screening' : regularNight ? 'Regular movie night' : 'Next screening' }}</dt>
					<dd class="mt-1 text-body font-semibold">{{ nextNight ?? regularNight ?? 'Not scheduled yet' }}</dd>
				</div>
			</dl>
			<div v-if="club.needsVote || canBreakTie || canNominate || deadline || tieStatus" class="mt-6 flex flex-wrap items-center gap-4">
				<router-link v-if="club.needsVote" :to="{name: 'ballot'}" class="mc-btn mc-btn--primary">Vote <MovieClubIcon name="arrow-right" :size="18"/></router-link>
				<router-link v-else-if="canBreakTie && tie" :to="{name: 'ballot-result', params: {pollId: tie.pollId}}" class="mc-btn mc-btn--primary">Break the tie <MovieClubIcon name="arrow-right" :size="18"/></router-link>
				<router-link v-else-if="canNominate" :to="{name: 'nominate'}" class="mc-btn mc-btn--spotlight">Start picking <MovieClubIcon name="arrow-right" :size="18"/></router-link>
				<p v-if="deadline" class="text-body-s text-mc-muted">Voting closes {{ deadline }}.</p>
				<p v-else-if="tieStatus" class="text-body-s text-mc-muted">{{ tieStatus }}</p>
			</div>
			<p v-if="error" role="alert" class="mc-error mt-4"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
		</header>
		<div class="grid gap-10 pt-8 md:pt-10 lg:grid-cols-[minmax(0,1fr)_minmax(0,1.7fr)] lg:gap-14">
			<section aria-labelledby="club-members-heading">
				<div class="flex flex-wrap items-baseline justify-between gap-x-4">
					<h2 id="club-members-heading" class="font-display text-title">Members</h2>
					<button v-if="club.currentClub.org_chart_path" type="button" class="mc-navlink underline underline-offset-4" @click="orgChartOpen = true">Org chart</button>
				</div>
				<p class="mt-1 text-meta text-mc-muted">{{ members.length }} {{ members.length === 1 ? 'member' : 'members' }}</p>
				<ul class="mt-5 divide-y divide-mc-border border-y border-mc-border">
					<li v-for="member in members" :key="member.id" class="flex items-center gap-1">
						<router-link :to="{name: 'member-stats', params: {userId: member.id}}" class="group flex min-h-11 min-w-0 flex-1 items-center gap-3 py-3">
							<MovieClubAvatar :member="member" :ring="member.id === nominatingId ? 'nominator' : null"/>
							<span class="min-w-0 flex-1">
								<span class="block break-words text-body-s font-semibold group-hover:underline">{{ member.name }}</span>
								<span class="mt-0.5 block break-words text-meta text-mc-muted"><template v-if="member.title">{{ member.title }}, </template>since {{ member.since }}</span>
							</span>
							<MovieClubIcon name="chevron-right" :size="16" class="text-mc-muted"/>
						</router-link>
						<a v-if="member.letterboxd" :href="`https://letterboxd.com/${encodeURIComponent(member.letterboxd)}/`"
							class="mc-icon-btn text-mc-muted hover:text-mc-text" :aria-label="`${member.name} on Letterboxd`" target="_blank" rel="noopener noreferrer">
							<MovieClubIcon name="link" :size="17"/>
						</a>
					</li>
				</ul>
			</section>
			<section aria-labelledby="club-history-heading">
				<h2 id="club-history-heading" class="font-display text-title">Past reels</h2>
				<p class="mt-1 text-meta text-mc-muted">The films you watched together.</p>
				<ul v-if="history.length" class="mt-5 divide-y divide-mc-border border-y border-mc-border">
					<li v-for="reel in history" :key="reel.id">
						<component :is="reel.pollId ? RouterLink : 'div'" :to="reel.pollId ? {name: 'ballot-result', params: {pollId: reel.pollId}} : undefined"
							class="group flex min-h-11 items-center gap-3 py-3 sm:gap-4">
							<div v-if="reel.film" aria-hidden="true" class="w-[72px] shrink-0 sm:w-[96px]">
								<FilmStill v-if="reel.film.backdropPath" :film="reel.film" size="w300"/>
								<TypeCard v-else :film="reel.film" compact/>
							</div>
							<div class="min-w-0 flex-1">
								<p class="text-meta text-mc-muted">Reel {{ reel.number }}, {{ reel.date }}</p>
								<p class="mt-0.5 break-words font-display text-film-title" :class="reel.pollId && 'group-hover:underline'">{{ reel.film?.title ?? 'No feature picked' }}</p>
								<p v-if="reel.nominator" class="mt-0.5 text-meta text-mc-muted">{{ reel.nominator }} nominated</p>
							</div>
							<MovieClubIcon v-if="reel.pollId" name="chevron-right" :size="20" class="text-mc-muted"/>
						</component>
					</li>
				</ul>
				<p v-else-if="!error" role="status" class="mt-5 border-t border-mc-border pt-4 text-body-s text-mc-muted">{{ overviewReady ? 'No past screenings yet.' : 'Loading past reels…' }}</p>
			</section>
		</div>
		<OrgChartSheet v-if="club.currentClub.org_chart_path" :open="orgChartOpen" :path="club.currentClub.org_chart_path" :club-name="club.currentClub.name" @close="orgChartOpen = false"/>
	</div>
</template>

<script setup lang="ts">
import {computed, ref, watch} from 'vue'
import {RouterLink} from 'vue-router'
import OrgChartSheet from '@/components/club/OrgChartSheet.vue'
import FilmStill from '@/components/film/FilmStill.vue'
import TypeCard from '@/components/film/TypeCard.vue'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import {clubCalendarDate, clubMoment} from '@/components/club/clubDate'
import {supabase} from '@/database/supabaseClient'
import type {QueryData} from '@supabase/supabase-js'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'
import type {FilmTone, FilmVM} from '@/types/film'

const club = useClubStore()
const user = useUserStore()
const orgChartOpen = ref(false)
const error = ref('')
const overviewReady = ref(false)
const currentNominator = ref<string | null>(null)
const now = ref(Date.now())

const sessionsQuery = (id: string) => supabase.from('club_sessions')
	.select('id, reel_number, date, screening_at, location, poll_id, film:movies!fk_club_sessions_movie(id, title, year, backdrop_path, tone, dominant_color), poll:polls!fk_club_sessions_poll(closed_at, winning_option_id, nominator_id, options:poll_options!fk_poll_options_poll(id), nominator:users!polls_nominator_id_fkey(display_name))')
	.eq('club_id', id).order('reel_number', {ascending: false})
const sessions = ref<QueryData<ReturnType<typeof sessionsQuery>>>([])

watch([() => club.clubVersion, () => club.openBallot?.id], async (_, __, onCleanup) => {
	const id = club.currentClubId
	if (!id) return
	const abort = new AbortController()
	onCleanup(() => abort.abort())
	overviewReady.value = false
	currentNominator.value = null
	sessions.value = []
	error.value = ''
	const [reels, rotation] = await Promise.all([
		sessionsQuery(id).abortSignal(abort.signal),
		supabase.rpc('current_nominator', {club_id: id}).abortSignal(abort.signal),
	])
	if (abort.signal.aborted) return
	const failure = reels.error ?? rotation.error
	if (failure) error.value = failure.message
	sessions.value = reels.data ?? []
	currentNominator.value = rotation.data
	now.value = Date.now()
	overviewReady.value = !reels.error
}, {immediate: true})

const timezone = computed(() => club.currentClub?.timezone ?? 'UTC')
const nominatingId = computed(() => club.openBallot ? club.openBallot.nominator_id : currentNominator.value)
const activeRotation = computed(() => club.members.filter((member) => member.rotation_position !== null))
const nominating = computed(() => club.members.find(({user_id}) => user_id === nominatingId.value)?.profile?.display_name)
const comingUp = computed(() => {
	if (!currentNominator.value) return null
	const inRotation = activeRotation.value
	const index = inRotation.findIndex(({user_id}) => user_id === currentNominator.value)
	const id = club.openBallot ? currentNominator.value : inRotation[(index + 1) % inRotation.length]?.user_id
	if (!id || id === nominatingId.value) return null
	return club.members.find(({user_id}) => user_id === id)?.profile?.display_name
})
const tie = computed(() => {
	const latest = sessions.value[0]
	const poll = latest?.poll
	if (!latest?.poll_id || !poll?.closed_at || poll.winning_option_id || latest.film || poll.options.length < 2) return null
	return {pollId: latest.poll_id, reel: latest.reel_number, nominatorId: poll.nominator_id, nominator: poll.nominator?.display_name}
})
const canBreakTie = computed(() => !!tie.value && !club.openBallot && (club.isAdmin || tie.value.nominatorId === user.user?.id))
const tieStatus = computed(() => {
	if (!tie.value || club.openBallot) return null
	return canBreakTie.value
		? `Reel ${tie.value.reel} ended in a tie. You choose the feature.`
		: `Reel ${tie.value.reel} ended in a tie. Waiting on ${tie.value.nominator ?? 'the nominator'} to choose the feature.`
})
const canNominate = computed(() => club.ballotReady && !club.openBallot && !tie.value && !!currentNominator.value && currentNominator.value === user.user?.id)
const deadline = computed(() => club.openBallot?.closes_at ? clubMoment(club.openBallot.closes_at, timezone.value) : null)

const next = computed(() => {
	let time = Infinity
	let result: {reel_number: number; screening_at: string; location: string | null} | null = null
	for (const row of sessions.value) {
		if (!row.screening_at) continue
		const at = Date.parse(row.screening_at)
		if (at >= now.value && at < time) {
			time = at
			result = {reel_number: row.reel_number, screening_at: row.screening_at, location: row.location}
		}
	}
	if (!result && club.openBallot?.session?.screening_at && Date.parse(club.openBallot.session.screening_at) >= now.value) {
		const {reel_number, screening_at, location} = club.openBallot.session
		return {reel_number, screening_at, location}
	}
	return result
})
const reelNumber = computed(() => club.openBallot?.session?.reel_number ?? next.value?.reel_number ?? ((sessions.value[0]?.reel_number ?? 0) + 1))
const nextNight = computed(() => next.value && [clubMoment(next.value.screening_at, timezone.value), next.value.location].filter(Boolean).join(', '))
const regularNight = computed(() => {
	const current = club.currentClub
	if (!current || current.screening_weekday === null || !current.screening_time) return null
	// January 4, 1970 was a Sunday. The stored time is already in the club's zone.
	const day = String(4 + current.screening_weekday).padStart(2, '0')
	return [clubMoment(`1970-01-${day}T${current.screening_time}Z`, 'UTC'), current.default_location].filter(Boolean).join(', ')
})

const members = computed(() => {
	const monthYear = new Intl.DateTimeFormat('en-US', {timeZone: timezone.value, month: 'long', year: 'numeric'})
	return [...club.members].sort((a, b) => Date.parse(a.joined_at) - Date.parse(b.joined_at)).map(({user_id, profile, club_title, joined_at}) => ({
		id: user_id, name: profile?.display_name || 'Club member', headshotUrl: profile?.headshot_url,
		title: club_title, since: monthYear.format(new Date(joined_at)), letterboxd: profile?.letterboxd_username,
	}))
})

const history = computed(() => {
	const formatter = new Intl.DateTimeFormat('en-US', {timeZone: timezone.value, year: 'numeric', month: '2-digit', day: '2-digit'})
	const parts = formatter.formatToParts(now.value)
	const today = ['year', 'month', 'day'].map((part) => parts.find(({type}) => type === part)?.value).join('-')
	return sessions.value
		.filter((row) => row.screening_at ? Date.parse(row.screening_at) < now.value : row.date < today || (row.date === today && row.film))
		.map((row) => {
			const film: FilmVM | null = row.film && {
				id: row.film.id, title: row.film.title, year: row.film.year,
				backdropPath: row.film.backdrop_path, tone: row.film.tone as FilmTone | null, dominantColor: row.film.dominant_color,
			}
			return {id: row.id, number: row.reel_number, date: clubCalendarDate(row.date), pollId: row.poll_id, film, nominator: row.poll?.nominator?.display_name}
		})
})
</script>
