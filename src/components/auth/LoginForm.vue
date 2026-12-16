<template>
	<div>
		<form v-if="method === 'email'" class="space-y-4" @submit.prevent="logInWithEmail(email, password)">
			<div>
				<label :for="`${id}-email`" class="mc-field-label">Email</label>
				<input :id="`${id}-email`" v-model.trim="email" type="email" autocomplete="email" class="mc-input" required>
			</div>
			<div>
				<label :for="`${id}-password`" class="mc-field-label">Password</label>
				<input :id="`${id}-password`" v-model="password" type="password" autocomplete="current-password" class="mc-input" required>
			</div>
			<button type="submit" class="mc-btn mc-btn--primary w-full" :disabled="loading">Log in</button>
		</form>
		<form v-else class="space-y-4" @submit.prevent="submitSms">
			<div v-if="!codeSent">
				<label :for="`${id}-phone`" class="mc-field-label">Phone number</label>
				<input :id="`${id}-phone`" v-model.trim="phone" type="tel" autocomplete="tel" placeholder="555-123-4567" class="mc-input" required>
			</div>
			<div v-else>
				<label :for="`${id}-code`" class="mc-field-label">Code from your text</label>
				<input :id="`${id}-code`" v-model.trim="code" inputmode="numeric" autocomplete="one-time-code" class="mc-input" required>
			</div>
			<button type="submit" class="mc-btn mc-btn--primary w-full" :disabled="loading">{{ codeSent ? 'Log in' : 'Text me a code' }}</button>
		</form>
		<p v-if="error" role="alert" class="mc-error mt-4"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
		<div class="mt-4 flex flex-wrap items-center justify-between gap-x-3">
			<button v-if="!isDev" type="button" class="mc-btn mc-btn--ghost mc-btn--44 -ml-3" :disabled="loading" @click="switchMethod">
				{{ method === 'sms' ? 'Log in with email' : 'Log in with SMS' }}
			</button>
			<div class="ml-auto"><slot name="signup"/></div>
		</div>
		<DevLoginPicker v-if="DevLoginPicker" :disabled="loading" @pick="logInWithEmail"/>
	</div>
</template>

<script setup lang="ts">
import {defineAsyncComponent, ref} from 'vue'
import {useRouter} from 'vue-router'
import {useUserStore} from '@/stores/user'
import {authMessage} from '@/composables/authMessage'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'

const props = defineProps<{
	/** Where to go after a successful login. */
	destination: string
	/** Prefix that keeps input ids unique when two forms are on one page. */
	id: string
}>()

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
		await router.replace(props.destination)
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
		await router.replace(props.destination)
	})
}
</script>
