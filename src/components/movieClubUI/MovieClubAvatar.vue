<template>
	<span
		class="mc-avatar"
		:class="ring === 'nominator' && 'mc-avatar--nominator'"
		:style="{ width: size + 'px', height: size + 'px', fontSize: fontSize + 'px' }"
		:title="member.name"
		:aria-label="member.name"
		role="img">
		<img
			v-if="member.headshotUrl && !imgError"
			:src="member.headshotUrl"
			:alt="member.name"
			class="w-full h-full object-cover"
			@error="imgError = true"/>
		<span v-else aria-hidden="true">{{ initials }}</span>
	</span>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import type { MemberVM } from '@/types/film'

const props = withDefaults(defineProps<{
	member: MemberVM
	size?: number
	ring?: 'nominator' | null
}>(), {
	size: 36,
	ring: null,
})

const imgError = ref(false)
watch(() => props.member.headshotUrl, () => {
	imgError.value = false
})

const fontSize = computed(() => Math.max(11, Math.round(props.size * 0.39)))

const initials = computed(() => {
	const parts = props.member.name.trim().split(/\s+/).filter(Boolean)
	if (parts.length === 0) return '?'
	if (parts.length === 1) return parts[0][0].toUpperCase()
	return (parts[0][0] + parts[parts.length - 1][0]).toUpperCase()
})
</script>
