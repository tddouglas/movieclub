<template>
	<section aria-labelledby="profile-watchlist" class="border-t border-mc-border pt-7">
		<h2 id="profile-watchlist" class="font-display text-[26px] font-semibold leading-tight">Watchlist</h2>
		<p class="mt-2 text-body-s text-mc-muted">
			Upload watchlist.csv from your Letterboxd data export (Settings, then Import &amp; Export). Its films turn up when it’s your turn to pick.
		</p>
		<div class="mt-4 flex flex-wrap items-center gap-x-4 gap-y-2">
			<input ref="fileInput" type="file" accept=".csv,text/csv" class="hidden" data-testid="watchlist-file" @change="choose">
			<button type="button" class="mc-btn mc-btn--secondary" :disabled="running" @click="fileInput?.click()">
				<MovieClubIcon name="plus" :size="18"/>{{ running ? 'Matching films…' : 'Choose watchlist.csv' }}
			</button>
			<p class="text-body-s text-mc-muted" role="status">{{ countText }}</p>
		</div>
		<p v-if="running" class="mt-3 text-body-s" role="status">
			Matching films, {{ progress.done }} of {{ progress.total }}. Stay on this page until it’s done.
		</p>
		<p v-if="error" class="mc-error mt-3" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
		<p v-if="summaryText" class="mt-3 text-body-s" role="status">{{ summaryText }}</p>
	</section>
</template>

<script setup lang="ts">
import {computed, onMounted, ref} from 'vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import {useWatchlistImport} from '@/composables/useWatchlistImport'

const {count, running, progress, summary, error, loadCount, importFile} = useWatchlistImport()
const fileInput = ref<HTMLInputElement>()
const listed = 5

const countText = computed(() => {
	if (count.value === null) return ''
	if (!count.value) return 'Nothing on your watchlist yet.'
	return `${count.value} ${count.value === 1 ? 'film' : 'films'} on your watchlist.`
})

const summaryText = computed(() => {
	const result = summary.value
	if (!result) return ''
	const sentences = [result.added
		? `Added ${result.added} ${result.added === 1 ? 'film' : 'films'}.`
		: result.alreadyListed ? 'Nothing new to add.' : 'No films added.']
	if (result.alreadyListed) sentences.push(`${result.alreadyListed} already on your list.`)
	if (result.unmatched.length) {
		const more = result.unmatched.length - listed
		sentences.push(`Couldn’t match ${result.unmatched.length}: ${result.unmatched.slice(0, listed).join(', ')}${more > 0 ? ` and ${more} more` : ''}.`)
	}
	if (result.remaining) sentences.push(`That’s the most one upload takes. Upload the file again to do the other ${result.remaining}.`)
	return sentences.join(' ')
})

async function choose(event: Event) {
	const input = event.target as HTMLInputElement
	const file = input.files?.[0]
	// Clearing the field lets the same file be chosen again.
	input.value = ''
	if (file) await importFile(file)
}

onMounted(loadCount)
</script>
