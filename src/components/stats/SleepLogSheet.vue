<template>
	<MovieClubSheet :open="open" title="Log a nap" @close="emit('close')">
		<p class="mb-5 text-body-s text-mc-muted">Who fell asleep, and what were you watching?</p>
		<form class="space-y-4" @submit.prevent="save">
			<div>
				<label for="nap-reel" class="mc-field-label">Reel</label>
				<select id="nap-reel" v-model="sessionId" class="mc-input" :disabled="loading || saving || !reels.length" required>
					<option v-if="!reels.length" value="">{{ loading ? 'Loading reels…' : 'No past reels yet' }}</option>
					<option v-for="reel in reels" :key="reel.id" :value="reel.id">
						Reel {{ reel.reel_number }}, {{ reel.movie?.title ?? 'film not recorded' }}
					</option>
				</select>
			</div>
			<div>
				<label for="nap-member" class="mc-field-label">Who fell asleep?</label>
				<select id="nap-member" v-model="memberId" class="mc-input" :disabled="saving" required>
					<option v-for="member in members" :key="member.id" :value="member.id">{{ member.name }}</option>
				</select>
			</div>
			<p v-if="error" class="mc-error" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
			<button type="submit" class="mc-btn mc-btn--primary w-full" :disabled="loading || saving || !sessionId || !memberId">
				{{ saving ? 'Saving…' : 'Log nap' }}
			</button>
		</form>
	</MovieClubSheet>
</template>

<script setup lang="ts">
import {ref, watch} from 'vue'
import {supabase} from '@/database/supabaseClient'
import {useUserStore} from '@/stores/user'
import {useToast} from '@/composables/useToast'
import {tableError} from '@/composables/plainError'
import MovieClubSheet from '@/components/movieClubUI/MovieClubSheet.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'

const props = defineProps<{
	open: boolean
	clubId: string
	subjectId: string
	members: {id: string, name: string}[]
}>()
const emit = defineEmits<{close: [], saved: [userId: string]}>()
const user = useUserStore()
const toast = useToast()
const reels = ref<{id: string, reel_number: number, movie: {title: string} | null}[]>([])
const sessionId = ref('')
const memberId = ref('')
const loading = ref(false)
const saving = ref(false)
const error = ref('')
let request = 0

watch([() => props.open, () => props.clubId], async ([open, clubId]) => {
	const current = ++request
	if (!open || !clubId) return
	memberId.value = props.members.some(member => member.id === props.subjectId) ? props.subjectId : props.members[0]?.id ?? ''
	sessionId.value = ''
	reels.value = []
	error.value = ''
	loading.value = true
	const now = new Date()
	const {data, error: queryError} = await supabase.from('club_sessions')
		.select('id, reel_number, movie:movies!fk_club_sessions_movie(title)')
		.eq('club_id', clubId)
		.or(`screening_at.lte.${now.toISOString()},and(screening_at.is.null,date.lte.${now.toISOString().slice(0, 10)})`)
		.order('reel_number', {ascending: false}).limit(50)
	if (current !== request) return
	loading.value = false
	if (queryError) {
		error.value = tableError(queryError, 'Couldn’t load the reels. Close this and try again.')
		return
	}
	reels.value = data
	sessionId.value = data[0]?.id ?? ''
}, {immediate: true})

async function save() {
	if (saving.value || !sessionId.value || !memberId.value) return
	if (!user.user?.id) {
		error.value = 'Sign in first.'
		return
	}
	saving.value = true
	error.value = ''
	const {error: insertError} = await supabase.from('sleep_log').insert({
		session_id: sessionId.value, user_id: memberId.value, logged_by: user.user.id,
	})
	saving.value = false
	if (insertError) {
		error.value = tableError(insertError, 'Couldn’t log that nap. Try again.', {
			'23505': 'That nap is already on the log.',
			'42501': 'You can’t log naps in this club right now. You may have been signed out or taken out of the club.',
		})
		return
	}
	const name = props.members.find(member => member.id === memberId.value)?.name
	// A name like "Tyler B." already ends the sentence.
	toast.show(name ? `Nap logged for ${name}${name.endsWith('.') ? '' : '.'}` : 'Nap logged.')
	emit('saved', memberId.value)
	emit('close')
}
</script>
