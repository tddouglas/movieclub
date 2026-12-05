<template>
	<div class="mx-auto max-w-[560px] px-5 py-14 md:py-20">
		<router-link v-if="!user.isLoggedIn" to="/" aria-label="Movieclub home" class="mb-10 inline-flex min-h-11 items-center"><MovieClubWordmark :size="32"/></router-link>
		<p class="mc-label mb-3">Club invitation</p>
		<template v-if="!user.isLoggedIn">
			<h1 class="font-display text-title">You’ve been invited to a club on Movieclub.</h1>
			<p class="mt-3 text-mc-muted">Sign up or log in to see which one.</p>
			<div class="mt-7 flex flex-wrap items-center gap-4">
				<router-link :to="{name: 'signup', query: {intent: 'join', code, redirect: route.fullPath}}" class="mc-btn mc-btn--primary">Sign up to join</router-link>
				<router-link :to="{name: 'login', query: {redirect: route.fullPath}}" class="mc-navlink underline underline-offset-4">Log in</router-link>
			</div>
		</template>
		<template v-else-if="preview">
			<h1 class="break-words font-display text-display-m">{{ preview.name }}</h1>
			<p class="mt-3 text-mc-muted">{{ preview.member_count }} {{ preview.member_count === 1 ? 'member' : 'members' }}<template v-if="preview.is_member">. You’re already in.</template></p>
			<button type="button" class="mc-btn mc-btn--primary mt-7" :disabled="joining" @click="join">{{ preview.is_member ? 'Open club' : 'Join club' }}</button>
		</template>
		<template v-else>
			<h1 class="font-display text-display-m">Club invite</h1>
			<p v-if="loading" role="status" class="mt-3 text-mc-muted">Looking up the club…</p>
		</template>
		<p v-if="error" role="alert" class="mc-error mt-4"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
		<router-link v-if="user.isLoggedIn && error && !preview" :to="{name: 'onboarding', query: {intent: 'join'}}" class="mc-navlink mt-3 underline underline-offset-4">Use a different code</router-link>
	</div>
</template>

<script setup lang="ts">
import {computed, ref, watch} from 'vue'
import {useRoute, useRouter} from 'vue-router'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import MovieClubWordmark from '@/components/movieClubUI/MovieClubWordmark.vue'
import {supabase} from '@/database/supabaseClient'
import type {Database, Tables} from '@/database/supabaseTypes'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'

const route = useRoute()
const router = useRouter()
const club = useClubStore()
const user = useUserStore()
const code = computed(() => String(route.params.code))
const preview = ref<Database['public']['Functions']['club_invite_preview']['Returns'][number] | null>(null)
const loading = ref(false)
const joining = ref(false)
const error = ref('')

watch([code, () => user.user?.id], async ([invite, id], _, onCleanup) => {
	preview.value = null
	error.value = ''
	loading.value = !!id
	if (!id) return
	const request = new AbortController()
	onCleanup(() => request.abort())
	const {data, error: failure} = await supabase.rpc('club_invite_preview', {invite_code: invite}).abortSignal(request.signal)
	if (request.signal.aborted) return
	loading.value = false
	if (failure) error.value = failure.message
	else if (data[0]) preview.value = data[0]
	else error.value = 'That invite code didn’t match a club.'
}, {immediate: true})

async function join() {
	const invitation = preview.value
	if (!invitation || joining.value) return
	if (!invitation.is_member && !user.profile?.display_name?.trim()) {
		await router.push({name: 'onboarding', query: {intent: 'join', code: code.value}})
		return
	}
	joining.value = true
	error.value = ''
	try {
		let id = invitation.club_id
		if (!invitation.is_member) {
			const {data, error: failure} = await supabase.rpc('join_club', {invite_code: code.value}).single<Tables<'clubs'>>()
			if (failure) throw new Error(failure.message)
			id = data.id
		}
		await club.refresh(id)
		await router.replace({name: 'club'})
	} catch (err) {
		error.value = err instanceof Error ? err.message : 'Couldn’t join the club.'
	} finally {
		joining.value = false
	}
}
</script>
