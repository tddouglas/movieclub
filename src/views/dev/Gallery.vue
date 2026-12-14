<template>
	<main class="mx-auto max-w-[1200px] px-5 py-10 sm:px-8 sm:py-16">
		<header class="mb-12">
			<p class="mc-label mb-3">Movieclub design system</p>
			<h1 class="font-display text-display-m sm:text-display-l">Component gallery</h1>
			<p class="mt-3 text-mc-muted">Film, club and action components in their different states.</p>
		</header>

		<section class="gallery-section">
			<h2 class="gallery-heading">Ballot cells</h2>
			<p class="gallery-description">Default, your vote, feature and closed without votes. The first two can be selected with mouse or keyboard.</p>
			<div class="grid grid-cols-2 lg:grid-cols-4 gap-x-3 gap-y-6">
				<BallotCell v-model="selected" :film="films[0]" state="default" name="gallery-ballot" value="one"/>
				<BallotCell v-model="selected" :film="films[1]" state="default" name="gallery-ballot" value="two"/>
				<BallotCell :film="films[2]" state="feature" :count="5" name="closed-ballot" value="three"/>
				<BallotCell :film="films[3]" state="closed" :count="0" name="closed-ballot" value="four"/>
			</div>
		</section>

		<section class="gallery-section">
			<h2 class="gallery-heading">Stills and type cards</h2>
			<p class="gallery-description">Still with credit, grayscale, a missing backdrop and a deliberately invalid backdrop.</p>
			<div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
				<FilmStill :film="films[0]" credit/>
				<FilmStill :film="films[1]" grayscale/>
				<FilmStill :film="noStill"/>
				<FilmStill :film="badStill"/>
			</div>
			<div class="grid grid-cols-2 lg:grid-cols-4 gap-3 mt-3">
				<TypeCard v-for="film in toneFilms" :key="film.id" :film="film"/>
			</div>
		</section>

		<section class="gallery-section">
			<h2 class="gallery-heading">Winner title card</h2>
			<div class="max-w-[550px]"><TitleCard :film="films[0]" kicker="Friday’s feature"/></div>
		</section>

		<section class="gallery-section">
			<h2 class="gallery-heading">Nominator note and vote status</h2>
			<div class="grid gap-8 sm:grid-cols-2">
				<NominatorNote :member="members[0]" note="Two I’ve seen ten times, two I’ve been saving for you."/>
				<div class="space-y-6">
					<VoteStatus :voted="members.slice(0, 2)" :waiting="members.slice(2)"/>
					<VoteStatus :voted="members" :waiting="[]"/>
				</div>
			</div>
		</section>

		<section class="gallery-section">
			<h2 class="gallery-heading">Stats, film strip and color script</h2>
			<div class="max-w-[640px] space-y-8">
				<StatRow :hero="{ value: 31, sentence: 'nights at The Late Show.', subsentence: 'You’ve missed seven.' }" :stats="stats" size="lg"/>
				<div><p class="text-mc-muted mb-2">Your last eight nights</p><FilmStrip :frames="frames" size="lg"/></div>
				<div><p class="text-mc-muted mb-2">Your color script</p><ColorScript :films="toneFilms"/></div>
			</div>
		</section>

		<section class="gallery-section">
			<h2 class="gallery-heading">Subtitled review</h2>
			<div class="max-w-[640px]"><SubtitleReview :film="films[2]" body="I could watch this forever." :rating="4.5" source-label="Reel 44, from Letterboxd" size="lg"/></div>
		</section>

		<section class="gallery-section">
			<h2 class="gallery-heading">Avatars and chips</h2>
			<div class="flex flex-wrap items-center gap-6 mb-6">
				<MovieClubAvatar :member="members[0]" ring="nominator"/>
				<MovieClubAvatar :member="members[1]" :size="48"/>
				<MovieClubAvatar :member="photoMember" :size="48"/>
			</div>
			<div class="flex flex-wrap gap-3">
				<MovieClubChip tone="going" icon="check">Going</MovieClubChip>
				<MovieClubChip tone="spotlight" icon="star">Nominator</MovieClubChip>
				<MovieClubChip tone="action" dot>Voting open</MovieClubChip>
				<MovieClubChip tone="neutral">Reel 47</MovieClubChip>
				<MovieClubChip outline>Optional</MovieClubChip>
			</div>
		</section>

		<section class="gallery-section">
			<h2 class="gallery-heading">RSVP</h2>
			<div class="max-w-[430px] space-y-3">
				<RsvpSegmented v-model="rsvp"/>
				<RsvpSegmented model-value="going" label="Going example"/>
				<RsvpSegmented model-value="maybe" label="Maybe example"/>
				<RsvpSegmented model-value="cant" label="Can't example"/>
			</div>
		</section>

		<section class="gallery-section">
			<h2 class="gallery-heading">Sheet and toasts</h2>
			<div class="flex flex-wrap gap-3">
				<button type="button" class="mc-btn mc-btn--secondary" @click="sheetOpen = true">Open sheet</button>
				<button type="button" class="mc-btn mc-btn--secondary" @click="toast.show('Vote cast. Results Thursday at 6 PM.')">Neutral toast</button>
				<button type="button" class="mc-btn mc-btn--secondary" @click="toast.show('You’re going.', { tone: 'going' })">Going toast</button>
				<button type="button" class="mc-btn mc-btn--secondary" @click="toast.show('Couldn’t save your vote.', { tone: 'danger', action: { label: 'Try again', onClick: retryToast } })">Danger toast</button>
			</div>
			<MovieClubSheet :open="sheetOpen" title="Friday’s screening" @close="sheetOpen = false">
				<p class="mb-5 text-mc-muted">Friday at 8, Tyler’s place.</p>
				<button type="button" class="mc-btn mc-btn--primary" @click="sheetOpen = false">Got it</button>
			</MovieClubSheet>
		</section>
	</main>
</template>

<script setup lang="ts">
import { ref } from 'vue'
import BallotCell from '@/components/film/BallotCell.vue'
import ColorScript from '@/components/film/ColorScript.vue'
import FilmStill from '@/components/film/FilmStill.vue'
import FilmStrip from '@/components/film/FilmStrip.vue'
import NominatorNote from '@/components/film/NominatorNote.vue'
import StatRow from '@/components/film/StatRow.vue'
import SubtitleReview from '@/components/film/SubtitleReview.vue'
import TitleCard from '@/components/film/TitleCard.vue'
import TypeCard from '@/components/film/TypeCard.vue'
import VoteStatus from '@/components/film/VoteStatus.vue'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import MovieClubChip from '@/components/movieClubUI/MovieClubChip.vue'
import MovieClubSheet from '@/components/movieClubUI/MovieClubSheet.vue'
import RsvpSegmented from '@/components/movieClubUI/RsvpSegmented.vue'
import { useToast } from '@/composables/useToast'
import type { FilmStripFrame, FilmVM, MemberVM, RsvpStatus, StatItem } from '@/types/film'

const films: FilmVM[] = [
	{ id: 'mood', title: 'In the Mood for Love', director: 'Wong Kar-wai', year: 2000, runtimeMinutes: 98, backdropPath: '/ffQFnAUm2Uu4RU0nijpjPRf9TBT.jpg', tone: 'red' },
	{ id: 'fight', title: 'Fight Club', director: 'David Fincher', year: 1999, runtimeMinutes: 139, backdropPath: '/hZkgoQYus5vegHoetLkCJzb17zJ.jpg', tone: 'teal' },
	{ id: 'pulp', title: 'Pulp Fiction', director: 'Quentin Tarantino', year: 1994, runtimeMinutes: 154, backdropPath: '/suaEOtk1N1sgg2MTM7oZd2cfVp3.jpg', tone: 'gold' },
	{ id: 'blade', title: 'Blade Runner', director: 'Ridley Scott', year: 1982, runtimeMinutes: 118, backdropPath: '/ilRyazdMJwN05exqhwK4tMKBYZs.jpg', tone: 'ink' },
]
const noStill: FilmVM = { id: 'nostill', title: 'A film without a still', tone: 'gold', dominantColor: '#c69255' }
const badStill: FilmVM = { id: 'badstill', title: 'A broken backdrop', backdropPath: '/movieclub-gallery-not-a-real-backdrop.jpg', tone: 'teal', dominantColor: '#116889' }
// Dominant colors as the tmdb function derives them from each film's still.
const toneFilms: FilmVM[] = [
	{ id: 'mood', title: 'In the Mood for Love', tone: 'red', dominantColor: '#ad6255' },
	{ id: 'alien', title: 'Alien', tone: 'gold', dominantColor: '#758d3a' },
	{ id: 'blade', title: 'Blade Runner 2049', tone: 'red', dominantColor: '#732a89' },
	{ id: 'heat', title: 'Heat', tone: 'ink', dominantColor: '#98a9be' },
]
const members: MemberVM[] = [
	{ id: 'tyler', name: 'Tyler' },
	{ id: 'maya', name: 'Maya Chen' },
	{ id: 'sam', name: 'Sam' },
	{ id: 'jules', name: 'Jules' },
]
const photoMember: MemberVM = { id: 'photo', name: 'Wong Kar-wai', headshotUrl: 'https://image.tmdb.org/t/p/w185/cHW4xmQaHkoXIg5TZ0om6XyHuSJ.jpg' }
const frames: FilmStripFrame[] = [
	{ film: films[0] }, { film: films[1] }, { missed: true }, { film: films[2] },
	{ film: noStill }, { film: films[3] }, { missed: true }, { film: films[0] },
]
const stats: StatItem[] = [
	{ value: '82%', caption: 'attendance' },
	{ value: 4, caption: 'in a row' },
	{ value: '2 of 5', caption: 'picks won' },
]
const selected = ref('two')
const rsvp = ref<RsvpStatus | null>(null)
const sheetOpen = ref(false)
const toast = useToast()
function retryToast() {
	toast.show('Try again when you’re ready.')
}
</script>

<style scoped>
.gallery-section { margin-bottom: 64px; }
.gallery-heading { font: var(--mc-title); margin-bottom: 12px; }
.gallery-description { color: var(--mc-text-muted); margin-bottom: 20px; }
</style>
