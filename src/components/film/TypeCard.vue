<template>
	<div
		class="mc-grain mc-typecard w-full aspect-video flex-none box-border rounded-frame flex items-end overflow-hidden text-mc-text"
		:class="compact ? 'p-[6px_8px]' : 'p-[15px_20px]'"
		:style="{ background: typeCardColor(film) }">
		<span
			class="font-display font-semibold italic leading-[0.95] line-clamp-3"
			:class="compact ? 'text-[12px]' : 'text-[clamp(18px,14cqi,32px)]'">
			{{ film.title }}
		</span>
	</div>
</template>

<script setup lang="ts">
import { typeCardColor } from './tone'
import type { FilmVM } from '@/types/film'

withDefaults(defineProps<{
	film: FilmVM
	compact?: boolean
}>(), {
	compact: false,
})
</script>
