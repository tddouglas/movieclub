<template>
	<Teleport to="body">
		<Transition name="mc-sheet">
			<div
				v-if="open"
				class="fixed inset-0 z-[60] flex items-end sm:items-center justify-center p-4 bg-mc-letterbox/60"
				@mousedown.self="emit('close')">
				<div
					ref="panelRef"
					role="dialog"
					aria-modal="true"
					:aria-labelledby="title ? titleId : undefined"
					tabindex="-1"
					class="relative w-full max-w-md bg-mc-surface rounded-sheet shadow-overlay p-6 text-mc-text outline-none">
					<button
						type="button"
						class="mc-icon-btn absolute top-3 right-3"
						aria-label="Close"
						@click="emit('close')">
						<MovieClubIcon name="close" :size="20"/>
					</button>
					<h2
						v-if="title"
						:id="titleId"
						class="font-display text-[28px] font-semibold leading-tight text-mc-text pr-10 mb-4">
						{{ title }}
					</h2>
					<slot/>
				</div>
			</div>
		</Transition>
	</Teleport>
</template>

<script setup lang="ts">
import { nextTick, onBeforeUnmount, ref, watch } from 'vue'
import MovieClubIcon from './MovieClubIcon.vue'

const props = defineProps<{
	open: boolean
	title?: string
}>()

const emit = defineEmits<{
	close: []
}>()

const titleId = `mc-sheet-${Math.random().toString(36).slice(2, 8)}`
const panelRef = ref<HTMLElement | null>(null)
let previousFocus: HTMLElement | null = null

const FOCUSABLE = 'a[href], button:not([disabled]), textarea:not([disabled]), input:not([disabled]):not([type="hidden"]), select:not([disabled]), [tabindex]:not([tabindex="-1"])'

function handleKeydown(e: KeyboardEvent) {
	if (!props.open) return
	if (e.key === 'Escape') {
		e.preventDefault()
		emit('close')
		return
	}
	if (e.key === 'Tab' && panelRef.value) {
		const focusables = Array.from(panelRef.value.querySelectorAll<HTMLElement>(FOCUSABLE)).filter(element => element.getClientRects().length > 0)
		if (focusables.length === 0) {
			e.preventDefault()
			panelRef.value.focus()
			return
		}
		const first = focusables[0]
		const last = focusables[focusables.length - 1]
		if (!panelRef.value.contains(document.activeElement)) {
			e.preventDefault()
			;(e.shiftKey ? last : first).focus()
		} else if (e.shiftKey && (document.activeElement === first || document.activeElement === panelRef.value)) {
			e.preventDefault()
			last.focus()
		} else if (!e.shiftKey && document.activeElement === last) {
			e.preventDefault()
			first.focus()
		}
	}
}

watch(() => props.open, async (isOpen) => {
	if (isOpen) {
		previousFocus = document.activeElement instanceof HTMLElement ? document.activeElement : null
		window.addEventListener('keydown', handleKeydown)
		await nextTick()
		if (!props.open) return
		const firstFocusable = Array.from(panelRef.value?.querySelectorAll<HTMLElement>(FOCUSABLE) ?? [])
			.find(element => element.getClientRects().length > 0)
		;(firstFocusable ?? panelRef.value)?.focus()
	} else {
		window.removeEventListener('keydown', handleKeydown)
		previousFocus?.focus()
		previousFocus = null
	}
}, { immediate: true })

onBeforeUnmount(() => {
	window.removeEventListener('keydown', handleKeydown)
	previousFocus?.focus()
})
</script>
