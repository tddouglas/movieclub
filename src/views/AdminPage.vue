<template>
	<div v-if="club.currentClub && club.isAdmin" class="px-5 py-8 md:px-8 md:py-14">
		<header class="border-b border-mc-border pb-8">
			<p class="mc-label mb-3">{{ club.currentClub.name }}</p>
			<h1 class="font-display text-display-m">Club admin</h1>
			<p class="mt-3 text-mc-muted">Set movie night, invite friends, and decide who picks next.</p>
		</header>
		<div class="grid gap-10 pt-8 lg:grid-cols-2 lg:gap-16">
			<div class="space-y-10">
				<section aria-labelledby="admin-settings">
					<h2 id="admin-settings" class="font-display text-title">Club settings</h2>
					<form class="mt-5 space-y-4" @submit.prevent="saveSettings">
						<ClubNightFields v-model="settings"/>
						<div>
							<label for="voting-hours" class="mc-field-label">Voting window (hours)</label>
							<input id="voting-hours" v-model.number="votingHours" class="mc-input" type="number" min="1" max="336" required>
						</div>
						<button type="submit" class="mc-btn mc-btn--primary" :disabled="busy">Save settings</button>
					</form>
				</section>
				<section aria-labelledby="admin-invite" class="border-t border-mc-border pt-7">
					<h2 id="admin-invite" class="font-display text-title">Invite link</h2>
					<p class="mt-2 text-body-s text-mc-muted">Anyone with this link can join. Regenerating it stops the old link from working.</p>
					<div class="mt-4 flex flex-wrap items-start gap-2 sm:flex-nowrap">
						<label for="invite-link" class="sr-only">Invite link</label>
						<input id="invite-link" :value="inviteLink" class="mc-input min-w-0" readonly>
						<button type="button" class="mc-btn mc-btn--secondary" :disabled="busy" @click="copyInvite"><MovieClubIcon name="link" :size="18"/> Copy link</button>
					</div>
					<button type="button" class="mc-btn mc-btn--ghost mc-btn--44 mt-2 -ml-3" :disabled="busy" @click="regenerate">Regenerate invite link</button>
				</section>
				<section aria-labelledby="admin-films" class="border-t border-mc-border pt-7">
					<h2 id="admin-films" class="font-display text-title">Past films</h2>
					<p class="mt-2 text-body-s text-mc-muted">Fill in missing film details and stills from TMDB.</p>
					<button type="button" class="mc-btn mc-btn--secondary mt-4" :disabled="busy" :aria-busy="matching" @click="matchFilms">{{ matching ? 'Matching films…' : 'Match past films with TMDB' }}</button>
				</section>
			</div>
			<div class="space-y-10">
				<section aria-labelledby="admin-rotation">
					<h2 id="admin-rotation" class="font-display text-title">Picking order</h2>
					<p class="mt-2 text-body-s text-mc-muted">Move members up or down, then save the rotation.</p>
					<ol class="mt-4 divide-y divide-mc-border border-y border-mc-border">
						<li v-for="(id, index) in order" :key="id" class="flex min-h-11 items-center gap-3">
							<span class="min-w-6 shrink-0 text-right text-meta tabular-nums text-mc-muted">{{ index + 1 }}</span>
							<span class="min-w-0 flex-1 break-words text-body-s">{{ members.get(id)?.name }}</span>
							<div class="flex shrink-0 items-center">
								<button type="button" class="mc-icon-btn disabled:opacity-40" :disabled="busy || index === 0"
									:aria-label="`Move ${members.get(id)?.name} up`" @click="move(index, -1, $event)"><MovieClubIcon name="chevron-down" :size="20" class="rotate-180"/></button>
								<button type="button" class="mc-icon-btn disabled:opacity-40" :disabled="busy || index === order.length - 1"
									:aria-label="`Move ${members.get(id)?.name} down`" @click="move(index, 1, $event)"><MovieClubIcon name="chevron-down" :size="20"/></button>
							</div>
						</li>
					</ol>
					<p class="sr-only" role="status">{{ moved }}</p>
					<div class="mt-4 flex flex-wrap gap-2">
						<button type="button" class="mc-btn mc-btn--secondary mc-btn--44" :disabled="busy || !orderChanged" @click="saveRotation">Save rotation</button>
						<button type="button" class="mc-btn mc-btn--ghost mc-btn--44" :disabled="busy || order.length < 2" @click="shuffle">Shuffle</button>
					</div>
				</section>
				<section aria-labelledby="admin-members" class="border-t border-mc-border pt-7">
					<h2 id="admin-members" class="font-display text-title">Members</h2>
					<ul class="mt-4 divide-y divide-mc-border border-y border-mc-border">
						<li v-for="member in members.values()" :key="`${club.currentClubId}:${member.id}`">
							<ClubMemberEditor :member="member" :busy="busy" @save="saveMember" @remove="removeId = $event"/>
						</li>
					</ul>
				</section>
				<section v-if="removed.length" aria-labelledby="admin-removed" class="border-t border-mc-border pt-7">
					<h2 id="admin-removed" class="font-display text-title">Removed members</h2>
					<p class="mt-2 text-body-s text-mc-muted">They can’t rejoin with the invite link. Add someone back to let them in again.</p>
					<ul class="mt-4 divide-y divide-mc-border border-y border-mc-border">
						<li v-for="member in removed" :key="`${club.currentClubId}:${member.id}`" class="flex min-h-14 items-center gap-3 py-1">
							<MovieClubAvatar :member="member"/>
							<span class="min-w-0 flex-1 break-words text-body-s font-semibold">{{ member.name }}</span>
							<button type="button" class="mc-btn mc-btn--secondary mc-btn--44" :disabled="busy" :aria-label="`Add ${member.name} back`" @click="addBack(member)">Add back</button>
						</li>
					</ul>
				</section>
			</div>
		</div>
		<MovieClubSheet :open="!!removing" :title="`Remove ${removing?.name ?? 'member'}?`" @close="!busy && (removeId = null)">
			<p class="text-body-s text-mc-muted">They’ll lose access to this club and can’t rejoin with the invite link until an admin adds them back. Their past votes and screenings stay in the club’s history.</p>
			<div class="mt-5 flex flex-wrap justify-end gap-2">
				<button type="button" class="mc-btn mc-btn--ghost" :disabled="busy" @click="removeId = null">Cancel</button>
				<button type="button" class="mc-btn mc-btn--danger" :disabled="busy" @click="confirmRemoval"><MovieClubIcon name="alert" :size="18"/> Remove member</button>
			</div>
		</MovieClubSheet>
	</div>
</template>

<script setup lang="ts">
import {computed, nextTick, ref, watch} from 'vue'
import {useRouter} from 'vue-router'
import {FunctionsHttpError} from '@supabase/supabase-js'
import ClubMemberEditor from '@/components/club/ClubMemberEditor.vue'
import ClubNightFields, {type ClubNightDraft} from '@/components/club/ClubNightFields.vue'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import MovieClubSheet from '@/components/movieClubUI/MovieClubSheet.vue'
import {getSignedUrls} from '@/composables/useSignedUrls'
import {useToast} from '@/composables/useToast'
import {supabase} from '@/database/supabaseClient'
import type {Database} from '@/database/supabaseTypes'
import {useClubStore} from '@/stores/club'
import type {MemberVM} from '@/types/film'

type RemovedMember = MemberVM & {title: string | null}

const club = useClubStore()
const toast = useToast()
const router = useRouter()
const settings = ref<ClubNightDraft>({name: '', screeningWeekday: null, screeningTime: '', location: '', timeZone: ''})
const votingHours = ref(48)
const busy = ref(false)
const matching = ref(false)
const removeId = ref<string | null>(null)
const removed = ref<RemovedMember[]>([])
const order = ref<string[]>([])
const moved = ref('')
const savedOrder = computed(() => club.members.map(({user_id}) => user_id))
const orderChanged = computed(() => savedOrder.value.some((id, i) => id !== order.value[i]))
const inviteLink = computed(() => club.currentClub ? `${location.origin}/join/${club.currentClub.invite_code}` : '')
const members = computed(() => new Map(club.members.map(({user_id, profile, role, club_title}) => [user_id, {
	id: user_id, name: profile?.display_name || 'Club member', headshotUrl: profile?.headshot_url, role, title: club_title,
}])))
const removing = computed(() => removeId.value ? members.value.get(removeId.value) : null)

watch([
	() => club.currentClubId, () => club.currentClub?.name, () => club.currentClub?.timezone,
	() => club.currentClub?.screening_weekday, () => club.currentClub?.screening_time,
	() => club.currentClub?.default_location, () => club.currentClub?.voting_hours,
], () => {
	const current = club.currentClub
	if (!current) return
	settings.value = {
		name: current.name, timeZone: current.timezone, screeningWeekday: current.screening_weekday,
		screeningTime: current.screening_time ?? '', location: current.default_location ?? '',
	}
	votingHours.value = current.voting_hours
}, {immediate: true})

watch([() => club.currentClubId, savedOrder], ([id, saved], [previousId, previous]) => {
	if (id !== previousId || saved.length !== previous?.length || saved.some((user, i) => user !== previous[i])) {
		order.value = [...saved]
		moved.value = ''
	}
	if (id !== previousId) removeId.value = null
}, {immediate: true})

// Removed members can't rejoin with the invite link, so they are listed here to be added back.
// club.refresh() bumps clubVersion, which reloads the list after a removal or an add-back.
watch([() => club.currentClubId, () => club.clubVersion], async ([id], [previousId], onCleanup) => {
	let current = true
	onCleanup(() => { current = false })
	if (id !== previousId) removed.value = []
	if (!id) return
	const {data, error} = await supabase.from('club_members')
		.select('user_id, club_title, profile:users!club_members_user_id_fkey(display_name, headshot_url)')
		.eq('club_id', id).not('removed_at', 'is', null).order('removed_at', {ascending: false})
	if (!current) return
	if (error) {
		toast.show(error.message, {tone: 'danger'})
		return
	}
	const signed = await getSignedUrls(data.flatMap(({profile}) => profile?.headshot_url ? [profile.headshot_url] : []))
	if (!current) return
	removed.value = data.map(({user_id, club_title, profile}) => ({
		id: user_id, name: profile?.display_name || 'Club member', title: club_title,
		headshotUrl: profile?.headshot_url ? signed.get(profile.headshot_url) ?? profile.headshot_url : null,
	}))
}, {immediate: true})

async function act(task: (clubId: string) => Promise<void>) {
	const id = club.currentClubId
	if (!id || busy.value || !club.isAdmin) return
	busy.value = true
	try {
		await task(id)
	} catch (err) {
		toast.show(err instanceof Error ? err.message : 'Couldn’t save the change.', {tone: 'danger'})
	} finally {
		busy.value = false
	}
}

function saveSettings() {
	return act(async (id) => {
		const draft = settings.value
		// PostgREST's generated scalar argument types omit null; SQL uses null to clear a schedule.
		const args = {
			club_id: id, name: draft.name, timezone: draft.timeZone, voting_hours: votingHours.value,
			screening_weekday: draft.screeningWeekday, screening_time: draft.screeningTime || null, default_location: draft.location,
		} as Database['public']['Functions']['update_club']['Args']
		const {error} = await supabase.rpc('update_club', args)
		if (error) throw new Error(error.message)
		await club.refresh()
		toast.show('Club settings saved.')
	})
}

async function copyInvite() {
	try {
		await navigator.clipboard.writeText(inviteLink.value)
		toast.show('Invite link copied.')
	} catch {
		toast.show('Couldn’t copy the link. Select and copy it from the field.', {tone: 'danger'})
	}
}

function regenerate() {
	return act(async (id) => {
		const {error} = await supabase.rpc('regenerate_invite_code', {club_id: id})
		if (error) throw new Error(error.message)
		await club.refresh()
		toast.show('New invite link ready.')
	})
}

async function move(index: number, direction: -1 | 1, event: MouseEvent) {
	const to = index + direction
	if (busy.value || to < 0 || to >= order.value.length) return
	const button = event.currentTarget
	const id = order.value[index]
	order.value[index] = order.value[to]
	order.value[to] = id
	moved.value = `${members.value.get(id)?.name} moved to position ${to + 1}.`
	if (event.detail === 0 && button instanceof HTMLButtonElement) {
		await nextTick()
		const target = button.disabled ? button.parentElement?.querySelector<HTMLButtonElement>('button:not(:disabled)') : button
		target?.focus()
	}
}

function shuffle() {
	return act(async (id) => {
		const {error} = await supabase.rpc('shuffle_rotation', {club_id: id})
		if (error) throw new Error(error.message)
		await club.refresh()
		order.value = [...savedOrder.value]
		toast.show('Rotation shuffled.')
	})
}

function saveRotation() {
	return act(async (id) => {
		const {error} = await supabase.rpc('set_rotation', {club_id: id, user_ids: order.value})
		if (error) throw new Error(error.message)
		await club.refresh()
		order.value = [...savedOrder.value]
		toast.show('Rotation saved.')
	})
}

function saveMember({id: userId, role, title}: {id: string; role: string; title: string}) {
	return act(async (id) => {
		const {error} = await supabase.rpc('update_member', {club_id: id, user_id: userId, role, active: true, club_title: title})
		if (error) throw new Error(error.message)
		await club.refresh()
		toast.show('Member updated.')
		if (!club.isAdmin) await router.replace({name: 'club'})
	})
}

function confirmRemoval() {
	const member = removing.value
	if (!member) return
	return act(async (id) => {
		const {error} = await supabase.rpc('update_member', {club_id: id, user_id: member.id, role: member.role, active: false, club_title: member.title ?? ''})
		if (error) throw new Error(error.message)
		removeId.value = null
		await club.refresh()
		toast.show(`${member.name} was removed from the club.`)
		if (club.currentClubId !== id || !club.isAdmin) await router.replace({name: 'club'})
	})
}

function addBack(member: RemovedMember) {
	return act(async (id) => {
		const {error} = await supabase.rpc('update_member', {club_id: id, user_id: member.id, role: 'member', active: true, club_title: member.title ?? ''})
		if (error) throw new Error(error.message)
		await club.refresh()
		toast.show(`${member.name} is back in the club.`)
	})
}

function matchFilms() {
	return act(async (id) => {
		matching.value = true
		try {
			const {data, error} = await supabase.functions.invoke<{matched: number; unmatched: string[]}>('tmdb', {
				body: {action: 'match_missing', club_id: id},
			})
			if (error instanceof FunctionsHttpError) {
				const detail = await error.context.json().catch(() => null) as {error?: string} | null
				throw new Error(detail?.error ?? error.message)
			}
			if (error || !data) throw new Error('Couldn’t reach the film lookup. Try again in a moment.')
			const missing = data.unmatched.length
			const matched = data.matched
			toast.show(matched || missing
				? `${matched} ${matched === 1 ? 'film' : 'films'} matched.${missing ? ` ${missing} still without a match.` : ''}`
				: 'All past films already have a TMDB match.')
		} finally {
			matching.value = false
		}
	})
}
</script>