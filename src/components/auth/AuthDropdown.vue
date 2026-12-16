<template>
	<div ref="root" class="md:relative">
		<button type="button" class="inline-flex min-h-11 items-center px-2 text-[15px] font-medium" aria-haspopup="dialog"
			:aria-expanded="open" aria-controls="auth-dropdown" @click="toggle">Log in</button>
		<div v-if="open" id="auth-dropdown" role="dialog" aria-label="Log in or sign up"
			class="fixed inset-x-5 top-[76px] z-30 max-h-[calc(100vh-96px)] overflow-y-auto rounded-sheet bg-mc-surface p-5 text-mc-text shadow-overlay md:absolute md:inset-x-auto md:right-0 md:top-full md:mt-2 md:w-[360px]">
			<div role="tablist" aria-label="Account" class="mb-5 grid grid-cols-2 gap-1 rounded-full bg-mc-bg p-1">
				<button v-for="item in tabs" :key="item.id" :id="`auth-tab-${item.id}`" type="button" role="tab"
					class="min-h-11 rounded-full text-[15px] font-medium"
					:class="tab === item.id ? 'bg-mc-surface shadow-overlay' : 'text-mc-muted'"
					:aria-selected="tab === item.id" :aria-controls="`auth-panel-${item.id}`" @click="tab = item.id">{{ item.label }}</button>
			</div>
			<div v-if="tab === 'login'" id="auth-panel-login" role="tabpanel" aria-labelledby="auth-tab-login">
				<LoginForm id="dropdown-login" :destination="authRedirect(route.query.redirect)"/>
			</div>
			<div v-else id="auth-panel-signup" role="tabpanel" aria-labelledby="auth-tab-signup">
				<template v-if="sentTo">
					<h2 class="font-display text-title">Check your email</h2>
					<p class="mt-3 text-mc-muted" role="status">We sent a link to {{ sentTo }}. Open it to finish setting up your account.</p>
				</template>
				<SignUpForm v-else id="dropdown-signup" :destination="signupDestination" @sent="sentTo = $event"/>
			</div>
		</div>
	</div>
</template>

<script setup lang="ts">
import {nextTick, onBeforeUnmount, ref, watch} from 'vue'
import {useRoute, useRouter} from 'vue-router'
import {authRedirect} from '@/router'
import LoginForm from '@/components/auth/LoginForm.vue'
import SignUpForm from '@/components/auth/SignUpForm.vue'

const tabs = [{id: 'login', label: 'Log in'}, {id: 'signup', label: 'Sign up'}] as const
const route = useRoute()
const router = useRouter()
const root = ref<HTMLElement>()
const open = ref(false)
const tab = ref<(typeof tabs)[number]['id']>('login')
const sentTo = ref('')
// Same destination SignUpView computes for a sign-up with no intent: the club page, which sends a club-less account to onboarding.
const signupDestination = router.resolve(authRedirect(route.query.redirect)).fullPath

function toggle() {
	open.value = !open.value
}

function onPointerDown(event: PointerEvent) {
	if (root.value && !root.value.contains(event.target as Node)) open.value = false
}

function onKeydown(event: KeyboardEvent) {
	if (event.key !== 'Escape') return
	open.value = false
	root.value?.querySelector('button')?.focus()
}

watch(open, (isOpen) => {
	if (isOpen) {
		document.addEventListener('pointerdown', onPointerDown)
		document.addEventListener('keydown', onKeydown)
		void nextTick(() => root.value?.querySelector<HTMLElement>('#auth-dropdown input')?.focus())
	} else {
		document.removeEventListener('pointerdown', onPointerDown)
		document.removeEventListener('keydown', onKeydown)
	}
})
watch(tab, () => void nextTick(() => root.value?.querySelector<HTMLElement>('#auth-dropdown input')?.focus()))
onBeforeUnmount(() => {
	document.removeEventListener('pointerdown', onPointerDown)
	document.removeEventListener('keydown', onKeydown)
})
</script>
