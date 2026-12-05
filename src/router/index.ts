import {createRouter, createWebHistory} from 'vue-router'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'

declare module 'vue-router' {
	interface RouteMeta {
		public?: boolean
		requiresAuth?: boolean
		requiresClub?: boolean
		requiresClubAdmin?: boolean
	}
}

const publicPage = {public: true}
const auth = {requiresAuth: true}
const club = {...auth, requiresClub: true}

const router = createRouter({
	history: createWebHistory(),
	routes: [
		{path: '/', name: 'landing', component: () => import('@/views/Landing.vue'), meta: publicPage},
		{path: '/login', name: 'login', component: () => import('@/views/LoginView.vue'), meta: publicPage},
		{path: '/signup', name: 'signup', component: () => import('@/views/SignUpView.vue'), meta: publicPage},
		{path: '/join/:code', name: 'join', component: () => import('@/views/JoinClub.vue'), meta: publicPage},
		{path: '/onboarding', name: 'onboarding', component: () => import('@/views/Onboarding.vue'), meta: auth},
		{path: '/club', name: 'club', component: () => import('@/views/ClubHome.vue'), meta: club},
		{path: '/ballot', name: 'ballot', component: () => import('@/views/BallotVote.vue'), meta: club},
		{path: '/ballot/:pollId/result', name: 'ballot-result', component: () => import('@/views/BallotResult.vue'), meta: club},
		{path: '/nominate', name: 'nominate', component: () => import('@/views/NominateYourTurn.vue'), meta: club},
		{path: '/nominate/pick', name: 'nominate-pick', component: () => import('@/views/NominatePick.vue'), meta: club},
		{path: '/nominate/review', name: 'nominate-review', component: () => import('@/views/NominateReview.vue'), meta: club},
		{path: '/schedule', name: 'schedule', component: () => import('@/views/Schedule.vue'), meta: club},
		{path: '/stats', name: 'stats', component: () => import('@/views/MemberStats.vue'), meta: club},
		{path: '/stats/:userId', name: 'member-stats', component: () => import('@/views/MemberStats.vue'), meta: club},
		{path: '/profile', name: 'profile', component: () => import('@/views/Profile.vue'), meta: auth},
		{path: '/notifications', name: 'notifications', component: () => import('@/views/Notifications.vue'), meta: auth},
		{path: '/admin', name: 'admin', component: () => import('@/views/AdminPage.vue'), meta: {...club, requiresClubAdmin: true}},
		{path: '/:pathMatch(.*)*', name: 'not-found', component: () => import('@/views/NotFound.vue'), meta: publicPage},
	],
	scrollBehavior(to, from, savedPosition) {
		return savedPosition ?? (to.path !== from.path ? {top: 0} : undefined)
	},
})

if (import.meta.env.DEV) {
	router.addRoute({path: '/dev/gallery', component: () => import('@/views/dev/Gallery.vue'), meta: publicPage})
	router.addRoute({path: '/dev/landing', component: () => import('@/views/Landing.vue'), meta: publicPage})
}

router.beforeEach(async (to) => {
	const user = useUserStore()
	await user.loadUserSession()
	if (!user.isLoggedIn) {
		if (to.meta.requiresAuth) return {name: 'login', query: {redirect: to.fullPath}}
		return
	}
	if (to.name === 'landing') return {name: 'club'}

	const clubs = useClubStore()
	await clubs.load()
	if (clubs.loadError) return
	if (to.meta.requiresClub && !clubs.currentClubId) return {name: 'onboarding'}
	if (to.meta.requiresClubAdmin && !clubs.isAdmin) return {name: 'club'}
})

export function authRedirect(value: unknown, fallback = '/club'): string {
	return typeof value === 'string' && /^\/(?!\/)/.test(value) && !/[\\\u0000-\u001f]/.test(value)
		? value : fallback
}

export default router