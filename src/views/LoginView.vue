<template>
	<div class="relative flex min-h-screen items-center justify-center bg-cover bg-center px-5 py-12"
		:style="{backgroundImage: `url(${bgImage})`}">
		<div class="absolute inset-0 bg-mc-letterbox/60" aria-hidden="true"></div>
		<div class="relative w-full max-w-md rounded-sheet bg-mc-surface p-6 shadow-overlay sm:p-8">
			<h1 class="mb-6 text-center font-display text-title">Log in</h1>
			<LoginForm id="login" :destination="destination">
				<template #signup>
					<router-link :to="signupLink" class="mc-navlink underline underline-offset-4">Sign up</router-link>
				</template>
			</LoginForm>
		</div>
	</div>
</template>

<script setup lang="ts">
import {computed} from 'vue'
import {useRoute, useRouter} from 'vue-router'
import {authRedirect} from '@/router'
import bgImage from '@/assets/movieclub_entertained.jpeg'
import LoginForm from '@/components/auth/LoginForm.vue'

const route = useRoute()
const router = useRouter()
const destination = computed(() => authRedirect(route.query.redirect))
const signupLink = computed(() => {
	const target = router.resolve(destination.value)
	const invite = target.name === 'join' && typeof target.params.code === 'string' ? target.params.code : null
	return {name: 'signup', query: invite
		? {intent: 'join', code: invite, redirect: destination.value}
		: {redirect: route.query.redirect ? destination.value : undefined}}
})
</script>
