<template>
	<span class="mc-chip" :class="outline ? 'mc-chip--outline' : `mc-chip--${tone}`">
		<span v-if="dot" class="mc-chip__dot" aria-hidden="true"/>
		<MovieClubIcon v-else-if="icon" :name="icon" :size="14"/>
		<slot/>
	</span>
</template>

<script setup lang="ts">
import MovieClubIcon, { type IconName } from './MovieClubIcon.vue'
import type { ChipTone } from '@/types/film'

withDefaults(defineProps<{
	tone?: ChipTone
	icon?: IconName
	dot?: boolean
	outline?: boolean
}>(), {
	tone: 'neutral',
	dot: false,
	outline: false,
})
</script>
