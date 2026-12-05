<template>
	<div class="flex flex-col gap-2.5" :class="large && 'sm:gap-3.5'">
		<div class="relative">
			<FilmStill :film="film" size="w780" class="!aspect-[2.4/1]"/>
			<span
				class="mc-subtitle absolute inset-x-4 bottom-3.5 z-[5] pointer-events-none text-[16px]"
				:class="large && 'sm:inset-x-6 sm:bottom-5 sm:text-[20px]'">
				{{ body }}
			</span>
		</div>
		<div class="flex flex-col gap-1" :class="large && 'sm:gap-1.5'">
			<div class="flex items-center justify-between gap-3" :class="large && 'sm:flex-wrap sm:justify-start'">
				<span class="min-w-0 font-display font-semibold text-film-title leading-tight text-mc-text" :class="large && 'sm:text-[26px]'">
					{{ film.title }}
				</span>
				<span
					v-if="rating !== undefined && rating !== null"
					role="img"
					:aria-label="`${rating} out of 5 stars`"
					class="inline-flex shrink-0 gap-px items-center text-mc-spotlight">
					<svg
						v-for="n in fullStars"
						:key="'full-' + n"
						aria-hidden="true"
						width="14"
						height="14"
						viewBox="0 0 24 24"
						fill="currentColor"
						class="block size-3.5"
						:class="large && 'sm:size-[18px]'">
						<path d="M12 3.5l2.6 5.3 5.9.9-4.25 4.1 1 5.8L12 16.9l-5.25 2.7 1-5.8L3.5 9.7l5.9-.9z"/>
					</svg>
					<svg
						v-if="hasHalfStar"
						aria-hidden="true"
						width="14"
						height="14"
						viewBox="0 0 24 24"
						fill="currentColor"
						class="block size-3.5"
						:class="large && 'sm:size-[18px]'">
						<path d="M12 3.5 9.4 8.8l-5.9.9 4.25 4.1-1 5.8L12 16.9z"/>
					</svg>
				</span>
			</div>
			<span v-if="sourceLabel" class="text-[13px] text-mc-muted" :class="large && 'sm:text-[14px]'">
				{{ sourceLabel }}
			</span>
		</div>
	</div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import FilmStill from './FilmStill.vue'
import type { FilmVM } from '@/types/film'

const props = withDefaults(defineProps<{
	film: FilmVM
	body: string
	rating?: number | null
	sourceLabel?: string
	/**
	 * `md` is the member stats screen at every width: the still cropped to 2.4:1, a 16 px
	 * subtitle, the stars at the right edge. `lg` keeps that below the sm breakpoint and, from
	 * there up, sets the subtitle at 20 px and puts the stars beside the title.
	 */
	size?: 'md' | 'lg'
}>(), {
	size: 'md',
})

const large = computed(() => props.size === 'lg')

const clamped = computed(() => {
	if (props.rating === undefined || props.rating === null) return 0
	return Math.max(0, Math.min(5, Math.round(props.rating * 2) / 2))
})

const fullStars = computed(() => Math.floor(clamped.value))
const hasHalfStar = computed(() => clamped.value - fullStars.value >= 0.5)
</script>
