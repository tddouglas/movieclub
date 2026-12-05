<template>
	<div class="mx-auto w-full max-w-[760px] px-5 py-8 md:py-14">
		<p class="mc-label mb-3">Across your clubs</p>
		<div class="flex flex-wrap items-center justify-between gap-4">
			<h1 class="font-display text-display-m">Notifications</h1>
			<button v-if="inbox.unreadCount" type="button" class="mc-btn mc-btn--secondary mc-btn--44" :disabled="busy" @click="markAll">Mark all as read</button>
		</div>
		<p v-if="inbox.unreadCount" class="mt-3 text-meta text-mc-muted" role="status">{{ inbox.unreadCount }} unread</p>
		<p v-if="inbox.error" class="mc-error mt-6" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ inbox.error }}</p>
		<button v-if="inbox.error" type="button" class="mc-btn mc-btn--secondary mc-btn--44 mt-3" @click="inbox.refresh()">Try again</button>
		<ul v-if="rows.length" class="mt-7 divide-y divide-mc-border border-b border-t border-mc-border" aria-label="Notifications" :aria-busy="busy">
			<li v-for="row in rows" :key="row.item.id">
				<router-link :to="row.to" custom v-slot="{href}">
					<a :href="href" class="group grid min-h-11 grid-cols-[8px_minmax(0,1fr)_20px] items-start gap-3 py-4" @click.prevent="open(row)">
						<span aria-hidden="true" class="mt-2 h-1.5 w-1.5 rounded-full" :class="!row.item.read_at && 'bg-mc-text'"></span>
						<span class="min-w-0 break-words">
							<span v-if="!row.item.read_at" class="sr-only">Unread. </span>
							<span class="block text-body group-hover:underline" :class="!row.item.read_at && 'font-semibold'">{{ row.text }}</span>
							<span class="mt-1 block text-meta text-mc-muted">{{ row.clubName }}, {{ row.date }}</span>
						</span>
						<MovieClubIcon name="chevron-right" :size="20" class="text-mc-muted"/>
					</a>
				</router-link>
			</li>
		</ul>
		<p v-else-if="!inbox.error" class="mt-7 border-t border-mc-border pt-5 text-mc-muted" role="status">{{ inbox.loading ? 'Loading notifications…' : 'You’re all caught up.' }}</p>
	</div>
</template>

<script setup lang="ts">
import {computed, ref} from 'vue'
import {useRouter} from 'vue-router'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import {notificationCopy} from '@/components/notifications/notificationCopy'
import {useNotifications} from '@/composables/useNotifications'
import {useToast} from '@/composables/useToast'
import {useClubStore} from '@/stores/club'

const inbox = useNotifications()
const clubs = useClubStore()
const router = useRouter()
const toast = useToast()
const busy = ref(false)

const rows = computed(() => {
	const timeZones = new Map(clubs.clubs.map((club) => [club.id, club.timezone]))
	const formatters = new Map<string | undefined, Intl.DateTimeFormat>()
	return inbox.items.map((item) => {
		const timeZone = item.club_id ? timeZones.get(item.club_id) : undefined
		let formatter = formatters.get(timeZone)
		if (!formatter) {
			formatter = new Intl.DateTimeFormat('en-US', {timeZone, month: 'short', day: 'numeric'})
			formatters.set(timeZone, formatter)
		}
		return {item, ...notificationCopy(item, timeZone), date: formatter.format(new Date(item.created_at))}
	})
})

async function act(task: () => Promise<unknown>) {
	if (busy.value) return
	busy.value = true
	try {
		await task()
	} catch (err) {
		toast.show(err instanceof Error ? err.message : 'Couldn’t open the notification.', {tone: 'danger'})
	} finally {
		busy.value = false
	}
}

function markAll() {
	return act(() => inbox.markRead())
}

function open({item, to}: typeof rows.value[number]) {
	return act(async () => {
		if (!item.read_at) await inbox.markRead([item.id])
		if (item.club_id && item.club_id !== clubs.currentClubId) await clubs.switchClub(item.club_id)
		await router.push(to)
	})
}
</script>
