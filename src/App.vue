<template>
	<Analytics v-if="isProd"/>
	<SpeedInsights v-if="isProd"/>
	<MovieClubToaster/>
	<div v-if="!appReady" class="flex min-h-screen items-center justify-center" role="status">
		<span class="sr-only">Loading Movieclub…</span>
		<div class="h-12 w-12 rounded-full border-4 border-mc-spotlight border-t-transparent motion-safe:animate-spin"></div>
	</div>
	<div v-else class="flex min-h-screen flex-col" :class="showNav && clubs.currentClubId && 'pb-[calc(72px+env(safe-area-inset-bottom))] lg:pb-0'">
		<NavBar v-if="showNav"/>
		<main v-if="showNav && clubs.loadError" class="mx-auto w-full max-w-[760px] flex-1 px-5 py-14">
			<h1 class="font-display text-title">Couldn’t load your clubs.</h1>
			<p class="mc-error mt-4" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ clubs.loadError }}</p>
			<button type="button" class="mc-btn mc-btn--secondary mt-6" :disabled="retrying" @click="retryClubs">Try again</button>
		</main>
		<main v-else class="w-full flex-1" :class="showNav && 'mx-auto max-w-[1200px]'">
			<router-view/>
		</main>
		<footer v-if="showNav && !clubs.loadError" class="mx-auto w-full max-w-[1200px] px-5 py-6 text-meta text-mc-muted md:px-8">
			This product uses the TMDB API but is not endorsed or certified by TMDB.
		</footer>
	</div>
</template>

<script setup lang="ts">
import {computed, onMounted, ref, watch} from 'vue'
import {useRoute, useRouter} from 'vue-router'
import {Analytics} from '@vercel/analytics/vue'
import {SpeedInsights} from '@vercel/speed-insights/vue'
import NavBar from '@/components/navbar/NavBar.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import MovieClubToaster from '@/components/movieClubUI/MovieClubToaster.vue'
import {useNotifications} from '@/composables/useNotifications'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'

const route = useRoute()
const router = useRouter()
const user = useUserStore()
const clubs = useClubStore()
useNotifications()

const appReady = ref(false)
const retrying = ref(false)
const isProd = import.meta.env.PROD
const showNav = computed(() => user.isLoggedIn && route.name !== 'login' && route.name !== 'signup' && !route.path.startsWith('/dev/'))

onMounted(async () => {
	await router.isReady()
	appReady.value = true
})

watch(() => user.isLoggedIn, (loggedIn) => {
	if (!loggedIn && route.meta.requiresAuth) void router.replace({name: 'login', query: {redirect: route.fullPath}})
})

async function retryClubs() {
	retrying.value = true
	try {
		await clubs.load()
		if (clubs.loadError) return
		if (route.meta.requiresClub && !clubs.currentClubId) await router.replace({name: 'onboarding'})
		else if (route.meta.requiresClubAdmin && !clubs.isAdmin) await router.replace({name: 'club'})
	} finally {
		retrying.value = false
	}
}
</script>