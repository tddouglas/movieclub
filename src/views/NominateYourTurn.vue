<template>
	<NominateGate step="your-turn" v-slot="{ defaults, turnOf }">
		<div class="relative h-[280px] bg-mc-letterbox sm:h-[320px] lg:h-[348px]">
			<FilmStill v-if="hero" :film="hero" size="w1280" class="!h-full !aspect-auto !rounded-none"/>
			<div v-else class="mc-grain h-full bg-mc-surface" aria-hidden="true"/>
			<div aria-hidden="true" class="absolute inset-x-0 bottom-0 z-[4] h-3/5 bg-gradient-to-t from-mc-bg to-transparent"/>
			<div aria-hidden="true" class="absolute inset-x-0 top-0 z-[4] h-24 bg-gradient-to-b from-mc-letterbox/70 to-transparent"/>
			<div class="absolute inset-x-5 top-4 z-[5] mx-auto flex max-w-[1120px] items-start justify-between gap-3">
				<MovieClubChip tone="spotlight" icon="clapper" class="min-w-0"><span class="truncate">{{ turnOf ? `Sending for ${turnOf}` : 'You’re nominating' }}</span></MovieClubChip>
				<p v-if="hero?.backdropPath" class="pt-1 text-right text-[11px] italic text-mc-text [text-shadow:var(--mc-subtitle-shadow)]">
					{{ hero.title }}<template v-if="hero.year"> ({{ hero.year }})</template>
				</p>
			</div>
		</div>

		<section class="relative z-10 mx-auto -mt-[4.75rem] max-w-[640px] px-5 pb-5">
			<h1 class="break-words font-display text-[50px] font-semibold leading-[.94] tracking-[-.015em] sm:text-[64px]">
				<template v-if="turnOf">You’re sending {{ turnOf }}’s picks <em class="font-medium">this</em> week.</template>
				<template v-else>You’re picking <em class="font-medium">this</em> week.</template>
			</h1>
			<p class="mt-3 text-body text-mc-muted">
				Pick two to four films for {{ clubs.currentClub?.name }}.
				<template v-if="turnOf">It opens as {{ turnOf }}’s ballot when you send it.</template>
				<template v-else>The ballot opens when you send it.</template>
			</p>
			<ol class="mt-[18px] grid grid-cols-4 gap-2" aria-label="Your picks">
				<li v-for="position in 4" :key="position" class="grid h-[46px] min-w-0 place-items-center overflow-hidden rounded-frame border border-dashed border-mc-border-strong" :class="position > picks.length && 'font-display text-film-title italic text-mc-muted'">
					<span v-if="picks[position - 1]" class="line-clamp-2 px-1 text-center text-meta" :title="picks[position - 1].title">{{ picks[position - 1].title }}</span>
					<span v-else :aria-label="`Pick ${position} is empty`">{{ position }}</span>
				</li>
			</ol>
			<NominateSchedule v-if="defaults && clubs.currentClub" :defaults="defaults" :settings="clubs.currentClub"/>
			<div class="mt-2 grid gap-1 sm:grid-cols-2 sm:gap-3">
				<RouterLink to="/nominate/pick" class="mc-btn mc-btn--spotlight w-full">
					<MovieClubIcon name="clapper" :size="18"/>
					{{ picks.length ? 'Keep picking' : 'Start picking' }}
				</RouterLink>
				<RouterLink :to="{ path: '/nominate/pick', query: { source: 'watchlist' } }" class="mc-btn mc-btn--ghost w-full px-2">
					<MovieClubIcon name="link" :size="18"/>
					Pull from my Letterboxd watchlist
				</RouterLink>
			</div>
		</section>
	</NominateGate>
</template>

<script setup lang="ts">
import { computed, shallowRef, watch } from 'vue'
import { supabase } from '@/database/supabaseClient'
import { useClubStore } from '@/stores/club'
import { useNominateStore } from '@/stores/nominate'
import { useUserStore } from '@/stores/user'
import FilmStill from '@/components/film/FilmStill.vue'
import MovieClubChip from '@/components/movieClubUI/MovieClubChip.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import NominateGate from '@/components/nominate/NominateGate.vue'
import NominateSchedule from '@/components/nominate/NominateSchedule.vue'
import { draftFilm } from '@/components/nominate/nomination'
import type { FilmVM } from '@/types/film'

const clubs = useClubStore()
const nominate = useNominateStore()
const user = useUserStore()
const picks = computed(() => nominate.draft.picks)
const hero = shallowRef<FilmVM | null>(null)

watch([() => clubs.currentClubId, () => user.user?.id], async ([clubId, userId], _, onCleanup) => {
	let current = true
	onCleanup(() => { current = false })
	hero.value = null
	if (!clubId || !userId) return

	const history = await supabase.from('club_sessions').select('movie:movies!fk_club_sessions_movie!inner(*)')
		.eq('club_id', clubId).order('reel_number', { ascending: false }).limit(12)
	if (!current) return
	const historicalStill = history.data?.find(row => row.movie.backdrop_path)?.movie
	if (historicalStill) {
		hero.value = draftFilm(historicalStill)
		return
	}
	const watchlist = await supabase.from('watchlist_items').select('movie:movies!watchlist_items_movie_id_fkey!inner(*)')
		.eq('user_id', userId).order('added_on', { ascending: false, nullsFirst: false }).limit(12)
	if (!current) return
	const movie = watchlist.data?.find(row => row.movie.backdrop_path)?.movie ?? history.data?.[0]?.movie ?? watchlist.data?.[0]?.movie
	if (movie) hero.value = draftFilm(movie)
}, { immediate: true })
</script>
