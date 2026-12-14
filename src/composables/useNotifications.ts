import {computed, ref, shallowRef, watch} from 'vue'
import {defineStore} from 'pinia'
import {supabase} from '@/database/supabaseClient'
import type {Tables} from '@/database/supabaseTypes'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'
import {notificationCopy} from '@/components/notifications/notificationCopy'
import {useToast} from '@/composables/useToast'

type Notification = Tables<'notifications'>

export const useNotifications = defineStore('notifications', () => {
	const user = useUserStore()
	const clubs = useClubStore()
	const toast = useToast()
	const items = shallowRef<Notification[]>([])
	const loading = ref(false)
	const error = ref('')
	const unreadCount = computed(() => items.value.reduce((count, row) => count + Number(!row.read_at), 0))
	let request = 0

	async function refresh() {
		const id = user.user?.id
		if (!id) return
		const version = ++request
		loading.value = true
		const {data, error: failure} = await supabase.from('notifications').select('*')
			.eq('user_id', id).order('created_at', {ascending: false})
		if (version !== request) return
		loading.value = false
		if (failure) {
			error.value = failure.message
			return
		}
		error.value = ''
		const merged = new Map(items.value.map((row) => [row.id, row]))
		for (const row of data) {
			row.read_at ??= merged.get(row.id)?.read_at ?? null
			merged.set(row.id, row)
		}
		items.value = [...merged.values()].sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at))
	}

	watch(() => user.user?.id, (id, _, onCleanup) => {
		request++
		items.value = []
		loading.value = false
		error.value = ''
		if (!id) return
		const channel = supabase.channel(`user-notifications:${id}:${request}`)
			.on('postgres_changes', {event: 'INSERT', schema: 'public', table: 'notifications', filter: `user_id=eq.${id}`}, ({new: row}) => {
				const item = row as Notification
				if (user.user?.id !== id || items.value.some(({id}) => id === item.id)) return
				items.value = [item, ...items.value]
				const timeZone = clubs.clubs.find(({id}) => id === item.club_id)?.timezone
				toast.show(notificationCopy(item, timeZone).text)
			})
			.subscribe((status) => {
				if (status === 'SUBSCRIBED' && user.user?.id === id) void refresh()
			})
		void refresh()
		onCleanup(() => { void supabase.removeChannel(channel) })
	}, {immediate: true})

	async function markRead(ids?: string[]) {
		const userId = user.user?.id
		if (!userId) return
		const selection = new Set(ids ?? items.value.filter(({read_at}) => !read_at).map(({id}) => id))
		const {error} = await supabase.rpc('mark_notifications_read', ids ? {ids} : {})
		if (error) throw new Error(error.message)
		if (user.user?.id !== userId) return
		const at = new Date().toISOString()
		items.value = items.value.map((row) => !row.read_at && selection.has(row.id) ? {...row, read_at: at} : row)
	}

	return {items, loading, error, unreadCount, markRead, refresh}
})
