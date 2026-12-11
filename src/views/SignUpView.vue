<template>
	<div class="mx-auto w-full max-w-[480px] px-5 py-14 md:py-20">
		<router-link to="/" aria-label="Movieclub home" class="mb-10 inline-flex min-h-11 items-center"><MovieClubWordmark :size="32"/></router-link>
		<h1 class="font-display text-display-m">{{ sent ? 'Check your email' : heading }}</h1>
		<p v-if="sent" class="mt-3 text-mc-muted" role="status">We sent a link to {{ email }}. Open it to finish setting up your account.</p>
		<template v-else>
			<p class="mt-3 text-mc-muted">{{ description }}</p>
			<form class="mt-8 space-y-4" @submit.prevent="signUp">
				<div>
					<label for="signup-name" class="mc-field-label">Your name</label>
					<input id="signup-name" v-model.trim="name" class="mc-input" autocomplete="name" maxlength="60" required>
				</div>
				<div>
					<label for="signup-email" class="mc-field-label">Email</label>
					<input id="signup-email" v-model.trim="email" class="mc-input" type="email" autocomplete="email" required>
				</div>
				<div>
					<label for="signup-password" class="mc-field-label">Password</label>
					<input id="signup-password" v-model="password" class="mc-input" type="password" autocomplete="new-password" minlength="6" required>
				</div>
				<p v-if="error" class="mc-error" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
				<button type="submit" class="mc-btn mc-btn--primary w-full" :disabled="loading">Create account</button>
			</form>
		</template>
		<router-link :to="{name: 'login', query: {redirect: destination}}" class="mc-navlink mt-4 underline underline-offset-4">Already have an account? Log in</router-link>
	</div>
</template>

<script setup lang="ts">
import {computed, ref} from 'vue'
import {useRoute, useRouter} from 'vue-router'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import MovieClubWordmark from '@/components/movieClubUI/MovieClubWordmark.vue'
import {authRedirect} from '@/router'
import {useUserStore} from '@/stores/user'
import {authMessage} from '@/composables/authMessage'

const user = useUserStore()
const route = useRoute()
const router = useRouter()
const name = ref('')
const email = ref('')
const password = ref('')
const loading = ref(false)
const sent = ref(false)
const error = ref('')

const intent = computed(() => route.query.intent)
const heading = computed(() => intent.value === 'start' ? 'Start a club' : intent.value === 'join' ? 'Join a club' : 'Make an account')
const description = computed(() => intent.value === 'start' ? 'Make an account first. Then set your club’s movie night.'
	: intent.value === 'join' ? 'Make an account to open your invitation.' : 'Start a movie club or join one with a code.')
const destination = computed(() => {
	const code = route.query.code
	const next = intent.value === 'join' && typeof code === 'string' && code
		? {name: 'join', params: {code}}
		: intent.value === 'start' || intent.value === 'join'
			? {name: 'onboarding', query: {intent: intent.value}}
			: {name: 'club'}
	return authRedirect(route.query.redirect, router.resolve(next).fullPath)
})

async function signUp() {
	if (loading.value) return
	if (!name.value) {
		error.value = 'Add the name you want the club to see.'
		return
	}
	loading.value = true
	error.value = ''
	const path = destination.value
	try {
		const {data, error: failure} = await user.createAccount(email.value, password.value, name.value, new URL(path, location.origin).href)
		if (failure) throw failure
		if (data.session) await router.replace(path)
		else sent.value = true
	} catch (err) {
		error.value = authMessage(err, 'Couldn’t create the account.')
	} finally {
		loading.value = false
	}
}
</script>
