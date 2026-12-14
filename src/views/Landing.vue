<template>
	<div id="top" class="bg-mc-bg text-mc-text">
		<header class="absolute inset-x-0 top-0 z-20">
			<div class="mx-auto flex min-h-[88px] max-w-[1200px] items-center justify-between gap-3 px-5 py-3 md:px-[clamp(20px,5vw,48px)]">
				<a href="#top" aria-label="Movieclub home" class="flex shrink-0"><MovieClubWordmark :size="32"/></a>
				<nav aria-label="Primary" class="flex items-center gap-2 md:gap-7">
					<a href="#how" class="hidden min-h-11 items-center text-[15px] font-medium md:inline-flex">How it works</a>
					<a href="#remember" class="hidden min-h-11 items-center text-[15px] font-medium md:inline-flex">Stats</a>
					<a href="#reviews" class="hidden min-h-11 items-center text-[15px] font-medium md:inline-flex">Letterboxd</a>
					<router-link to="/login" class="inline-flex min-h-11 items-center px-2 text-[15px] font-medium">Log in</router-link>
					<router-link :to="startClub" class="mc-btn mc-btn--primary">Start a club</router-link>
				</nav>
			</div>
		</header>

		<main>
			<section class="bg-mc-letterbox">
				<div class="relative">
					<FilmStill :film="heroFilm" size="w1280" credit class="!h-[540px] !aspect-auto !rounded-none md:!h-[688px]"/>
					<div aria-hidden="true" class="pointer-events-none absolute inset-x-0 bottom-0 z-[4] h-[260px] bg-gradient-to-t from-mc-letterbox via-mc-letterbox/60 to-transparent"/>
					<div aria-hidden="true" class="pointer-events-none absolute inset-x-0 top-0 z-[4] h-36 bg-gradient-to-b from-mc-letterbox/70 to-transparent"/>
				</div>
				<div class="relative z-[6] mx-auto -mt-[145px] flex max-w-[1200px] flex-wrap items-end gap-10 px-5 pb-[clamp(64px,8vw,112px)] md:-mt-[170px] md:px-[clamp(20px,5vw,48px)]">
					<div class="flex min-w-0 flex-[999_1_640px] flex-col gap-[22px]">
						<h1 class="font-display text-[clamp(52px,7vw,104px)] font-semibold leading-[0.88] tracking-[-0.025em] [text-wrap:balance]">Stop arguing about <i class="font-medium">what</i> to watch.</h1>
						<p class="max-w-[560px] text-[clamp(17px,1.5vw,20px)] leading-[1.55] text-mc-muted">One friend picks three or four films each week. Everyone else votes, and by Friday the night’s decided. Movieclub remembers who showed up, whose picks won, and what everybody thought on Letterboxd.</p>
						<div class="flex flex-wrap gap-3 pt-1">
							<router-link :to="startClub" class="mc-btn mc-btn--primary">Start a club</router-link>
							<a href="#how" class="mc-btn mc-btn--secondary">How it works</a>
						</div>
					</div>
					<div class="mc-grain ml-auto flex w-full max-w-[340px] flex-[1_1_300px] flex-col gap-1.5 rounded-frame bg-mc-title-card px-6 py-[22px] shadow-overlay">
						<span class="text-[13px] text-mc-spotlight-soft">Now showing at The Late Show</span>
						<span class="font-display text-[36px] font-semibold leading-[0.95] text-mc-spotlight">In the Mood <i class="font-medium">for</i> Love</span>
						<span class="mt-1 text-[14px]">Friday at 8. Won 5 votes to 4.</span>
					</div>
				</div>
			</section>

			<section id="how" class="py-[clamp(80px,9vw,128px)]">
				<div class="mx-auto flex max-w-[1200px] flex-col gap-[clamp(64px,8vw,112px)] px-5 md:px-[clamp(20px,5vw,48px)]">
					<div class="grid items-center gap-[clamp(32px,6vw,88px)] md:grid-cols-2">
						<FilmStill :film="greatBeauty" credit class="!h-[280px] !aspect-auto md:!h-[340px]"/>
						<div class="flex max-w-[460px] flex-col gap-3.5">
							<span aria-hidden="true" class="-ml-1 font-display text-[88px] font-medium italic leading-[0.7] text-mc-spotlight">1</span>
							<h2 class="font-display text-[clamp(36px,4vw,52px)] font-semibold leading-[0.96]">One friend picks.</h2>
							<p class="text-[17px] leading-[1.6] text-mc-muted">Each week someone new is up. They choose three or four films, from search or straight off their Letterboxd watchlist, and can add a line about why.</p>
						</div>
					</div>
					<div class="grid items-center gap-[clamp(32px,6vw,88px)] md:grid-cols-2">
						<div class="flex max-w-[460px] flex-col gap-3.5 md:justify-self-end">
							<span aria-hidden="true" class="-ml-1 font-display text-[88px] font-medium italic leading-[0.7] text-mc-spotlight">2</span>
							<h2 class="font-display text-[clamp(36px,4vw,52px)] font-semibold leading-[0.96]">Everyone votes.</h2>
							<p class="text-[17px] leading-[1.6] text-mc-muted">Votes stay hidden until Thursday night, so nobody just follows the group. Then the winner goes up for the whole club at once.</p>
						</div>
						<fieldset class="grid min-w-0 grid-cols-2 gap-3.5 rounded-frame bg-mc-surface p-[22px]">
							<legend class="sr-only">Example ballot</legend>
							<BallotCell v-for="film in ballotFilms" :key="film.id" v-model="exampleVote" :film="film" name="landing-ballot" :value="film.id"/>
						</fieldset>
					</div>
					<div class="grid items-center gap-[clamp(32px,6vw,88px)] md:grid-cols-2">
						<FilmStill :film="moonlight" credit class="!h-[280px] !aspect-auto md:!h-[340px]"/>
						<div class="flex max-w-[460px] flex-col gap-3.5">
							<span aria-hidden="true" class="-ml-1 font-display text-[88px] font-medium italic leading-[0.7] text-mc-spotlight">3</span>
							<h2 class="font-display text-[clamp(36px,4vw,52px)] font-semibold leading-[0.96]">Friday, you watch.</h2>
							<p class="text-[17px] leading-[1.6] text-mc-muted">RSVP, bring something to share, and log your review afterward. Long ones get an intermission. It all goes into the club’s history.</p>
						</div>
					</div>
				</div>
			</section>

			<section id="remember" class="border-t border-mc-border py-[clamp(80px,9vw,128px)]">
				<div class="mx-auto grid max-w-[1200px] items-center gap-14 px-5 md:grid-cols-2 md:px-[clamp(20px,5vw,48px)]">
					<div class="flex max-w-[480px] flex-col gap-[18px]">
						<h2 class="font-display text-[clamp(44px,5.4vw,72px)] font-semibold leading-[0.95]">The club <i class="font-medium">remembers.</i></h2>
						<p class="text-[18px] leading-[1.6] text-mc-muted">Who never misses a Friday, whose picks keep winning, which director someone can’t stop nominating. Every night goes on the strip.</p>
					</div>
					<div class="flex min-w-0 flex-col gap-7">
						<FilmStrip :frames="frames" size="lg"/>
						<StatRow :hero="{ value: 31, sentence: 'nights at The Late Show.', subsentence: 'You’ve missed seven.' }" :stats="stats" size="lg"/>
						<p class="border-t border-mc-border pt-3.5 text-[15px] text-mc-muted">Longest sit: <span class="text-mc-text">Ran, 2h 42m.</span> Most nominated: <span class="text-mc-text">Wong Kar-wai.</span></p>
					</div>
				</div>
			</section>

			<section id="reviews" class="border-t border-mc-border">
				<div class="relative">
					<SubtitleReview :film="hatefulEight" body="Three hours, one cabin, zero regrets. Mostly zero." :rating="4" source-label="Sam, Reel 44, from Letterboxd" size="lg" class="landing-review"/>
					<span class="landing-review-credit pointer-events-none absolute right-2 z-[4] text-[11px] italic text-mc-text/80">The Hateful Eight (2015)</span>
				</div>
				<div class="mx-auto grid max-w-[1200px] gap-10 px-5 pb-[clamp(80px,9vw,128px)] pt-12 md:grid-cols-2 md:gap-14 md:px-[clamp(20px,5vw,48px)]">
					<h2 class="font-display text-[clamp(44px,5.4vw,72px)] font-semibold leading-[0.95]">Reviews, <i class="font-medium">subtitled.</i></h2>
					<div class="flex flex-col items-start gap-[22px]">
						<p class="text-[18px] leading-[1.6] text-mc-muted">Connect Letterboxd or another review service and your ratings show up under every film the club has watched. Nobody writes a review twice, and the best lines end up on the night’s still.</p>
						<router-link :to="startClub" class="mc-btn mc-btn--secondary">Connect Letterboxd</router-link>
					</div>
				</div>
			</section>

			<section id="start" class="relative bg-mc-letterbox">
				<FilmStill :film="bladeRunner" size="w1280" credit class="!h-[560px] !aspect-auto !rounded-none md:!h-[620px]"/>
				<div aria-hidden="true" class="pointer-events-none absolute inset-0 z-[4] bg-gradient-to-r from-mc-letterbox/90 via-mc-letterbox/60 to-mc-letterbox/20"/>
				<div class="absolute inset-0 z-[6] flex items-center">
					<div class="mx-auto flex w-full max-w-[1200px] flex-col items-start gap-6 px-5 md:px-[clamp(20px,5vw,48px)]">
						<h2 class="max-w-[9.5em] font-display text-[clamp(50px,7vw,104px)] font-semibold leading-[0.9] tracking-[-0.02em] [text-wrap:balance]">Start a club before <i class="font-medium">Friday.</i></h2>
						<p class="max-w-[440px] text-[18px] leading-[1.55]">Invite a few friends, pick who goes first, and let the ballot do the arguing.</p>
						<router-link :to="startClub" class="mc-btn mc-btn--primary mc-btn--56">Start a club</router-link>
					</div>
				</div>
			</section>
		</main>

		<footer class="border-t border-mc-border">
			<div class="mx-auto flex max-w-[1200px] flex-wrap items-center justify-between gap-4 px-5 pb-10 pt-8 md:px-[clamp(20px,5vw,48px)]">
				<MovieClubWordmark :size="24"/>
				<div class="text-[13px] text-mc-muted md:text-right">
					<p>© {{ new Date().getFullYear() }} Movieclub. House lights up.</p>
					<p class="mt-2">This product uses the TMDB API but is not endorsed or certified by TMDB.</p>
				</div>
			</div>
		</footer>
	</div>
</template>

<script setup lang="ts">
import { ref } from 'vue'
import BallotCell from '@/components/film/BallotCell.vue'
import FilmStill from '@/components/film/FilmStill.vue'
import FilmStrip from '@/components/film/FilmStrip.vue'
import StatRow from '@/components/film/StatRow.vue'
import SubtitleReview from '@/components/film/SubtitleReview.vue'
import MovieClubWordmark from '@/components/movieClubUI/MovieClubWordmark.vue'
import type { FilmStripFrame, FilmVM, StatItem } from '@/types/film'

const startClub = { path: '/signup', query: { intent: 'start' } }
const greatBeauty: FilmVM = { id: 'great-beauty', title: 'The Great Beauty', year: 2013, backdropPath: '/4T5d7KGrpx3BTDq9IKm6KpMeeNp.jpg' }
const heroFilm: FilmVM = { ...greatBeauty, backdropPath: '/fppEv5zPCjslzW0bml1n2EUh93N.jpg' }
const mood: FilmVM = { id: 'mood', title: 'In the Mood for Love', year: 2000, director: 'Wong Kar-wai', runtimeMinutes: 98, backdropPath: '/ffQFnAUm2Uu4RU0nijpjPRf9TBT.jpg' }
const moonlight: FilmVM = { id: 'moonlight', title: 'Moonlight', year: 2016, director: 'Barry Jenkins', runtimeMinutes: 111, backdropPath: '/hgTTonx5TLeIvwbFUGMsKYqsd4J.jpg' }
const ran: FilmVM = { id: 'ran', title: 'Ran', year: 1985, director: 'Akira Kurosawa', runtimeMinutes: 162, backdropPath: '/vxEfLEdPbUJW8ZD9ymGQ6ZJzuyf.jpg' }
const bladeRunner: FilmVM = { id: 'blade-runner-2049', title: 'Blade Runner 2049', year: 2017, director: 'Denis Villeneuve', runtimeMinutes: 164, backdropPath: '/m7ynwXIvSnhxQPR6pOICrC0L2sO.jpg' }
const hatefulEight: FilmVM = { id: 'hateful-eight', title: 'The Hateful Eight', year: 2015, backdropPath: '/xxKs3G7NdIusxaC6f929M4mYeSF.jpg' }
const ballotFilms = [mood, moonlight, ran, bladeRunner]
const exampleVote = ref(mood.id)
const frames: FilmStripFrame[] = [
	{ film: mood }, { film: moonlight }, { missed: true }, { film: ran }, { film: bladeRunner },
	{ film: greatBeauty }, { missed: true }, { film: hatefulEight }, { film: mood }, { film: moonlight },
]
const stats: StatItem[] = [
	{ value: '82%', caption: 'Tyler’s attendance' },
	{ value: 4, caption: 'nights in a row' },
	{ value: '2 of 5', caption: 'of his picks won' },
]
</script>

<style scoped>
.landing-review :deep(> div:first-child > div) {
	height: clamp(300px, 43vw, 560px);
	aspect-ratio: auto;
	border-radius: 0;
}
.landing-review :deep(.mc-subtitle) {
	bottom: 48px;
	font-size: clamp(17px, 2vw, 26px);
}
.landing-review :deep(> div:nth-child(2)) {
	width: 100%;
	max-width: 1200px;
	margin: 0 auto;
	padding: 0 clamp(20px, 5vw, 48px);
}
.landing-review-credit {
	top: calc(clamp(300px, 43vw, 560px) - 24px);
	text-shadow: var(--mc-subtitle-shadow);
}
</style>
