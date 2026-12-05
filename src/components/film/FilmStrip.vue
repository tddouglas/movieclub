<template>
	<div class="overflow-x-auto">
		<div
			role="img"
			:aria-label="ariaLabel || defaultAriaLabel"
			class="mc-grain flex flex-col gap-[5px] py-[6px] bg-mc-letterbox w-max min-w-full">
			<div class="mc-sprockets" aria-hidden="true"/>
			<div class="flex" :class="large ? 'gap-2 px-2' : 'gap-1.5 px-1.5'">
				<template v-for="(frame, idx) in frames" :key="idx">
					<span
						v-if="frame.missed || !frame.film"
						class="flex-none rounded-[1px] bg-mc-surface flex items-center justify-center px-1 text-center font-text text-[10px] leading-[1.15] italic text-mc-disabled"
						:class="frameSize">
						{{ frame.label || 'missed' }}
					</span>
					<img
						v-else-if="frame.film.backdropPath && !errored[frame.film.backdropPath]"
						:src="`https://image.tmdb.org/t/p/w300${frame.film.backdropPath}`"
						:alt="frame.film.title"
						class="block object-cover flex-none rounded-[1px]"
						:class="frameSize"
						loading="lazy"
						@error="errored[frame.film.backdropPath] = true"/>
					<div
						v-else
						class="flex-none overflow-hidden rounded-[1px]"
						:class="[frameSize, !large && '[&>div]:p-[3px_4px] [&>div>span]:text-[9px]']">
						<TypeCard :film="frame.film" compact class="!h-full !aspect-auto"/>
					</div>
				</template>
			</div>
			<div class="mc-sprockets" aria-hidden="true"/>
		</div>
	</div>
</template>

<script setup lang="ts">
import { computed, reactive } from 'vue'
import TypeCard from './TypeCard.vue'
import type { FilmStripFrame } from '@/types/film'

const props = withDefaults(defineProps<{
	frames: FilmStripFrame[]
	ariaLabel?: string
	/** `md`: 58×36 frames, 6 px apart, as on the member stats screen. `lg`: 96×60 frames, 8 px apart. */
	size?: 'md' | 'lg'
}>(), {
	size: 'md',
})

const errored = reactive<Record<string, boolean>>({})

const large = computed(() => props.size === 'lg')
const frameSize = computed(() => large.value ? 'w-[96px] h-[60px]' : 'w-[58px] h-[36px]')

const defaultAriaLabel = computed(() => {
	const total = props.frames.length
	const attended = props.frames.filter(f => !f.missed && f.film).length
	return `Attended ${attended} of the last ${total} nights`
})
</script>
