import { computed, ref, watch } from 'vue'
import { defineStore } from 'pinia'
import type { MovieRow } from '@/composables/useTmdb'
import { useClubStore } from '@/stores/club'
import { useUserStore } from '@/stores/user'

type Draft = {
	picks: MovieRow[]
	note: string
	closesAt: string | null
	screeningAt: string | null
	location: string | null
}

export const useNominateStore = defineStore('nominate', () => {
	const clubs = useClubStore()
	const user = useUserStore()
	const empty: Draft = { picks: [], note: '', closesAt: null, screeningAt: null, location: null }
	const draftKey = computed(() => clubs.currentClubId && user.user?.id
		? `mc.nominate.${user.user.id}.${clubs.currentClubId}` : null)
	const draft = ref<Draft>({ ...empty })

	watch(draftKey, key => {
		let stored: Draft | undefined
		if (key) {
			try {
				const text = sessionStorage.getItem(key)
				if (text) stored = JSON.parse(text)
			} catch {
				// The draft is still usable if storage is unavailable.
			}
		}
		draft.value = stored ?? { ...empty }
	}, { immediate: true, flush: 'sync' })

	watch(draft, value => {
		if (!draftKey.value) return
		try {
			sessionStorage.setItem(draftKey.value, JSON.stringify(value))
		} catch {
			// Keep the in-memory draft when the browser denies storage.
		}
	}, { deep: true, flush: 'sync' })

	function add(movie: MovieRow) {
		const picks = draft.value.picks
		if (picks.length >= 4 || picks.some(pick => pick.id === movie.id || (movie.tmdb_id != null && pick.tmdb_id === movie.tmdb_id))) return
		draft.value.picks = [...picks, movie]
	}

	function remove(id: string) {
		draft.value.picks = draft.value.picks.filter(pick => pick.id !== id)
	}

	function move(id: string, to: number) {
		const from = draft.value.picks.findIndex(pick => pick.id === id)
		if (from === -1 || to < 0 || to >= draft.value.picks.length || to === from) return
		const reordered = [...draft.value.picks]
		const [pick] = reordered.splice(from, 1)
		reordered.splice(to, 0, pick)
		draft.value.picks = reordered
	}

	function clear(key: string) {
		if (key === draftKey.value) draft.value = { ...empty }
		try {
			sessionStorage.removeItem(key)
		} catch {
			// There is no storage to clear.
		}
	}

	return { draft, draftKey, add, remove, move, clear }
})
