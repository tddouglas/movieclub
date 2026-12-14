<template>
	<header class="sticky top-0 z-50 border-b border-mc-border bg-mc-bar pt-[env(safe-area-inset-top)]">
		<div class="relative mx-auto flex min-h-14 w-full max-w-[1200px] items-center justify-between gap-2 px-5 md:px-8 lg:min-h-16 lg:gap-5">
			<router-link :to="{name: 'club'}" aria-label="Movieclub home" class="flex min-h-11 shrink-0 items-center">
				<MovieClubWordmark :size="24" class="lg:hidden"/>
				<MovieClubWordmark :size="32" class="hidden lg:inline-flex"/>
			</router-link>
			<details ref="switcher" class="min-w-0 lg:relative" @keydown.esc.stop.prevent="closeMenu(switcher, true)">
				<summary class="flex min-h-11 min-w-0 max-w-[220px] cursor-pointer list-none items-center gap-1 rounded-control px-1 text-body-s font-semibold [&::-webkit-details-marker]:hidden lg:gap-2 lg:px-2"
					:aria-label="club.currentClub ? `Switch club, ${club.currentClub.name}` : 'Clubs'">
					<span class="truncate">{{ club.currentClub?.name ?? 'Clubs' }}</span>
					<MovieClubIcon name="chevron-down" :size="18" class="text-mc-muted"/>
				</summary>
				<div class="absolute inset-x-5 top-full mt-1 max-h-[60vh] overflow-auto rounded-sheet border border-mc-border bg-mc-surface p-2 shadow-overlay lg:left-0 lg:right-auto lg:w-64">
					<ul v-if="club.clubs.length">
						<li v-for="item in club.clubs" :key="item.id">
							<button type="button" class="flex min-h-11 w-full items-center justify-between gap-3 rounded-control px-3 text-left text-body-s hover:bg-mc-raised"
								:aria-current="item.id === club.currentClubId ? 'true' : undefined" :disabled="switching" @click="selectClub(item.id)">
								<span class="min-w-0 break-words">{{ item.name }}</span>
								<MovieClubIcon v-if="item.id === club.currentClubId" name="check" :size="18"/>
							</button>
						</li>
					</ul>
					<router-link :to="{name: 'onboarding'}" class="flex min-h-11 items-center gap-2 rounded-control px-3 text-body-s hover:bg-mc-raised"
						:class="club.clubs.length && 'mt-1 border-t border-mc-border'" @click="closeMenu(switcher)">
						<MovieClubIcon name="plus" :size="18"/>
						{{ club.clubs.length ? 'Start or join another club' : 'Start or join a club' }}
					</router-link>
				</div>
			</details>
			<nav v-if="club.currentClubId" aria-label="Main" class="hidden shrink-0 items-center gap-5 lg:flex">
				<router-link v-for="item in tabs" :key="item.to" :to="item.to" class="mc-navlink" :class="isActive(item.to) && 'is-active'">
					<span class="mc-cue" aria-hidden="true"></span>{{ item.label }}
					<template v-if="item.to === '/ballot' && club.needsVote">
						<span class="h-1.5 w-1.5 rounded-full bg-mc-action shadow-halation" aria-hidden="true"></span><span class="sr-only">, vote open</span>
					</template>
				</router-link>
			</nav>
			<div class="flex shrink-0 items-center lg:gap-1">
				<router-link v-if="club.isAdmin" :to="{name: 'admin'}" class="mc-navlink mr-1 hidden lg:inline-flex" active-class="is-active">Admin</router-link>
				<router-link :to="{name: 'notifications'}" class="mc-icon-btn relative" :aria-label="inbox.unreadCount ? `Notifications, ${inbox.unreadCount} unread` : 'Notifications'">
					<MovieClubIcon name="bell" :size="21"/>
					<span v-if="inbox.unreadCount" aria-hidden="true" class="absolute right-0 top-0 min-w-4 rounded-pill border border-mc-border-strong bg-mc-raised px-1 text-center text-[11px] leading-[15px]">
						{{ inbox.unreadCount > 99 ? '99+' : inbox.unreadCount }}
					</span>
				</router-link>
				<router-link :to="{name: 'profile'}" aria-label="Profile" class="mc-icon-btn hidden lg:inline-flex"><MovieClubAvatar :member="me" :size="28"/></router-link>
				<button type="button" class="mc-btn mc-btn--ghost mc-btn--44 hidden lg:inline-flex" :disabled="signingOut" @click="logout">Logout</button>
				<details ref="account" class="relative lg:hidden" @keydown.esc.stop.prevent="closeMenu(account, true)">
					<summary aria-label="Account" class="mc-icon-btn cursor-pointer list-none [&::-webkit-details-marker]:hidden"><MovieClubAvatar :member="me" :size="28"/></summary>
					<div class="absolute right-0 top-full mt-1 w-40 rounded-sheet border border-mc-border bg-mc-surface p-2 shadow-overlay">
						<router-link :to="{name: 'profile'}" class="flex min-h-11 items-center rounded-control px-3 text-body-s hover:bg-mc-raised" @click="closeMenu(account)">Profile</router-link>
						<router-link v-if="club.isAdmin" :to="{name: 'admin'}" class="flex min-h-11 items-center rounded-control px-3 text-body-s hover:bg-mc-raised" @click="closeMenu(account)">Admin</router-link>
						<button type="button" class="flex min-h-11 w-full items-center rounded-control px-3 text-body-s hover:bg-mc-raised" :disabled="signingOut" @click="logout">Logout</button>
					</div>
				</details>
			</div>
		</div>
	</header>
	<nav v-if="club.currentClubId" aria-label="Main" class="mc-tabbar lg:hidden">
		<router-link v-for="item in tabs" :key="item.to" :to="item.to" class="mc-tab" :class="isActive(item.to) && 'is-active'">
			<span class="mc-cue" aria-hidden="true"></span>
			<span class="relative flex">
				<MovieClubIcon :name="item.icon" :size="22"/>
				<span v-if="item.to === '/ballot' && club.needsVote" class="absolute -right-1 top-0 h-1.5 w-1.5 rounded-full bg-mc-action shadow-halation" aria-hidden="true"></span>
			</span>
			<span>{{ item.label }}<span v-if="item.to === '/ballot' && club.needsVote" class="sr-only">, vote open</span></span>
		</router-link>
	</nav>
</template>

<script setup lang="ts">
import {onMounted, onBeforeUnmount, ref, watch} from 'vue'
import {useRoute, useRouter} from 'vue-router'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import MovieClubWordmark from '@/components/movieClubUI/MovieClubWordmark.vue'
import {useNotifications} from '@/composables/useNotifications'
import {useOwnAvatar} from '@/composables/useProfilePhoto'
import {useToast} from '@/composables/useToast'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'

const user = useUserStore()
const club = useClubStore()
const inbox = useNotifications()
const toast = useToast()
const me = useOwnAvatar()
const route = useRoute()
const router = useRouter()
const switcher = ref<HTMLDetailsElement | null>(null)
const account = ref<HTMLDetailsElement | null>(null)
const switching = ref(false)
const signingOut = ref(false)

const tabs = [
	{label: 'Club', to: '/club', icon: 'home'},
	{label: 'Ballot', to: '/ballot', icon: 'ballot'},
	{label: 'Schedule', to: '/schedule', icon: 'calendar'},
	{label: 'Stats', to: '/stats', icon: 'chart'},
] as const

function isActive(path: string) {
	return route.path === path || route.path.startsWith(`${path}/`)
}

function closeMenu(menu: HTMLDetailsElement | null, focus = false) {
	if (!menu?.open) return
	menu.open = false
	if (focus) menu.querySelector('summary')?.focus()
}

function outside(event: PointerEvent) {
	if (!(event.target instanceof Node)) return
	if (!switcher.value?.contains(event.target)) closeMenu(switcher.value)
	if (!account.value?.contains(event.target)) closeMenu(account.value)
}

watch(() => route.fullPath, () => {
	closeMenu(switcher.value)
	closeMenu(account.value)
})
onMounted(() => document.addEventListener('pointerdown', outside))
onBeforeUnmount(() => document.removeEventListener('pointerdown', outside))

async function selectClub(id: string) {
	if (switching.value) return
	if (id === club.currentClubId) {
		closeMenu(switcher.value, true)
		return
	}
	switching.value = true
	try {
		await club.switchClub(id)
		closeMenu(switcher.value, true)
		await router.push({name: 'club'})
	} catch (err) {
		toast.show(err instanceof Error ? err.message : 'Couldn’t switch clubs.', {tone: 'danger'})
	} finally {
		switching.value = false
	}
}

async function logout() {
	if (signingOut.value) return
	signingOut.value = true
	try {
		await user.logout()
		await router.replace({name: 'login'})
	} catch (err) {
		toast.show(err instanceof Error ? err.message : 'Couldn’t log out.', {tone: 'danger'})
	} finally {
		signingOut.value = false
	}
}
</script>
