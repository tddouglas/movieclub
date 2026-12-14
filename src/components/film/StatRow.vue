<template>
	<div class="flex flex-col gap-[26px]" :class="large && 'sm:gap-6'">
		<div class="flex items-end gap-3.5" :class="large && 'sm:gap-4'">
			<span
				class="-ml-1 font-display font-semibold text-[132px] leading-[0.74] tracking-[-0.04em] text-mc-spotlight [text-shadow:0_0_30px_color-mix(in_srgb,var(--mc-spotlight)_25%,transparent)]"
				:class="large && 'sm:ml-0 sm:text-[160px] sm:[text-shadow:none]'">
				{{ hero.value }}
			</span>
			<span class="pb-0.5 text-[15px] leading-[1.4] text-mc-text" :class="large && 'sm:text-[16px]'">
				{{ hero.sentence }}
				<template v-if="hero.subsentence">
					<br/>
					<span class="text-mc-muted">{{ hero.subsentence }}</span>
				</template>
			</span>
		</div>
		<div class="flex">
			<div
				v-for="(stat, idx) in stats"
				:key="idx"
				class="flex-1 flex flex-col gap-1 min-w-0"
				:class="idx > 0 && ['pl-4 border-l border-mc-border', large && 'sm:pl-6']">
				<span
					class="font-display font-semibold text-[40px] leading-none text-mc-text lining-nums"
					:class="large && 'sm:text-[56px] sm:normal-nums'">
					{{ stat.value }}
				</span>
				<span class="text-[13px] text-mc-muted" :class="large && 'sm:text-[14px]'">
					{{ stat.caption }}
				</span>
			</div>
		</div>
	</div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import type { StatHero, StatItem } from '@/types/film'

const props = withDefaults(defineProps<{
	hero: StatHero
	stats: StatItem[]
	/**
	 * `md` is the member stats screen at every width. `lg` keeps the phone sizes below the
	 * sm breakpoint and grows to the showcase scale (160 px hero, 56 px values) from there up.
	 */
	size?: 'md' | 'lg'
}>(), {
	size: 'md',
})

const large = computed(() => props.size === 'lg')
</script>
