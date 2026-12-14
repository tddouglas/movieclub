<template>
	<div class="mx-auto w-full max-w-[760px] px-5 pb-12 pt-6 sm:px-8 sm:pt-10">
		<p v-if="loading" class="text-mc-muted" role="status">Loading stats…</p>
		<p v-else-if="error" class="mc-error" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
		<template v-else-if="stats">
			<header class="flex items-center justify-between gap-3">
				<div class="flex min-w-0 flex-1 items-center gap-3">
					<MovieClubAvatar :member="avatar" :size="48"/>
					<div class="min-w-0">
						<h1 class="font-display text-[34px] font-semibold leading-none">{{ name }}</h1>
						<p class="mt-1 text-[13px] text-mc-muted">{{ stats.club_name }}, since {{ joined }}</p>
					</div>
				</div>
				<a v-if="person?.letterboxd_username" :href="`https://letterboxd.com/${encodeURIComponent(person.letterboxd_username)}/`"
					target="_blank" rel="noopener noreferrer" class="inline-flex min-h-[44px] shrink-0 items-center" aria-label="Open Letterboxd profile">
					<MovieClubChip tone="going" icon="link">Letterboxd</MovieClubChip>
				</a>
			</header>

			<section aria-label="Attendance" class="mt-[22px]">
				<StatRow :hero="hero" :stats="statItems"/>
				<p v-if="stats.nights === 0" class="mt-5 text-body-s text-mc-muted">{{ emptyCopy }}</p>
			</section>

			<section v-if="stats.last_nights.length" class="mt-[26px]">
				<h2 class="mb-2.5 text-[15px] font-semibold">{{ stripHeading }}</h2>
				<div class="-mr-5 sm:mr-0"><FilmStrip :frames="frames"/></div>
			</section>

			<section class="mt-[22px]" aria-label="Movie night trivia">
				<div class="flex min-h-[48px] items-center justify-between gap-4 border-t border-mc-border py-2.5 text-[14px]">
					<span class="text-mc-muted">Longest sit</span>
					<span class="text-right">{{ longest }}</span>
				</div>
				<div class="flex min-h-[48px] items-center justify-between gap-4 border-t border-mc-border py-2.5 text-[14px]">
					<span class="text-mc-muted">{{ self ? 'Director you keep nominating' : `Director ${name} keeps nominating` }}</span>
					<span class="text-right">{{ director }}</span>
				</div>
				<div class="border-t border-mc-border py-2.5 text-[14px]">
					<div class="flex min-h-[36px] items-center justify-between gap-4">
						<span class="text-mc-muted">Fell asleep during</span>
						<span v-if="!stats.fell_asleep.length" class="text-right">Nothing. Allegedly.</span>
					</div>
					<ul v-if="stats.fell_asleep.length" class="mt-1">
						<li v-for="nap in stats.fell_asleep" :key="nap.id" class="flex items-center justify-between gap-3">
							<span>{{ nap.film?.title ?? `Reel ${nap.reel_number}` }} <span v-if="nap.film" class="text-mc-muted">(Reel {{ nap.reel_number }})</span></span>
							<button v-if="nap.logged_by === user.user?.id || selectedId === user.user?.id" type="button"
								class="mc-btn mc-btn--ghost mc-btn--44 !text-mc-danger" :disabled="deletingId === nap.id"
								:aria-label="`Remove nap for ${nap.film?.title ?? `Reel ${nap.reel_number}`}`" @click="removeNap(nap.id)">
								Remove
							</button>
						</li>
					</ul>
					<button type="button" class="mc-btn mc-btn--ghost mc-btn--44 -ml-3 mt-1" @click="sheetOpen = true">
						<MovieClubIcon name="plus" :size="18"/>Log a nap
					</button>
				</div>
			</section>

			<section class="mt-5">
				<h2 class="mb-2 text-[15px] font-semibold">{{ self ? 'Your color script' : `${name}’s color script` }}</h2>
				<ColorScript v-if="colors.length" :films="colors"/>
				<p v-else class="text-body-s text-mc-muted">No films watched with the club yet.</p>
				<p v-if="colors.length" class="mt-2 text-[13px] text-mc-muted">Every film {{ self ? 'you’ve' : `${name} has` }} watched with the club, one stripe each.</p>
			</section>

			<section class="mt-6">
				<h2 class="mb-2.5 text-[15px] font-semibold">{{ self ? 'Your latest review' : `${name}’s latest review` }}</h2>
				<template v-if="stats.latest_review">
					<SubtitleReview :film="filmVM(stats.latest_review.movie)" :body="reviewExcerpt" :rating="stats.latest_review.rating" :source-label="reviewLabel"/>
					<a v-if="reviewUrl" :href="reviewUrl" target="_blank" rel="noopener noreferrer" class="mc-navlink mt-2 underline underline-offset-4">Read on Letterboxd</a>
				</template>
				<p v-else class="text-body-s text-mc-muted">No reviews yet.</p>
			</section>

			<section v-if="members.length > 1" aria-labelledby="stats-members" class="mt-8 border-t border-mc-border pt-5">
				<h2 id="stats-members" class="mb-3 text-[15px] font-semibold">Everyone in the club</h2>
				<ul class="flex flex-wrap gap-2">
					<li v-for="member in members" :key="member.id">
						<router-link :to="member.to" :aria-current="member.id === selectedId ? 'page' : undefined"
							class="inline-flex min-h-[44px] items-center gap-2 rounded-pill border border-mc-border py-1 pl-1 pr-3.5 text-[14px] hover:bg-mc-raised aria-[current=page]:bg-mc-raised">
							<MovieClubAvatar :member="member" :size="32"/>{{ member.name }}
						</router-link>
					</li>
				</ul>
			</section>

			<SleepLogSheet v-if="club.currentClubId" :open="sheetOpen" :club-id="club.currentClubId" :subject-id="selectedId" :members="members"
				@close="sheetOpen = false" @saved="reload"/>
		</template>
	</div>
</template>

<script setup lang="ts">
import {computed, ref, watch} from 'vue'
import {useRoute} from 'vue-router'
import {supabase} from '@/database/supabaseClient'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'
import {useToast} from '@/composables/useToast'
import {useMemberStats, type StatsFilm} from '@/composables/useMemberStats'
import {dayAndTime} from '@/components/ballot/ballotHelpers'
import type {FilmStripFrame, FilmVM, StatHero, StatItem} from '@/types/film'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import MovieClubChip from '@/components/movieClubUI/MovieClubChip.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import StatRow from '@/components/film/StatRow.vue'
import FilmStrip from '@/components/film/FilmStrip.vue'
import ColorScript from '@/components/film/ColorScript.vue'
import SubtitleReview from '@/components/film/SubtitleReview.vue'
import SleepLogSheet from '@/components/stats/SleepLogSheet.vue'

const club = useClubStore()
const user = useUserStore()
const route = useRoute()
const toast = useToast()
const {stats, profile, upcoming, loading, error, load, refresh, clear} = useMemberStats()
const sheetOpen = ref(false)
const deletingId = ref('')
const selectedId = computed(() => typeof route.params.userId === 'string' ? route.params.userId : user.user?.id ?? '')
const self = computed(() => selectedId.value === user.user?.id)
const person = computed(() => club.members.find(member => member.user_id === selectedId.value)?.profile ?? (self.value ? user.profile : null) ?? profile.value)
const name = computed(() => person.value?.display_name?.trim() || 'New member')
const avatar = computed(() => ({id: selectedId.value, name: name.value, headshotUrl: person.value?.headshot_url ?? null}))
const members = computed(() => club.members.map(({user_id, profile: memberProfile}) => ({
	id: user_id,
	name: memberProfile?.display_name?.trim() || 'New member',
	headshotUrl: memberProfile?.headshot_url ?? null,
	to: user_id === user.user?.id ? {name: 'stats'} : {name: 'member-stats', params: {userId: user_id}},
})))

watch([() => club.currentClubId, selectedId, () => club.currentClub?.timezone], ([clubId, id, timeZone]) => {
	sheetOpen.value = false
	if (clubId && id) void load(clubId, id, timeZone || 'UTC')
	else clear()
}, {immediate: true})

function reload() {
	if (!club.currentClubId || !selectedId.value) return
	refresh(club.currentClubId, selectedId.value, club.currentClub?.timezone || 'UTC')
		.catch(() => toast.show('Couldn’t refresh these stats.', {tone: 'danger'}))
}

const numberWords = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine']
function countWord(count: number) {
	return Number.isInteger(count) && count >= 0 && count < 10 ? numberWords[count] : String(count)
}
function filmVM(film: StatsFilm): FilmVM {
	return {id: film.id, title: film.title, backdropPath: film.backdrop_path, tone: film.tone, dominantColor: film.dominant_color}
}

const joined = computed(() => stats.value ? new Intl.DateTimeFormat('en-US', {
	timeZone: club.currentClub?.timezone || 'UTC', month: 'long', year: 'numeric',
}).format(new Date(stats.value.joined_at)) : '')
const hero = computed<StatHero>(() => {
	const nights = stats.value?.nights ?? 0
	const missed = stats.value?.missed ?? 0
	const who = self.value ? 'You’ve' : `${name.value} has`
	return {
		value: nights,
		sentence: `${nights === 1 ? 'night' : 'nights'} at ${stats.value?.club_name ?? ''}.`,
		subsentence: missed ? `${who} missed ${countWord(missed)}.` : nights ? `${who} made every one.` : 'Nothing to miss yet.',
	}
})
const statItems = computed<StatItem[]>(() => {
	const streak = stats.value?.current_streak ?? 0
	return [
		{value: `${stats.value?.attendance_pct ?? 0}%`, caption: 'attendance'},
		{value: streak, caption: `${streak === 1 ? 'night' : 'nights'} in a row`},
		{
			value: `${stats.value?.picks_won ?? 0} of ${stats.value?.picks_total ?? 0}`,
			caption: self.value ? 'of your picks won' : `of ${name.value}’s picks won`,
		},
	]
})
const stripHeading = computed(() => {
	const count = stats.value?.last_nights.length ?? 0
	return `${self.value ? 'Your' : `${name.value}’s`} last ${count === 1 ? '' : `${countWord(count)} `}night${count === 1 ? '' : 's'}`
})
const frames = computed<FilmStripFrame[]>(() => (stats.value?.last_nights ?? []).map(night => ({
	film: night.film ? filmVM(night.film) : undefined,
	missed: !night.attended,
	label: night.attended && !night.film ? 'film not recorded' : undefined,
})))
const longest = computed(() => {
	const sit = stats.value?.longest_sit
	if (!sit) return 'Not yet.'
	const hours = Math.floor(sit.runtime_minutes / 60)
	const minutes = sit.runtime_minutes % 60
	return `${sit.title}, ${hours ? `${hours}h ` : ''}${minutes}m`
})
const director = computed(() => {
	const top = stats.value?.top_nominated_director
	return top ? `${top.director}, ${countWord(top.count)} times` : 'Not yet.'
})
const colors = computed<FilmVM[]>(() => (stats.value?.color_script ?? []).map((film, index) => ({
	id: String(index), title: film.title, tone: film.tone,
	dominantColor: film.dominant_color ?? (film.tone ? `var(--mc-tone-${film.tone})` : null),
})))
// A subtitle is a line or two, not a paragraph: end on a sentence if one fits, otherwise on a word.
const reviewExcerpt = computed(() => {
	const text = stats.value?.latest_review?.body?.trim().replace(/\s+/g, ' ') ?? ''
	if (text.length <= 84) return text
	const sentence = text.slice(0, 84).match(/^.*[.!?](?=\s|$)/)?.[0]
	if (sentence && sentence.length >= 30) return sentence
	const end = text.slice(0, 78).lastIndexOf(' ')
	return `${text.slice(0, end > 0 ? end : 78)}…`
})
const reviewUrl = computed(() => {
	const url = stats.value?.latest_review?.source_url
	return url?.startsWith('https://letterboxd.com/') ? url : null
})
const reviewLabel = computed(() => {
	const reel = stats.value?.latest_review?.reel_number
	return reel ? `Reel ${reel}${reviewUrl.value ? ', from Letterboxd' : ''}` : (reviewUrl.value ? 'From Letterboxd' : '')
})
const firstNight = computed(() => {
	const next = upcoming.value
	if (next?.screening_at) return dayAndTime(next.screening_at, club.currentClub?.timezone || 'UTC')
	if (next?.date) return new Intl.DateTimeFormat('en-US', {timeZone: 'UTC', weekday: 'long'}).format(new Date(`${next.date}T12:00:00Z`))
	const weekday = club.currentClub?.screening_weekday
	if (weekday === null || weekday === undefined) return ''
	return new Intl.DateTimeFormat('en-US', {timeZone: 'UTC', weekday: 'long'}).format(new Date(Date.UTC(2023, 0, 1 + weekday, 12)))
})
const emptyCopy = computed(() => self.value
	? `No nights yet. ${firstNight.value ? `Your first one’s ${firstNight.value}.` : 'The first one is still to be scheduled.'}`
	: `${name.value} has no nights yet. ${firstNight.value ? `First up: ${firstNight.value}.` : 'The first one is still to be scheduled.'}`)

async function removeNap(id: string) {
	if (deletingId.value) return
	deletingId.value = id
	const {data, error: deleteError} = await supabase.from('sleep_log').delete().eq('id', id).select('id').maybeSingle()
	deletingId.value = ''
	if (deleteError || !data) {
		toast.show('Couldn’t remove that nap. Try again.', {tone: 'danger'})
		return
	}
	toast.show('Nap removed.')
	reload()
}
</script>
