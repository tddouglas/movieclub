<template>
	<div
		v-if="film.backdropPath && !imgError"
		class="mc-grain relative w-full aspect-video overflow-hidden rounded-frame bg-mc-letterbox">
		<img
			:src="src"
			:alt="film.title"
			class="block w-full h-full object-cover"
			:class="grayscale && 'grayscale'"
			loading="lazy"
			@error="imgError = true"/>
		<span
			v-if="credit"
			class="absolute right-2 bottom-1.5 z-[4] text-[11px] italic text-mc-text/80 pointer-events-none"
			style="text-shadow: var(--mc-subtitle-shadow)">
			{{ film.title }}<template v-if="film.year"> ({{ film.year }})</template>
		</span>
	</div>
	<TypeCard v-else :film="film" :class="grayscale && 'grayscale'"/>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import TypeCard from './TypeCard.vue'
import type { FilmVM } from '@/types/film'

const props = withDefaults(defineProps<{
	film: FilmVM
	size?: 'w300' | 'w780' | 'w1280'
	credit?: boolean
	grayscale?: boolean
}>(), {
	size: 'w780',
	credit: false,
	grayscale: false,
})

const imgError = ref(false)
watch(() => props.film.backdropPath, () => {
	imgError.value = false
})

const src = computed(() => `https://image.tmdb.org/t/p/${props.size}${props.film.backdropPath}`)
</script>
