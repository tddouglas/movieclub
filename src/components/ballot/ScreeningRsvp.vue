<template>
	<section aria-labelledby="rsvp-heading" class="flex flex-col gap-3">
		<h2 id="rsvp-heading" class="text-heading">
			Are you in?
			<span class="text-body-s font-normal text-mc-muted">{{ screeningDetails }}</span>
		</h2>
		<div :aria-busy="loading || saving" :class="(loading || saving) && 'opacity-70'">
			<RsvpSegmented :model-value="myStatus" :label="rsvpLabel" @update:model-value="saveRsvp"/>
		</div>
		<p v-if="error" role="alert" class="mc-error">
			<MovieClubIcon name="alert" :size="14"/>{{ error }}
		</p>
		<div v-if="going.length" class="flex items-center gap-3">
			<div class="flex items-center shrink-0" aria-hidden="true">
				<span v-for="(member, index) in going.slice(0, 6)" :key="member.id" class="flex rounded-full mc-avatar--stack" :class="index > 0 && '-ml-2'">
					<MovieClubAvatar :member="member" :size="32"/>
				</span>
			</div>
			<p class="text-meta text-mc-muted">{{ joinNames(going.map(member => member.name)) }} {{ going.length === 1 ? 'is' : 'are' }} going.</p>
		</div>
		<p v-else-if="!loading && !error" class="text-meta text-mc-muted">Nobody's said they're going yet.</p>
		<div>
			<button type="button" class="mc-btn mc-btn--ghost !px-0" :disabled="!screeningAt" @click="addToCalendar">
				<MovieClubIcon name="calendar" :size="18"/> Add to calendar
			</button>
			<p v-if="!screeningAt" class="text-meta text-mc-muted">The screening date hasn't been set yet.</p>
		</div>
	</section>
</template>

<script setup lang="ts">
import { computed, onScopeDispose, ref, watch } from 'vue'
import { supabase } from '@/database/supabaseClient'
import { useClubStore } from '@/stores/club'
import { useUserStore } from '@/stores/user'
import { useToast } from '@/composables/useToast'
import { useCalendar } from '@/composables/useCalendar'
import { asMember, dayAndTime, joinNames } from './ballotHelpers'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import RsvpSegmented from '@/components/movieClubUI/RsvpSegmented.vue'
import type { Tables } from '@/database/supabaseTypes'
import type { FilmVM, RsvpStatus } from '@/types/film'

type Rsvp = Pick<Tables<'rsvps'>, 'user_id' | 'status'> & {
	profile: Pick<Tables<'users'>, 'id' | 'display_name' | 'headshot_url'> | null
}

const props = defineProps<{
	sessionId: string
	reelNumber: number
	screeningAt: string | null
	location: string | null
	film: FilmVM | null
}>()

const club = useClubStore()
const user = useUserStore()
const toast = useToast()
const calendar = useCalendar()
const rsvps = ref<Rsvp[]>([])
const loading = ref(true)
const saving = ref(false)
const error = ref('')
let generation = 0

const screeningDetails = computed(() => {
	const time = props.screeningAt ? dayAndTime(props.screeningAt, club.currentClub?.timezone ?? 'UTC') : 'Date to be decided'
	return props.location ? `${time}, ${props.location}` : time
})
const rsvpLabel = computed(() => props.screeningAt ? `RSVP for ${dayAndTime(props.screeningAt, club.currentClub?.timezone ?? 'UTC')}` : 'RSVP for the screening')
const myStatus = computed<RsvpStatus | null>(() => {
	const status = rsvps.value.find(row => row.user_id === user.user?.id)?.status
	return status === 'going' || status === 'maybe' || status === 'cant' ? status : null
})
const going = computed(() => rsvps.value.filter(row => row.status === 'going').map(row => {
	const member = club.members.find(item => item.user_id === row.user_id)
	return asMember(member?.profile ?? row.profile, row.user_id)
}))

async function loadRsvps(version: number) {
	loading.value = true
	error.value = ''
	const { data, error: readError } = await supabase.from('rsvps')
		.select('user_id, status, profile:users!rsvps_user_id_fkey(id, display_name, headshot_url)')
		.eq('session_id', props.sessionId)
	if (version !== generation) return
	if (readError) error.value = readError.message
	else rsvps.value = data
	loading.value = false
}

watch([() => props.sessionId, () => club.currentClubId, () => user.user?.id], () => {
	const version = ++generation
	rsvps.value = []
	saving.value = false
	void loadRsvps(version)
}, { immediate: true })
onScopeDispose(() => { generation++ })

async function saveRsvp(status: RsvpStatus) {
	if (saving.value || loading.value || !user.user?.id || status === myStatus.value) return
	const version = generation
	const sessionId = props.sessionId
	const userId = user.user.id as string
	saving.value = true
	const { data, error: saveError } = await supabase.from('rsvps')
		.upsert({ session_id: sessionId, user_id: userId, status, updated_at: new Date().toISOString() }, { onConflict: 'session_id,user_id' })
		.select('user_id, status, profile:users!rsvps_user_id_fkey(id, display_name, headshot_url)').single()
	if (version !== generation) return
	saving.value = false
	if (saveError) {
		toast.show(saveError.code === '42501' ? 'RSVPs for this night are closed.' : saveError.message, { tone: 'danger' })
		return
	}
	rsvps.value = [...rsvps.value.filter(row => row.user_id !== userId), data]
}

function addToCalendar() {
	if (!props.screeningAt || !club.currentClub) return
	try {
		calendar.download({
			id: props.sessionId,
			clubName: club.currentClub.name,
			filmTitle: props.film?.title ?? 'Film to be decided',
			screeningAt: props.screeningAt,
			runtimeMinutes: props.film?.runtimeMinutes,
			location: props.location,
			description: `Reel ${props.reelNumber}. ${props.film ? `${props.film.title} with ${club.currentClub.name}.` : 'The film has not been decided yet.'}`,
			reelNumber: props.reelNumber,
		})
	} catch (caught) {
		toast.show(caught instanceof Error ? caught.message : 'Could not create the calendar event.', { tone: 'danger' })
	}
}
</script>
