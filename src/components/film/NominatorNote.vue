<template>
	<div class="flex gap-3 items-start">
		<MovieClubAvatar :member="member" :size="36" ring="nominator"/>
		<div class="flex flex-col gap-1">
			<span class="text-[15px] text-mc-text">
				<strong class="font-semibold">{{ member.name }}</strong> picked these
			</span>
			<span class="font-display italic font-medium text-[21px] leading-[1.25] text-mc-text">
				“{{ note }}”
			</span>
		</div>
	</div>
</template>

<script setup lang="ts">
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import type { MemberVM } from '@/types/film'

defineProps<{
	member: MemberVM
	note: string
}>()
</script>
