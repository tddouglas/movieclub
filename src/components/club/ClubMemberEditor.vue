<template>
	<details class="group py-1">
		<summary class="flex min-h-14 cursor-pointer list-none items-center gap-3 [&::-webkit-details-marker]:hidden">
			<MovieClubAvatar :member="member"/>
			<span class="min-w-0 flex-1">
				<span class="block break-words text-body-s font-semibold">{{ member.name }}</span>
				<span class="block break-words text-meta text-mc-muted">{{ member.role === 'admin' ? 'Admin' : 'Member' }}<template v-if="member.title">, {{ member.title }}</template></span>
			</span>
			<MovieClubIcon name="chevron-down" :size="18" class="text-mc-muted group-open:rotate-180"/>
		</summary>
		<form class="grid gap-4 pb-4 pt-2" @submit.prevent="emit('save', {id: member.id, role, title})">
			<div class="grid gap-3 sm:grid-cols-[minmax(116px,1fr)_minmax(0,2fr)]">
				<div>
					<label :for="`member-role-${member.id}`" class="mc-field-label">Role</label>
					<select :id="`member-role-${member.id}`" v-model="role" class="mc-input" :disabled="busy">
						<option value="member">Member</option>
						<option value="admin">Admin</option>
					</select>
				</div>
				<div>
					<label :for="`member-title-${member.id}`" class="mc-field-label">Club title</label>
					<input :id="`member-title-${member.id}`" v-model.trim="title" class="mc-input" :disabled="busy">
				</div>
			</div>
			<div class="flex flex-wrap items-center gap-2">
				<button type="submit" class="mc-btn mc-btn--secondary mc-btn--44" :disabled="busy || !dirty">Save member</button>
				<button type="button" class="mc-btn mc-btn--danger mc-btn--44" :disabled="busy" @click="emit('remove', member.id)"><MovieClubIcon name="alert" :size="16"/> Remove</button>
			</div>
		</form>
	</details>
</template>

<script setup lang="ts">
import {computed, ref, watch} from 'vue'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import type {MemberVM} from '@/types/film'

const props = defineProps<{
	member: MemberVM & {role: string; title: string | null}
	busy: boolean
}>()
const emit = defineEmits<{
	save: [form: {id: string; role: string; title: string}]
	remove: [id: string]
}>()

const role = ref(props.member.role)
const title = ref(props.member.title ?? '')
const dirty = computed(() => role.value !== props.member.role || title.value !== (props.member.title ?? ''))
watch([() => props.member.role, () => props.member.title], ([nextRole, nextTitle]) => {
	role.value = nextRole
	title.value = nextTitle ?? ''
})
</script>
