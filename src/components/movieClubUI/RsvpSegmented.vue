<template>
	<div
		ref="groupRef"
		class="mc-seg mc-seg--rsvp"
		role="radiogroup"
		:aria-label="label">
		<button
			v-for="(opt, idx) in options"
			:key="opt.value"
			type="button"
			role="radio"
			:aria-checked="modelValue === opt.value"
			:tabindex="isTabbable(opt.value, idx) ? 0 : -1"
			class="mc-seg__item"
			:class="opt.value === 'going' && 'mc-seg__item--going'"
			@click="emit('update:modelValue', opt.value)"
			@keydown="onKeydown($event, idx)">
			{{ opt.label }}
		</button>
	</div>
</template>

<script setup lang="ts">
import { ref } from 'vue'
import type { RsvpStatus } from '@/types/film'

const props = withDefaults(defineProps<{
	modelValue: RsvpStatus | null
	label?: string
}>(), {
	label: 'RSVP',
})

const emit = defineEmits<{
	'update:modelValue': [value: RsvpStatus]
}>()

const options: Array<{ value: RsvpStatus, label: string }> = [
	{ value: 'going', label: "I'm in" },
	{ value: 'maybe', label: 'Maybe' },
	{ value: 'cant', label: "Can't" },
]

const groupRef = ref<HTMLElement | null>(null)

function isTabbable(val: RsvpStatus, idx: number) {
	if (props.modelValue === null) return idx === 0
	return props.modelValue === val
}

function onKeydown(e: KeyboardEvent, idx: number) {
	let nextIdx = -1
	if (e.key === 'ArrowRight' || e.key === 'ArrowDown') {
		nextIdx = (idx + 1) % options.length
	} else if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') {
		nextIdx = (idx - 1 + options.length) % options.length
	}
	if (nextIdx === -1) return
	e.preventDefault()
	emit('update:modelValue', options[nextIdx].value)
	const buttons = groupRef.value?.querySelectorAll<HTMLButtonElement>('[role="radio"]')
	buttons?.[nextIdx]?.focus()
}
</script>
