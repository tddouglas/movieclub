<template>
	<div class="mx-auto max-w-[560px] px-5 py-8 md:py-14">
		<p class="mc-label mb-3">Club setup</p>
		<template v-if="!user.profile?.display_name?.trim()">
			<h1 class="font-display text-display-m">What should we call you?</h1>
			<p class="mt-3 text-mc-muted">This is the name your club will see.</p>
			<form class="mt-7 space-y-4" @submit.prevent="saveName">
				<div>
					<label for="onboarding-name" class="mc-field-label">Your name</label>
					<input id="onboarding-name" v-model.trim="name" class="mc-input" autocomplete="name" maxlength="60" required>
				</div>
				<p v-if="error" role="alert" class="mc-error"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
				<button type="submit" class="mc-btn mc-btn--primary w-full sm:w-auto" :disabled="busy">Continue</button>
			</form>
		</template>
		<template v-else-if="step === 'start'">
			<h1 class="font-display text-display-m">Start a club</h1>
			<p class="mt-3 text-mc-muted">Name your club and set a regular movie night. You can change the details later.</p>
			<form class="mt-7 space-y-4" @submit.prevent="startClub">
				<ClubNightFields v-model="settings"/>
				<p v-if="error" role="alert" class="mc-error"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
				<button type="submit" class="mc-btn mc-btn--primary w-full sm:w-auto" :disabled="busy">Create club</button>
			</form>
			<router-link :to="{name: 'onboarding'}" class="mc-navlink mt-3 underline underline-offset-4">Back to club setup</router-link>
		</template>
		<template v-else-if="step === 'join'">
			<h1 class="font-display text-display-m">Join a club</h1>
			<p class="mt-3 text-mc-muted">Enter the invite code someone in the club shared with you.</p>
			<form class="mt-7 space-y-4" @submit.prevent="openInvite(code)">
				<div>
					<label for="onboarding-code" class="mc-field-label">Invite code</label>
					<input id="onboarding-code" v-model.trim="code" class="mc-input uppercase" autocapitalize="characters" autocomplete="off" spellcheck="false" required>
				</div>
				<p v-if="error" role="alert" class="mc-error"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
				<button type="submit" class="mc-btn mc-btn--primary w-full sm:w-auto" :disabled="busy">Find the club</button>
			</form>
			<router-link :to="{name: 'onboarding'}" class="mc-navlink mt-3 underline underline-offset-4">Back to club setup</router-link>
		</template>
		<template v-else>
			<h1 class="font-display text-display-m">Set up movie night.</h1>
			<p class="mt-3 text-mc-muted">Start a club with your friends, or join a club with an invite code.</p>
			<div class="mt-7 flex flex-col gap-3 sm:flex-row">
				<router-link :to="{name: 'onboarding', query: {intent: 'start'}}" class="mc-btn mc-btn--primary">Start a club</router-link>
				<router-link :to="{name: 'onboarding', query: {intent: 'join'}}" class="mc-btn mc-btn--secondary">Join a club</router-link>
			</div>
		</template>
	</div>
</template>

<script setup lang="ts">
import {computed, ref, watch} from 'vue'
import {useRoute, useRouter} from 'vue-router'
import ClubNightFields, {type ClubNightDraft} from '@/components/club/ClubNightFields.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import {supabase} from '@/database/supabaseClient'
import type {Tables} from '@/database/supabaseTypes'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'

const route = useRoute()
const router = useRouter()
const user = useUserStore()
const club = useClubStore()
const step = computed(() => route.query.intent)
const name = ref('')
const code = ref(typeof route.query.code === 'string' ? route.query.code : '')
const busy = ref(false)
const error = ref('')
const settings = ref<ClubNightDraft>({
	name: '', screeningWeekday: null, screeningTime: '', location: '',
	timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone || 'America/New_York',
})

watch(step, () => { error.value = '' })

async function saveName() {
	const id = user.user?.id
	if (!id || busy.value) return
	if (!name.value) {
		error.value = 'Add the name you want the club to see.'
		return
	}
	error.value = ''
	busy.value = true
	try {
		const {error: failure} = await supabase.from('users').update({display_name: name.value}).eq('id', id)
		if (failure) throw new Error(failure.message)
		await user.loadUserProfile()
		if (step.value === 'join' && code.value) await openInvite(code.value)
	} catch (err) {
		error.value = err instanceof Error ? err.message : 'Couldn’t save your name.'
	} finally {
		busy.value = false
	}
}

async function startClub() {
	if (busy.value) return
	error.value = ''
	busy.value = true
	try {
		const draft = settings.value
		const {data, error: failure} = await supabase.rpc('create_club', {
			name: draft.name, timezone: draft.timeZone, screening_weekday: draft.screeningWeekday ?? undefined,
			screening_time: draft.screeningTime || undefined, default_location: draft.location || undefined,
		}).single<Tables<'clubs'>>()
		if (failure) throw new Error(failure.message)
		await club.refresh(data.id)
		await router.replace({name: 'club'})
	} catch (err) {
		error.value = err instanceof Error ? err.message : 'Couldn’t create the club.'
	} finally {
		busy.value = false
	}
}

async function openInvite(invite: string) {
	if (!invite.trim()) {
		error.value = 'Enter your invite code first.'
		return
	}
	await router.push({name: 'join', params: {code: invite.trim()}})
}
</script>
