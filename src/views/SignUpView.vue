<template>
	<div class="mx-auto w-full max-w-[480px] px-5 py-14 md:py-20">
		<router-link to="/" aria-label="Movieclub home" class="mb-10 inline-flex min-h-11 items-center"><MovieClubWordmark :size="32"/></router-link>
		<h1 class="font-display text-display-m">{{ sentTo ? 'Check your email' : heading }}</h1>
		<p v-if="sentTo" class="mt-3 text-mc-muted" role="status">We sent a link to {{ sentTo }}. Open it to finish setting up your account.</p>
		<template v-else>
			<p class="mt-3 text-mc-muted">{{ description }}</p>
			<SignUpForm id="signup" class="mt-8" :destination="destination" @sent="sentTo = $event"/>
		</template>
		<router-link :to="{name: 'login', query: {redirect: destination}}" class="mc-navlink mt-4 underline underline-offset-4">Already have an account? Log in</router-link>
	</div>
</template>

<script setup lang="ts">
import {computed, ref} from 'vue'
import {useRoute, useRouter} from 'vue-router'
import MovieClubWordmark from '@/components/movieClubUI/MovieClubWordmark.vue'
import SignUpForm from '@/components/auth/SignUpForm.vue'
import {authRedirect} from '@/router'

const route = useRoute()
const router = useRouter()
const sentTo = ref('')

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
</script>
