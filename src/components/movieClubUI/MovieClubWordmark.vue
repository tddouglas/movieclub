<template>
	<span
		role="img"
		aria-label="Movieclub"
		class="inline-flex items-start leading-none"
		:style="{ fontFamily: 'var(--mc-font-display)', fontSize: size + 'px', fontWeight: 700, letterSpacing: '-0.01em', color: 'var(--mc-text)' }">Movie<i style="font-weight:600">club</i><span
			aria-hidden="true"
			:style="{ display: 'inline-block', width: d.dot + 'px', height: d.dot + 'px', borderRadius: '50%', background: 'var(--mc-action)', boxShadow: `0 0 ${d.glow}px var(--mc-action)`, marginLeft: d.ml + 'px', marginTop: d.mt + 'px' }"></span></span>
</template>

<script setup lang="ts">
import { computed } from 'vue'

type WordmarkSize = 24 | 26 | 32

const props = withDefaults(defineProps<{ size?: WordmarkSize }>(), { size: 32 })

const dims: Record<WordmarkSize, { dot: number, glow: number, ml: number, mt: number }> = {
	24: { dot: 4, glow: 6, ml: 2, mt: 2 },
	26: { dot: 5, glow: 7, ml: 2, mt: 3 },
	32: { dot: 6, glow: 8, ml: 3, mt: 3 },
}

const d = computed(() => dims[props.size])
</script>
