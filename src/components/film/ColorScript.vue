<template>
	<div
		role="img"
		:aria-label="ariaLabel"
		class="flex h-[30px] rounded-frame overflow-hidden bg-mc-surface">
		<span
			v-for="(film, idx) in films"
			:key="film.id || idx"
			class="flex-1 min-w-[2px]"
			:class="!film.dominantColor && 'bg-mc-raised'"
			:style="film.dominantColor ? { backgroundColor: film.dominantColor } : undefined"
			:title="film.title"/>
	</div>
</template>

<script setup lang="ts">
import type { FilmVM } from '@/types/film'

withDefaults(defineProps<{
	films: Array<FilmVM & { dominantColor?: string | null }>
	ariaLabel?: string
}>(), {
	ariaLabel: 'Color script, one stripe per film',
})
</script>
