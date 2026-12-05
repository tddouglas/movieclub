<template>
	<div class="mc-title-card mc-grain relative w-full min-h-[380px] sm:min-h-[436px] box-border p-6 sm:p-8 flex flex-col justify-between overflow-hidden rounded-frame">
		<div v-if="$slots.header" class="relative z-[4]">
			<slot name="header"/>
		</div>
		<div class="mt-auto relative z-[4] flex flex-col">
			<span class="font-display italic font-medium text-[22px] text-mc-spotlight-soft mb-2.5">
				{{ kicker }}
			</span>
			<h1 class="mc-title-card__heading m-0 font-display font-semibold flex flex-col">
				<span
					v-if="split.lead"
					class="text-[clamp(24px,10cqi,40px)] leading-none break-words">
					{{ split.lead }}
				</span>
				<span
					class="leading-[0.78] tracking-[-0.035em] -ml-1 break-words [overflow-wrap:anywhere]"
					:style="{ fontSize: heroFontSize }">
					{{ split.hero }}
				</span>
				<span
					v-if="split.tailLeadItalic || split.tailRest"
					class="text-[clamp(28px,14cqi,60px)] leading-[0.95] break-words">
					<i v-if="split.tailLeadItalic" class="font-medium">{{ split.tailLeadItalic }}</i>
					<template v-if="split.tailLeadItalic && split.tailRest">&nbsp;</template>{{ split.tailRest }}
				</span>
			</h1>
			<span v-if="metaLine" class="font-text text-[14px] text-mc-text mt-3 tabular-nums">
				{{ metaLine }}
			</span>
		</div>
	</div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import type { FilmVM } from '@/types/film'

const props = defineProps<{
	film: FilmVM
	kicker: string
}>()

const split = computed(() => {
	const words = props.film.title.trim().split(/\s+/).filter(Boolean)
	if (words.length === 0) {
		return { lead: '', hero: '', tailLeadItalic: '', tailRest: '' }
	}
	if (words.length === 1) {
		return { lead: '', hero: words[0], tailLeadItalic: '', tailRest: '' }
	}
	let pivotIdx = 0
	for (let i = 1; i < words.length; i++) {
		if (words[i].length > words[pivotIdx].length) {
			pivotIdx = i
		}
	}
	const lead = words.slice(0, pivotIdx).join(' ')
	const hero = words[pivotIdx]
	const tailWords = words.slice(pivotIdx + 1)
	let tailLeadItalic = ''
	let tailRest = ''
	if (tailWords.length >= 2 && tailWords[0].length <= 4) {
		tailLeadItalic = tailWords[0]
		tailRest = tailWords.slice(1).join(' ')
	} else {
		tailRest = tailWords.join(' ')
	}
	return { lead, hero, tailLeadItalic, tailRest }
})

const heroFontSize = computed(() => {
	const len = Math.max(split.value.hero.length, 3)
	return `clamp(20px, calc(86cqi / (${len} * 0.56)), 150px)`
})

function formatRuntime(minutes?: number | null): string {
	if (!minutes || minutes <= 0) return ''
	const h = Math.floor(minutes / 60)
	const m = minutes % 60
	if (h === 0) return `${m}m`
	return m > 0 ? `${h}h ${m}m` : `${h}h`
}

const metaLine = computed(() => {
	const left = [props.film.director, props.film.year].filter(Boolean).join(', ')
	const rt = formatRuntime(props.film.runtimeMinutes)
	if (left && rt) return `${left}. ${rt}.`
	if (left) return `${left}.`
	return rt ? `${rt}.` : ''
})
</script>
