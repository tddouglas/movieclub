<template>
	<div class="flex flex-col gap-3">
		<p class="m-0 text-[16px] text-mc-text tabular-nums">
			{{ sentence }}
		</p>
		<div v-if="stackMembers.length > 0" class="flex items-center">
			<span
				v-for="(m, idx) in stackMembers"
				:key="m.id"
				class="flex rounded-full mc-avatar--stack"
				:class="idx > 0 && '-ml-2'">
				<MovieClubAvatar :member="m" :size="32"/>
			</span>
		</div>
	</div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import type { MemberVM } from '@/types/film'

const props = defineProps<{
	voted: MemberVM[]
	waiting: MemberVM[]
}>()

function formatNames(members: MemberVM[]): string {
	const names = members.map(m => m.name)
	if (names.length === 0) return ''
	if (names.length === 1) return names[0]
	if (names.length === 2) return `${names[0]} and ${names[1]}`
	return `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`
}

const sentence = computed(() => {
	const total = props.voted.length + props.waiting.length
	if (props.waiting.length === 0) {
		return "Everyone’s voted."
	}
	return `${props.voted.length} of ${total} voted. Waiting on ${formatNames(props.waiting)}.`
})

const stackMembers = computed(() => {
	const list = props.waiting.length > 0 ? props.waiting : props.voted
	return list.slice(0, 6)
})
</script>
