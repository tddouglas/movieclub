<template>
	<MovieClubSheet :open="open" title="Use my Letterboxd photo" @close="emit('close')">
		<p class="text-body-s text-mc-muted">
			On your Letterboxd profile, right-click your photo and copy the image address, then paste it here.
			On a phone, press and hold your photo instead.
		</p>
		<form class="mt-5 space-y-4" novalidate @submit.prevent="submit">
			<div>
				<label for="letterboxd-photo-address" class="mc-field-label">Image address</label>
				<input id="letterboxd-photo-address" v-model="address" class="mc-input" inputmode="url" autocapitalize="none" autocomplete="off" spellcheck="false"
					placeholder="https://a.ltrbxd.com/resized/avatar/…" :aria-invalid="!!error"
					:aria-describedby="error ? 'letterboxd-photo-error' : undefined">
			</div>
			<p v-if="error" id="letterboxd-photo-error" class="mc-error" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
			<button type="submit" class="mc-btn mc-btn--primary w-full" :disabled="busy || !address.trim()">
				{{ busy ? 'Saving…' : 'Use this photo' }}
			</button>
		</form>
	</MovieClubSheet>
</template>

<script setup lang="ts">
import {ref, watch} from 'vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import MovieClubSheet from '@/components/movieClubUI/MovieClubSheet.vue'

const props = defineProps<{
	open: boolean
	/** The photo is being fetched and saved. */
	busy: boolean
	/** Why the last try failed, in plain words. */
	error: string
}>()
const emit = defineEmits<{close: [], submit: [address: string]}>()
const address = ref('')

// Each opening starts with an empty field. A failed try keeps what was pasted so it can be fixed.
watch(() => props.open, (open) => {
	if (open) address.value = ''
})

function submit() {
	const text = address.value.trim()
	if (text && !props.busy) emit('submit', text)
}
</script>
