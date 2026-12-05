<template>
	<span
		class="mc-icon"
		aria-hidden="true"
		:style="{ width: size + 'px', height: size + 'px' }"
		v-html="icons[`/src/assets/icons/${name}.svg`]"/>
</template>

<script setup lang="ts">
export type IconName =
	| 'alert' | 'arrow-left' | 'arrow-right' | 'ballot' | 'bell' | 'calendar' | 'chart' | 'check'
	| 'chevron-down' | 'chevron-right' | 'clapper' | 'clock' | 'close' | 'eye-off' | 'grip' | 'home'
	| 'link' | 'pin' | 'plus' | 'search' | 'star' | 'ticket' | 'users'

const icons = import.meta.glob('/src/assets/icons/*.svg', { query: '?raw', import: 'default', eager: true }) as Record<string, string>

withDefaults(defineProps<{ name: IconName, size?: number }>(), { size: 24 })
</script>
