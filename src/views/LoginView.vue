<template>
	<div class="relative flex min-h-screen items-center justify-center bg-cover bg-center px-5 py-12"
		:style="{backgroundImage: `url(${bgImage})`}">
		<div class="absolute inset-0 bg-mc-letterbox/60" aria-hidden="true"></div>
		<div class="relative w-full max-w-md rounded-sheet bg-mc-surface p-6 shadow-overlay sm:p-8">
			<h1 class="text-center font-display text-title">Log in</h1>
			<form v-if="method === 'email'" class="mt-6 space-y-4" @submit.prevent="logInWithEmail(email, password)">
				<div>
					<label for="login-email" class="mc-field-label">Email</label>
					<input id="login-email" v-model.trim="email" type="email" autocomplete="email" class="mc-input" required>
				</div>
				<div>
					<label for="login-password" class="mc-field-label">Password</label>
					<input id="login-password" v-model="password" type="password" autocomplete="current-password" class="mc-input" required>
				</div>
				<button type="submit" class="mc-btn mc-btn--primary w-full" :disabled="loading">Log in</button>
			</form>
			<form v-else class="mt-6 space-y-4" @submit.prevent="submitSms">
				<div v-if="!codeSent">
					<label for="login-phone" class="mc-field-label">Phone number</label>
					<input id="login-phone" v-model.trim="phone" type="tel" autocomplete="tel" placeholder="555-123-4567" class="mc-input" required>
				</div>
				<div v-else>
					<label for="login-code" class="mc-field-label">Code from your text</label>
					<input id="login-code" v-model.trim="code" inputmode="numeric" autocomplete="one-time-code" class="mc-input" required>
				</div>
				<button type="submit" class="mc-btn mc-btn--primary w-full" :disabled="loading">{{ codeSent ? 'Log in' : 'Text me a code' }}</button>
			</form>
			<p v-if="error" role="alert" class="mc-error mt-4"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
			<div class="mt-4 flex flex-wrap items-center justify-between gap-x-3">
				<button v-if="!isDev" type="button" class="mc-btn mc-btn--ghost mc-btn--44 -ml-3" :disabled="loading" @click="switchMethod">
					{{ method === 'sms' ? 'Log in with email' : 'Log in with SMS' }}
				</button>
				<router-link :to="signupLink" class="mc-navlink underline underline-offset-4" :class="{'ml-auto': isDev}">Sign up</router-link>
			</div>
			<DevLoginPicker v-if="DevLoginPicker" :disabled="loading" @pick="logInWithEmail"/>
		</div>
	</div>
</template>

<script setup lang="ts">
import {computed, defineAsyncComponent, ref} from 'vue'
import {useRoute, useRouter} from 'vue-router'
import {authRedirect} from '@/router'
import {useUserStore} from '@/stores/user'
import {authMessage} from '@/composables/authMessage'
import bgImage from '@/assets/movieclub_entertained.jpeg'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'

const route = useRoute()
const router = useRouter()
const user = useUserStore()
const isDev = import.meta.env.DEV
const DevLoginPicker = import.meta.env.DEV ? defineAsyncComponent(() => import('@/components/club/DevLoginPicker.vue')) : null
const method = ref<'sms' | 'email'>(import.meta.env.DEV ? 'email' : 'sms')
const email = ref('')
const password = ref('')
const phone = ref('')
const code = ref('')
const codeSent = ref(false)
const loading = ref(false)
const error = ref('')
const destination = computed(() => authRedirect(route.query.redirect))
const signupLink = computed(() => {
	const target = router.resolve(destination.value)
	const invite = target.name === 'join' && typeof target.params.code === 'string' ? target.params.code : null
	return {name: 'signup', query: invite
		? {intent: 'join', code: invite, redirect: destination.value}
		: {redirect: route.query.redirect ? destination.value : undefined}}
})

function switchMethod() {
	method.value = method.value === 'sms' ? 'email' : 'sms'
	codeSent.value = false
	code.value = ''
	error.value = ''
}

async function logIn(task: () => Promise<void>) {
	if (loading.value) return
	loading.value = true
	error.value = ''
	try {
		await task()
	} catch (err) {
		error.value = authMessage(err, 'Couldn’t log in.')
	} finally {
		loading.value = false
	}
}

function logInWithEmail(address: string, secret: string) {
	return logIn(async () => {
		await user.loginEmail(address, secret)
		await router.replace(destination.value)
	})
}

function submitSms() {
	return logIn(async () => {
		const digits = phone.value.replace(/\D/g, '')
		if (digits.length !== 10) throw new Error('Please provide a valid 10-digit phone number.')
		if (!codeSent.value) {
			await user.sendOtp(`+1${digits}`)
			codeSent.value = true
			return
		}
		await user.verifySmsOtp(`+1${digits}`, code.value)
		await router.replace(destination.value)
	})
}
</script>
