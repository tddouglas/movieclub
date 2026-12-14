<template>
	<header class="-mx-2 grid h-14 items-center gap-1 [grid-template-columns:64px_1fr_64px]">
		<RouterLink :to="back" class="mc-icon-btn" :aria-label="backLabel">
			<MovieClubIcon name="arrow-left" :size="22"/>
		</RouterLink>
		<h1 class="text-center text-heading font-semibold">{{ title }}</h1>
		<span class="text-center text-meta tabular-nums" aria-live="polite">{{ count }} of 4</span>
	</header>
</template>

<script setup lang="ts">
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'

defineProps<{ back: string; backLabel: string; title: string; count: number }>()
</script>
