<template>
	<NominateGate step="pick">
		<section class="mx-auto w-full max-w-[640px] px-5">
			<NominateHeader back="/nominate" back-label="Back to your turn" title="Pick films" :count="picks.length"
				class="sticky top-[calc(57px+env(safe-area-inset-top))] z-20 bg-mc-bg md:top-[calc(65px+env(safe-area-inset-top))]"/>
			<ol class="mt-2.5 grid grid-cols-4 gap-3" aria-label="Your picks">
				<li v-for="(pick, index) in slots" :key="index" class="relative aspect-video min-w-0 max-sm:min-h-[44px]">
					<template v-if="pick">
						<NominateThumb :film="draftFilm(pick)" class="h-full w-full"/>
						<button type="button" class="mc-icon-btn absolute -right-2 -top-2 z-[5] items-start justify-end p-1" :aria-label="`Remove ${pick.title}`" :disabled="pendingId !== null" @click="nominate.remove(pick.id)">
							<span class="grid size-6 place-items-center rounded-pill border-2 border-mc-bg bg-mc-raised"><MovieClubIcon name="close" :size="14"/></span>
						</button>
					</template>
					<div v-else class="grid h-full place-items-center rounded-frame border border-dashed" :class="index === picks.length ? 'border-mc-spotlight text-mc-spotlight' : 'border-mc-border-strong text-mc-muted'">
						<span v-if="index === 3" class="text-[11px] italic">optional</span>
						<MovieClubIcon v-else-if="index === picks.length" name="plus" :size="20"/>
						<span class="sr-only">Pick {{ index + 1 }} is empty</span>
					</div>
				</li>
			</ol>
			<p class="mt-2 text-meta text-mc-muted">Pick two to four films. You can reorder them on the next screen.</p>

			<div class="relative mt-4">
				<MovieClubIcon name="search" :size="20" class="pointer-events-none absolute left-3.5 top-3.5 text-mc-muted"/>
				<input ref="searchInput" v-model="input" class="mc-input pl-11 pr-12 [&::-webkit-search-cancel-button]:hidden" type="search"
					:aria-label="onWatchlist ? 'Filter your watchlist' : 'Search films'" :placeholder="onWatchlist ? 'Filter your watchlist' : 'Search films'" maxlength="200"/>
				<button v-if="input" type="button" class="mc-icon-btn absolute right-0.5 top-0.5 text-mc-muted" :aria-label="onWatchlist ? 'Clear filter' : 'Clear search'" @click="clearInput">
					<MovieClubIcon name="close" :size="20"/>
				</button>
			</div>
			<div class="mc-seg mt-2.5 flex w-full" role="group" aria-label="Where to pick from">
				<button type="button" class="mc-seg__item flex-1" :aria-pressed="!onWatchlist" @click="showSource(false)">Search</button>
				<button type="button" class="mc-seg__item flex-1" :aria-pressed="onWatchlist" @click="showSource(true)">My watchlist</button>
			</div>

			<p v-if="visibleError" class="mc-error mt-4" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ visibleError }}</p>
			<p v-else-if="onWatchlist ? watchlistLoading : searchLoading" class="mt-4 text-body-s text-mc-muted" role="status">
				{{ onWatchlist ? 'Opening your watchlist…' : 'Looking up films…' }}
			</p>
			<template v-else-if="onWatchlist && !watchlist.length">
				<p class="mt-4 text-body-s text-mc-muted">Nothing on your watchlist yet.</p>
				<RouterLink to="/profile" class="mc-btn mc-btn--secondary mc-btn--44 mt-3">Import your Letterboxd watchlist</RouterLink>
			</template>
			<p v-else-if="!results.length" class="mt-4 text-body-s text-mc-muted" role="status">
				{{ input.trim() ? 'No films found.' : 'Search by title or director.' }}
			</p>
			<ul v-else class="mt-1.5">
				<li v-for="result in results" :key="result.film.id" class="flex min-h-[70px] items-center gap-3 border-b border-mc-border py-2">
					<NominateThumb :film="result.film" class="h-10 w-[72px] shrink-0"/>
					<div class="min-w-0 flex-1">
						<p class="break-words font-display text-film-title font-semibold">{{ result.film.title }}</p>
						<p class="mt-0.5 text-meta text-mc-muted">
							{{ result.meta }}<span v-if="result.onWatchlist" class="text-mc-spotlight">{{ result.meta ? ', on your watchlist' : 'On your watchlist' }}</span>
						</p>
					</div>
					<button type="button" class="mc-btn mc-btn--secondary mc-btn--44 shrink-0" :disabled="result.picked || picks.length === 4 || pendingId !== null"
						:aria-label="`${result.picked ? 'Added' : 'Add'} ${result.film.title}`" @click="add(result)">
						{{ result.picked ? 'Added' : pendingId !== null && pendingId === result.tmdbId ? 'Adding…' : 'Add' }}
					</button>
				</li>
			</ul>

			<footer class="sticky bottom-[calc(60px+env(safe-area-inset-bottom))] z-10 -mx-5 mt-3 border-t border-mc-border bg-mc-bg px-5 pb-3 pt-3 md:bottom-0">
				<button type="button" class="mc-btn mc-btn--primary w-full" :disabled="picks.length < 2 || pendingId !== null" @click="router.push('/nominate/review')">
					{{ picks.length >= 2 ? 'Review picks' : picks.length === 1 ? 'Pick at least one more' : 'Pick at least two films' }}
				</button>
			</footer>
		</section>
	</NominateGate>
</template>

<script setup lang="ts">
import { computed, nextTick, ref, shallowRef, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { supabase } from '@/database/supabaseClient'
import { useUserStore } from '@/stores/user'
import { useNominateStore } from '@/stores/nominate'
import { useToast } from '@/composables/useToast'
import { useTmdb, type MovieRow, type TmdbResult } from '@/composables/useTmdb'
import NominateGate from '@/components/nominate/NominateGate.vue'
import NominateHeader from '@/components/nominate/NominateHeader.vue'
import NominateThumb from '@/components/nominate/NominateThumb.vue'
import { draftFilm, runtimeLabel, searchFilm } from '@/components/nominate/nomination'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import type { FilmVM } from '@/types/film'

type Result = { film: FilmVM; movie?: MovieRow; tmdbId: number | null; onWatchlist: boolean; picked: boolean; meta: string }

const route = useRoute()
const router = useRouter()
const user = useUserStore()
const nominate = useNominateStore()
const toast = useToast()
const { searchFilms, ensureMovie } = useTmdb()
const searchInput = ref<HTMLInputElement | null>(null)
const query = ref('')
const filter = ref('')
const watchlist = shallowRef<MovieRow[]>([])
const hits = shallowRef<TmdbResult[]>([])
const searchLoading = ref(false)
const watchlistLoading = ref(false)
const searchError = ref('')
const watchlistError = ref('')
const pendingId = ref<number | null>(null)
const picks = computed(() => nominate.draft.picks)
const slots = computed(() => Array.from({ length: 4 }, (_, index) => picks.value[index]))
const onWatchlist = computed(() => route.query.source === 'watchlist')
const input = computed({
	get: () => onWatchlist.value ? filter.value : query.value,
	set: value => { (onWatchlist.value ? filter : query).value = value },
})
const visibleError = computed(() => onWatchlist.value ? watchlistError.value : searchError.value)
const watchlistByTmdb = computed(() => new Map(watchlist.value.filter(movie => movie.tmdb_id != null).map(movie => [movie.tmdb_id, movie])))

const results = computed<Result[]>(() => {
	const makeResult = (film: FilmVM, tmdbId: number | null, movie?: MovieRow): Result => ({
		film, movie, tmdbId, onWatchlist: !!movie,
		picked: picks.value.some(pick => (movie != null && pick.id === movie.id) || (tmdbId != null && pick.tmdb_id === tmdbId)),
		meta: [film.year, runtimeLabel(film.runtimeMinutes)].filter(Boolean).join(', '),
	})
	if (onWatchlist.value) {
		const term = filter.value.trim().toLocaleLowerCase()
		return watchlist.value.filter(movie => !term || movie.title.toLocaleLowerCase().includes(term))
			.map(movie => makeResult(draftFilm(movie), movie.tmdb_id, movie))
	}
	return hits.value.map(hit => {
		const movie = watchlistByTmdb.value.get(hit.tmdbId)
		const film = movie ? draftFilm(movie) : searchFilm(hit)
		film.runtimeMinutes ??= hit.runtimeMinutes
		return makeResult(film, hit.tmdbId, movie)
	})
})

watch(searchInput, input => {
	if (!onWatchlist.value) input?.focus({ preventScroll: true })
}, { flush: 'post' })

watch(() => user.user?.id, async (userId, _, onCleanup) => {
	let current = true
	onCleanup(() => { current = false })
	watchlist.value = []
	watchlistError.value = ''
	if (!userId) return
	watchlistLoading.value = true
	const pageSize = 200
	const items: MovieRow[] = []
	for (let from = 0; ; from += pageSize) {
		const { data, error } = await supabase.from('watchlist_items').select('movie:movies!watchlist_items_movie_id_fkey!inner(*)')
			.eq('user_id', userId).order('added_on', { ascending: false, nullsFirst: false }).order('movie_id').range(from, from + pageSize - 1)
		if (!current) return
		if (error) {
			watchlistError.value = error.message
			break
		}
		for (const { movie } of data) items.push(movie)
		if (data.length < pageSize) break
	}
	watchlist.value = items
	watchlistLoading.value = false
}, { immediate: true })

watch([() => query.value.trim(), onWatchlist], ([term, watchlistMode], _, onCleanup) => {
	let current = true
	searchError.value = ''
	hits.value = []
	searchLoading.value = !watchlistMode && !!term
	if (!searchLoading.value) return
	const timer = window.setTimeout(async () => {
		try {
			const data = await searchFilms(term)
			if (current) hits.value = data
		} catch (error) {
			if (current) searchError.value = error instanceof Error ? error.message : 'Could not look up films.'
		} finally {
			if (current) searchLoading.value = false
		}
	}, 300)
	onCleanup(() => { current = false; window.clearTimeout(timer) })
})

async function showSource(watchlistMode: boolean) {
	if (onWatchlist.value !== watchlistMode) {
		await router.replace({ path: route.path, query: watchlistMode ? { source: 'watchlist' } : {} })
	}
	if (!watchlistMode) {
		await nextTick()
		searchInput.value?.focus({ preventScroll: true })
	}
}

function clearInput() {
	input.value = ''
	searchInput.value?.focus({ preventScroll: true })
}

async function add(result: Result) {
	const key = nominate.draftKey
	if (!key || pendingId.value !== null) return
	if (result.movie) {
		nominate.add(result.movie)
		return
	}
	if (result.tmdbId === null) return
	pendingId.value = result.tmdbId
	try {
		const movie = await ensureMovie(result.tmdbId)
		if (nominate.draftKey === key) nominate.add(movie)
	} catch (error) {
		toast.show(error instanceof Error ? error.message : 'Could not add that film.', { tone: 'danger' })
	} finally {
		pendingId.value = null
	}
}
</script>
