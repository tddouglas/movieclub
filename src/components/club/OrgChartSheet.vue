<template>
	<MovieClubSheet :open="open" title="Org chart" @close="emit('close')">
		<p v-if="error" role="alert" class="mc-error"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
		<template v-else-if="url">
			<img :src="url" :alt="`${clubName} org chart`" class="max-h-[60vh] w-full rounded-frame bg-mc-raised object-contain">
			<a :href="url" target="_blank" rel="noopener noreferrer" class="mc-navlink mt-2 underline underline-offset-4">Open full size</a>
		</template>
		<p v-else role="status" class="text-body-s text-mc-muted">Loading the org chart…</p>
	</MovieClubSheet>
</template>

<script setup lang="ts">
import {ref, watch} from 'vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import MovieClubSheet from '@/components/movieClubUI/MovieClubSheet.vue'
import {OFFLINE, isOffline} from '@/composables/plainError'
import {supabase} from '@/database/supabaseClient'

const props = defineProps<{
	open: boolean
	/** clubs.org_chart_path: the chart's path in the private assets bucket. */
	path: string
	clubName: string
}>()
const emit = defineEmits<{close: []}>()
const url = ref('')
const error = ref('')
let request = 0

// Each opening signs a fresh link, good for an hour, so "Open full size" never points at an expired one.
watch(() => props.open && props.path, async (path) => {
	const current = ++request
	url.value = ''
	error.value = ''
	if (!path) return
	const {data, error: failure} = await supabase.storage.from('assets').createSignedUrl(path, 3600)
	if (current !== request) return
	if (failure) error.value = isOffline(failure) ? OFFLINE : 'Couldn’t load the org chart. Try again.'
	else url.value = data.signedUrl
}, {immediate: true})
</script>
