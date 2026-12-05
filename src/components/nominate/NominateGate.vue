<template>
	<p v-if="error" class="mc-error mx-auto max-w-[640px] px-5 py-8" role="alert">
		<MovieClubIcon name="alert" :size="16"/>
		{{ error }}
	</p>
	<p v-else-if="loading" class="mx-auto max-w-[640px] px-5 py-8 text-body-s text-mc-muted" role="status">Checking who’s picking…</p>
	<section v-else-if="blocked" class="mx-auto max-w-[640px] px-5 py-12">
		<h1 class="font-display text-title font-semibold">{{ blocked }}</h1>
		<RouterLink to="/ballot" class="mc-btn mc-btn--secondary mt-6">Go to the ballot</RouterLink>
	</section>
	<slot v-else :defaults="defaults" :reel-number="reelNumber" :turn-of="turnOf"/>
</template>

<script setup lang="ts">
import { ref, shallowRef, watch } from 'vue'
import { supabase } from '@/database/supabaseClient'
import { useClubStore } from '@/stores/club'
import { useUserStore } from '@/stores/user'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import type { ScheduleDefaults } from './nomination'

const props = defineProps<{ step: 'your-turn' | 'pick' | 'review' }>()
const clubs = useClubStore()
const user = useUserStore()
const error = ref('')
const blocked = ref('')
const loading = ref(true)
const defaults = shallowRef<ScheduleDefaults | null>(null)
const reelNumber = ref(1)
const turnOf = ref('')

watch([() => clubs.currentClubId, () => user.user?.id, () => clubs.isAdmin], async ([clubId, userId, admin], _, onCleanup) => {
	let current = true
	onCleanup(() => { current = false })
	loading.value = true
	error.value = ''
	blocked.value = ''
	defaults.value = null
	turnOf.value = ''
	if (!clubId || !userId) {
		error.value = clubs.loadError || 'Choose a club before picking films.'
		return
	}

	const [poll, nominator] = await Promise.all([
		supabase.from('polls').select('nominator_id, nominator:users!polls_nominator_id_fkey(display_name)')
			.eq('club_id', clubId).is('closed_at', null).maybeSingle(),
		supabase.rpc('current_nominator', { club_id: clubId }),
	])
	if (!current) return
	const queryError = poll.error ?? nominator.error
	const nominatorName = clubs.members.find(member => member.user_id === nominator.data)?.profile?.display_name
	if (queryError) {
		error.value = queryError.message
	} else if (poll.data) {
		const name = poll.data.nominator?.display_name
		blocked.value = poll.data.nominator_id === userId ? 'You’ve already opened this ballot.'
			: name ? `${name} has already opened this ballot.` : 'The ballot is already open.'
	} else if (!admin && nominator.data !== userId) {
		blocked.value = nominatorName ? `${nominatorName} is picking this week.` : 'It isn’t your turn to pick.'
	} else if (props.step !== 'pick') {
		// An admin out of turn sends the current nominator's ballot; with nobody in the rotation it is their own.
		turnOf.value = nominator.data && nominator.data !== userId ? nominatorName ?? 'another member' : ''
		const [schedule, reel] = await Promise.all([
			supabase.rpc('ballot_defaults', { club_id: clubId }).single(),
			props.step === 'review' ? supabase.from('club_sessions').select('reel_number')
				.eq('club_id', clubId).order('reel_number', { ascending: false }).limit(1).maybeSingle() : null,
		])
		if (!current) return
		error.value = schedule.error?.message ?? reel?.error?.message ?? ''
		defaults.value = schedule.data
		reelNumber.value = (reel?.data?.reel_number ?? 0) + 1
	}
	loading.value = false
}, { immediate: true })
</script>
