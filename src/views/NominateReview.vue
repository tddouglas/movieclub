<template>
	<NominateGate step="review" v-slot="{ defaults, reelNumber, turnOf }">
		<section class="mx-auto w-full max-w-[640px] px-5 pb-5">
			<NominateHeader back="/nominate/pick" back-label="Back to pick films" title="Your ballot" :count="picks.length"/>
			<h2 class="mt-2 font-display text-title font-semibold">Reel {{ reelNumber }}, <em class="font-medium">{{ picks.length >= 2 ? 'ready to go.' : 'not quite ready.' }}</em></h2>
			<p class="mt-2 text-body-s text-mc-muted">
				<template v-if="others">Goes to {{ others === 1 ? 'the other member' : `the other ${countWord(others)} members` }} of {{ clubs.currentClub?.name }}.</template>
				<template v-else>The ballot opens in {{ clubs.currentClub?.name }} when you send it.</template>
			</p>
			<ol v-if="picks.length" class="mt-2" aria-label="Pick order">
				<li v-for="(pick, index) in picks" :key="pick.id" class="-ml-2 flex min-h-[70px] items-center gap-1.5 border-b border-mc-border py-1.5 sm:gap-2"
					:class="target === pick.id && dragging !== pick.id && 'border-mc-spotlight'" @dragover="dragOver($event, pick.id)" @drop.prevent="dropAt(index)">
					<button type="button" class="mc-icon-btn cursor-grab text-mc-muted active:cursor-grabbing" :draggable="!sending && picks.length > 1" :disabled="sending"
						:aria-label="`Reorder ${pick.title}`" title="Drag or use the arrow keys to reorder" @dragstart="startDrag($event, pick.id)" @dragend="endDrag"
						@keydown.up.prevent="moveWithGrip($event, pick.id, index - 1)" @keydown.down.prevent="moveWithGrip($event, pick.id, index + 1)">
						<MovieClubIcon name="grip" :size="20"/>
					</button>
					<NominateThumb :film="draftFilm(pick)" class="h-10 w-[72px] shrink-0"/>
					<div class="min-w-0 flex-1 pl-0.5">
						<p class="break-words font-display text-film-title font-semibold">{{ pick.title }}</p>
						<p class="mt-0.5 text-meta text-mc-muted">
							{{ pick.director }}<template v-if="pick.director && pick.runtime_minutes">, </template><span v-if="pick.runtime_minutes" class="whitespace-nowrap">{{ runtimeLabel(pick.runtime_minutes) }}</span>
						</p>
					</div>
					<div v-if="picks.length > 1" class="flex w-11 shrink-0 flex-col sm:w-auto sm:flex-row">
						<button type="button" class="mc-icon-btn text-mc-muted disabled:text-mc-disabled" :aria-label="`Move ${pick.title} up`"
							:disabled="sending || index === 0" @click="move(pick.id, index - 1)"><MovieClubIcon name="chevron-down" :size="18" class="rotate-180"/></button>
						<button type="button" class="mc-icon-btn text-mc-muted disabled:text-mc-disabled" :aria-label="`Move ${pick.title} down`"
							:disabled="sending || index === picks.length - 1" @click="move(pick.id, index + 1)"><MovieClubIcon name="chevron-down" :size="18"/></button>
					</div>
					<button type="button" class="mc-icon-btn text-mc-muted" :aria-label="`Remove ${pick.title}`" :disabled="sending" @click="nominate.remove(pick.id)">
						<MovieClubIcon name="close" :size="22"/>
					</button>
				</li>
			</ol>
			<p class="sr-only" role="status">{{ reorderStatus }}</p>
			<p v-if="picks.length < 2" class="mt-4 text-body-s text-mc-muted">Pick at least two films so the club has a choice.</p>
			<RouterLink v-if="picks.length < 2" to="/nominate/pick" class="mc-btn mc-btn--secondary mc-btn--44 mt-3">Pick films</RouterLink>
			<div class="mt-[18px]">
				<label for="nominate-note" class="mc-field-label">{{ turnOf ? `Anything to say about ${turnOf}’s picks?` : 'Anything to say about your picks?' }}</label>
				<textarea id="nominate-note" v-model="nominate.draft.note" class="mc-input" maxlength="500" rows="3" :disabled="sending"/>
			</div>
			<p v-if="defaults && clubs.currentClub" class="mt-3 flex items-center gap-2 text-meta text-mc-muted">
				<MovieClubIcon name="eye-off" :size="16"/>
				<span>Nobody sees the votes until {{ clubDateTimeLabel(nominate.draft.closesAt ?? defaults.closes_at, clubs.currentClub.timezone) }}.</span>
			</p>
			<p v-if="turnOf" class="mt-4 text-body-s text-mc-spotlight">You’re sending {{ turnOf }}’s picks this week.</p>
			<p v-if="error" class="mc-error mt-4" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
			<button type="button" class="mc-btn mc-btn--primary mc-btn--56 mt-5 w-full" :disabled="sending || picks.length < 2" @click="send(defaults)">
				<span class="min-w-0 truncate">{{ sending ? 'Sending…' : turnOf ? `Send ${turnOf}’s picks` : 'Send to the club' }}</span>
			</button>
		</section>
	</NominateGate>
</template>

<script setup lang="ts">
import { computed, nextTick, ref } from 'vue'
import { useRouter } from 'vue-router'
import { supabase } from '@/database/supabaseClient'
import { useClubStore } from '@/stores/club'
import { useNominateStore } from '@/stores/nominate'
import { useUserStore } from '@/stores/user'
import { useToast } from '@/composables/useToast'
import { useTmdb } from '@/composables/useTmdb'
import NominateGate from '@/components/nominate/NominateGate.vue'
import NominateHeader from '@/components/nominate/NominateHeader.vue'
import NominateThumb from '@/components/nominate/NominateThumb.vue'
import { clubDateTimeLabel, countWord, draftFilm, runtimeLabel, type ScheduleDefaults } from '@/components/nominate/nomination'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'

const router = useRouter()
const clubs = useClubStore()
const nominate = useNominateStore()
const user = useUserStore()
const { ensureMovie } = useTmdb()
const toast = useToast()
const picks = computed(() => nominate.draft.picks)
const others = computed(() => Math.max(0, clubs.members.length - 1))
const sending = ref(false)
const error = ref('')
const dragging = ref<string | null>(null)
const target = ref<string | null>(null)
const reorderStatus = ref('')

function move(id: string, index: number) {
	const pick = picks.value.find(pick => pick.id === id)
	if (!pick || sending.value || index < 0 || index >= picks.value.length) return
	nominate.move(id, index)
	reorderStatus.value = `${pick.title} is pick ${index + 1} of ${picks.value.length}.`
}

async function moveWithGrip(event: KeyboardEvent, id: string, index: number) {
	const grip = event.currentTarget as HTMLButtonElement
	move(id, index)
	await nextTick()
	grip.focus({ preventScroll: true })
}

function startDrag(event: DragEvent, id: string) {
	if (!event.dataTransfer || sending.value) return
	event.dataTransfer.effectAllowed = 'move'
	event.dataTransfer.setData('text/plain', id)
	dragging.value = id
}

function dragOver(event: DragEvent, id: string) {
	if (!dragging.value) return
	event.preventDefault()
	if (event.dataTransfer) event.dataTransfer.dropEffect = 'move'
	target.value = id
}

function dropAt(index: number) {
	if (dragging.value) move(dragging.value, index)
	endDrag()
}

function endDrag() {
	dragging.value = target.value = null
}

async function send(defaults: ScheduleDefaults | null) {
	const key = nominate.draftKey
	const clubId = clubs.currentClubId
	const clubName = clubs.currentClub?.name
	if (!key || !clubId || sending.value || picks.value.length < 2) return
	const { picks: selected, note, closesAt, screeningAt, location } = nominate.draft
	// Hold the server to the close time this screen showed, unless that moment has already passed.
	const promisedClose = closesAt ?? (defaults && Date.parse(defaults.closes_at) > Date.now() ? defaults.closes_at : null)
	sending.value = true
	error.value = ''
	try {
		const movieIds = await Promise.all(selected.map(async movie => movie.tmdb_id == null ? movie.id : (await ensureMovie(movie.tmdb_id)).id))
		if (nominate.draftKey !== key) return
		const { data: ballot, error: sendError } = await supabase.rpc('send_ballot', {
			club_id: clubId,
			movie_ids: movieIds,
			note: note.trim() || undefined,
			closes_at: promisedClose ?? undefined,
			screening_at: screeningAt ?? undefined,
			location: location ?? undefined,
		})
		if (sendError) {
			error.value = sendError.message
			return
		}
		nominate.clear(key)
		// An admin out of turn sends the current nominator's ballot: name who the server recorded.
		const nominatorId = ballot?.nominator_id
		const nominator = nominatorId && nominatorId !== user.user?.id
			? clubs.members.find(member => member.user_id === nominatorId)?.profile?.display_name : undefined
		const where = clubName ? ` in ${clubName}` : ''
		toast.show(nominator ? `${nominator}’s ballot is open${where}.` : `Ballot open${where}.`)
		if (nominate.draftKey === key) await router.push('/ballot')
	} catch (cause) {
		error.value = cause instanceof Error ? cause.message : 'Could not send the ballot.'
	} finally {
		sending.value = false
	}
}
</script>
