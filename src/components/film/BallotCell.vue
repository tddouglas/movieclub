<template>
	<label
		v-if="isInteractive"
		class="flex flex-col gap-2 min-w-0"
		:class="disabled ? 'cursor-not-allowed opacity-70' : 'cursor-pointer'">
		<span
			class="mc-ballot-frame relative block rounded-frame"
			:class="isSelected && 'shadow-vote-ring'">
			<span v-if="isSelected" class="mc-ballot-pill mc-ballot-pill--vote">Your vote</span>
			<FilmStill :film="film" aria-hidden="true"/>
			<input
				type="radio"
				class="sr-only"
				:name="name"
				:value="value"
				:checked="isSelected"
				:disabled="disabled"
				@change="emit('update:modelValue', value)"/>
		</span>
		<span class="font-display font-semibold text-[21px] sm:text-[22px] leading-[1.02] text-mc-text">
			{{ film.title }}
		</span>
		<span v-if="metaLine" class="font-text text-[13px] leading-[1.3] text-mc-muted tabular-nums">
			{{ metaLine }}
		</span>
	</label>

	<div
		v-else
		class="flex flex-col gap-2 min-w-0"
		:class="state === 'closed' && 'opacity-[.45]'">
		<span
			class="relative block rounded-frame"
			:class="state === 'feature' && 'shadow-feature-ring'">
			<span v-if="state === 'feature'" class="mc-ballot-pill mc-ballot-pill--feature">Feature</span>
			<FilmStill :film="film" :grayscale="state === 'closed'"/>
		</span>
		<span class="font-display font-semibold text-[21px] sm:text-[22px] leading-[1.02] text-mc-text">
			{{ film.title }}
		</span>
		<span class="font-text text-[13px] leading-[1.3] text-mc-muted tabular-nums">
			<template v-if="count !== undefined">
				{{ count }} {{ count === 1 ? 'vote' : 'votes' }}
			</template>
			<template v-else>{{ metaLine }}</template>
		</span>
	</div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import FilmStill from './FilmStill.vue'
import type { BallotCellState, FilmVM } from '@/types/film'

const props = withDefaults(defineProps<{
	film: FilmVM
	state?: BallotCellState
	count?: number
	name: string
	value: string
	modelValue?: string
	disabled?: boolean
}>(), {
	state: 'default',
	disabled: false,
})

const emit = defineEmits<{
	'update:modelValue': [value: string]
}>()

const isInteractive = computed(() => props.state === 'default' || props.state === 'selected')
const isSelected = computed(() => props.state === 'selected' || (props.state === 'default' && props.modelValue === props.value))

function formatRuntime(minutes?: number | null): string {
	if (!minutes || minutes <= 0) return ''
	const h = Math.floor(minutes / 60)
	const m = minutes % 60
	if (h === 0) return `${m}m`
	return m > 0 ? `${h}h ${m}m` : `${h}h`
}

const metaLine = computed(() => {
	const parts = [props.film.director, formatRuntime(props.film.runtimeMinutes)].filter(Boolean)
	return parts.join(', ')
})
</script>
