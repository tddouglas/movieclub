<template>
	<section aria-labelledby="profile-sync" class="border-t border-mc-border pt-7">
		<h2 id="profile-sync" class="font-display text-[26px] font-semibold leading-tight">Letterboxd reviews</h2>
		<p class="mt-2 text-body-s text-mc-muted">
			Your written reviews come in from your public feed, and the latest one shows on your stats page. Reviews flagged as spoilers stay on Letterboxd.
		</p>
		<div class="mt-4 flex flex-wrap items-center gap-x-4 gap-y-2">
			<button type="button" class="mc-btn mc-btn--secondary" :disabled="!!blocked || syncing" @click="sync">
				{{ syncing ? 'Syncing…' : blocked || 'Sync reviews now' }}
			</button>
			<p class="text-body-s text-mc-muted" role="status">{{ status }}</p>
		</div>
		<p v-if="error" class="mc-error mt-3" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
	</section>
</template>

<script setup lang="ts">
import {computed, onMounted, ref} from 'vue'
import {FunctionsHttpError} from '@supabase/supabase-js'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import {useToast} from '@/composables/useToast'
import {supabase} from '@/database/supabaseClient'
import {useUserStore} from '@/stores/user'

interface SyncResult {
	imported: number
	unchanged: number
	skipped: number
}

const props = defineProps<{
	/** The username saved on the profile; the sync reads it from the database. */
	username: string | null
	/** The form holds changes that aren't saved yet. */
	dirty: boolean
}>()

const user = useUserStore()
const toast = useToast()
const syncing = ref(false)
const error = ref('')
const reviews = ref<{count: number, latest: string | null} | null>(null)

const blocked = computed(() => {
	if (props.dirty) return 'Save your changes first'
	return props.username ? '' : 'Add your Letterboxd username first'
})
const status = computed(() => {
	if (!reviews.value) return ''
	const {count, latest} = reviews.value
	if (!count || !latest) return 'No reviews synced yet.'
	const date = new Date(latest)
	const sameYear = date.getFullYear() === new Date().getFullYear()
	const arrived = new Intl.DateTimeFormat('en-US', {month: 'short', day: 'numeric', year: sameYear ? undefined : 'numeric'}).format(date)
	return `${count} ${count === 1 ? 'review' : 'reviews'} synced. The newest arrived ${arrived}.`
})

async function loadReviews() {
	const id = user.user?.id
	if (!id) return
	const {data, count, error: queryError} = await supabase.from('reviews').select('created_at', {count: 'exact'})
		.eq('user_id', id).eq('source', 'letterboxd').order('created_at', {ascending: false}).limit(1)
	if (!queryError) reviews.value = {count: count ?? 0, latest: data[0]?.created_at ?? null}
}

function summary({imported, unchanged, skipped}: SyncResult): string {
	const skippedNote = skipped ? ` Skipped ${skipped}.` : ''
	if (imported) return `Imported ${imported} ${imported === 1 ? 'review' : 'reviews'}.${skippedNote}`
	if (unchanged) return `Up to date. No new reviews.${skippedNote}`
	return skipped ? `Nothing imported.${skippedNote}` : 'No written reviews on your feed yet.'
}

async function sync() {
	if (syncing.value || blocked.value) return
	syncing.value = true
	error.value = ''
	try {
		const {data, error: invokeError} = await supabase.functions.invoke<SyncResult>('letterboxd-sync')
		if (invokeError instanceof FunctionsHttpError) {
			const detail = await invokeError.context.json().catch(() => null) as {error?: string} | null
			throw new Error(detail?.error ?? invokeError.message)
		}
		if (invokeError) throw invokeError
		toast.show(summary(data as SyncResult))
		await loadReviews()
	} catch (caught) {
		error.value = caught instanceof Error ? caught.message : 'Couldn’t sync your reviews.'
	} finally {
		syncing.value = false
	}
}

onMounted(loadReviews)
</script>
