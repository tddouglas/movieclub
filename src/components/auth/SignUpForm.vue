<template>
	<form class="space-y-4" @submit.prevent="signUp">
		<div>
			<label :for="`${id}-name`" class="mc-field-label">Your name</label>
			<input :id="`${id}-name`" v-model.trim="name" class="mc-input" autocomplete="name" maxlength="60" required>
		</div>
		<div>
			<label :for="`${id}-email`" class="mc-field-label">Email</label>
			<input :id="`${id}-email`" v-model.trim="email" class="mc-input" type="email" autocomplete="email" required>
		</div>
		<div>
			<label :for="`${id}-password`" class="mc-field-label">Password</label>
			<input :id="`${id}-password`" v-model="password" class="mc-input" type="password" autocomplete="new-password" minlength="6" required>
		</div>
		<p v-if="error" class="mc-error" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
		<button type="submit" class="mc-btn mc-btn--primary w-full" :disabled="loading">Create account</button>
	</form>
</template>

<script setup lang="ts">
import {ref} from 'vue'
import {useRouter} from 'vue-router'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import {useUserStore} from '@/stores/user'
import {authMessage} from '@/composables/authMessage'

const props = defineProps<{
	/** Where to go once the account has a session, and where the confirmation link returns to. */
	destination: string
	/** Prefix that keeps input ids unique when two forms are on one page. */
	id: string
}>()

const emit = defineEmits<{(e: 'sent', email: string): void}>()
const user = useUserStore()
const router = useRouter()
const name = ref('')
const email = ref('')
const password = ref('')
const loading = ref(false)
const error = ref('')

async function signUp() {
	if (loading.value) return
	if (!name.value) {
		error.value = 'Add the name you want the club to see.'
		return
	}
	loading.value = true
	error.value = ''
	const path = props.destination
	try {
		const {data, error: failure} = await user.createAccount(email.value, password.value, name.value, new URL(path, location.origin).href)
		if (failure) throw failure
		if (data.session) await router.replace(path)
		else emit('sent', email.value)
	} catch (err) {
		error.value = authMessage(err, 'Couldn’t create the account.')
	} finally {
		loading.value = false
	}
}
</script>
