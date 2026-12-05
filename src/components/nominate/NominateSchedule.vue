<template>
	<dl class="mt-[18px] text-body-s">
		<div class="schedule-row">
			<dt>Ballot opens</dt>
			<dd>When you send it</dd>
		</div>
		<div class="schedule-row schedule-row--editable">
			<dt>
				<button type="button" class="flex min-h-11 items-center gap-1.5 rounded-control underline decoration-mc-border-strong underline-offset-4 hover:text-mc-text"
					aria-label="Edit schedule" title="Edit schedule" @click="edit">
					<MovieClubIcon name="calendar" :size="15"/>
					Voting closes
				</button>
			</dt>
			<dd>{{ clubDateTimeLabel(closes, settings.timezone) }}</dd>
		</div>
		<div class="schedule-row">
			<dt>Screening</dt>
			<dd>
				{{ screening ? clubDateTimeLabel(screening, settings.timezone, true) : 'Not set' }}
				<span v-if="location" class="block text-meta text-mc-muted">{{ location }}</span>
			</dd>
		</div>
	</dl>

	<MovieClubSheet :open="open" title="Edit schedule" @close="open = false">
		<form class="space-y-4" @submit.prevent="save">
			<p class="text-body-s text-mc-muted">Times are in {{ settings.timezone }}. Leave a field blank to use the club default.</p>
			<div>
				<label class="mc-field-label" for="nominate-closes">Voting closes</label>
				<input id="nominate-closes" v-model="closeInput" type="datetime-local" class="mc-input" aria-describedby="nominate-default-closes"/>
				<p id="nominate-default-closes" class="mt-1 text-meta text-mc-muted">Default: {{ clubDateTimeLabel(defaults.closes_at, settings.timezone) }}</p>
			</div>
			<div>
				<label class="mc-field-label" for="nominate-screening">Screening</label>
				<input id="nominate-screening" v-model="screeningInput" type="datetime-local" class="mc-input" aria-describedby="nominate-default-screening"/>
				<p id="nominate-default-screening" class="mt-1 text-meta text-mc-muted">Default: next club night after voting closes.</p>
			</div>
			<div>
				<label class="mc-field-label" for="nominate-location">Location</label>
				<input id="nominate-location" v-model="locationInput" class="mc-input" :placeholder="defaults.location ?? 'No default location'"/>
			</div>
			<p v-if="error" class="mc-error" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ error }}</p>
			<button type="submit" class="mc-btn mc-btn--primary w-full">Save schedule</button>
		</form>
	</MovieClubSheet>
</template>

<script setup lang="ts">
import { computed, ref } from 'vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import MovieClubSheet from '@/components/movieClubUI/MovieClubSheet.vue'
import type { Tables } from '@/database/supabaseTypes'
import { useNominateStore } from '@/stores/nominate'
import { clubDateTimeLabel, clubInputToIso, clubInputValue, nextClubScreening, type ScheduleDefaults } from './nomination'

const props = defineProps<{ defaults: ScheduleDefaults; settings: Tables<'clubs'> }>()
const nominate = useNominateStore()
const open = ref(false)
const closeInput = ref('')
const screeningInput = ref('')
const locationInput = ref('')
const error = ref('')
const closes = computed(() => nominate.draft.closesAt ?? props.defaults.closes_at)
const screening = computed(() => nominate.draft.screeningAt ?? (nominate.draft.closesAt
	? nextClubScreening(closes.value, props.settings) : props.defaults.screening_at))
const location = computed(() => nominate.draft.location ?? props.defaults.location)

function edit() {
	closeInput.value = clubInputValue(nominate.draft.closesAt, props.settings.timezone)
	screeningInput.value = clubInputValue(nominate.draft.screeningAt, props.settings.timezone)
	locationInput.value = nominate.draft.location ?? ''
	error.value = ''
	open.value = true
}

function save() {
	const timeZone = props.settings.timezone
	const closesAt = closeInput.value ? clubInputToIso(closeInput.value, timeZone) : null
	const screeningAt = screeningInput.value ? clubInputToIso(screeningInput.value, timeZone) : null
	if ((closeInput.value && !closesAt) || (screeningInput.value && !screeningAt)) {
		error.value = 'That time doesn’t occur in your club’s time zone. Choose another time.'
	} else if (closesAt && Date.parse(closesAt) <= Date.now()) {
		error.value = 'Voting has to close in the future.'
	} else if (screeningAt && Date.parse(screeningAt) < Date.parse(closesAt ?? props.defaults.closes_at)) {
		error.value = 'The screening has to be after voting closes.'
	} else {
		nominate.draft = { ...nominate.draft, closesAt, screeningAt, location: locationInput.value.trim() || null }
		open.value = false
	}
}
</script>

<style scoped>
.schedule-row {
	display: flex;
	min-height: 42px;
	align-items: baseline;
	justify-content: space-between;
	gap: 12px;
	padding: 10px 0;
	border-top: 1px solid var(--mc-border);
}

.schedule-row--editable { align-items: center; padding-block: 0; }

.schedule-row dt { color: var(--mc-text-muted); }
.schedule-row dd { text-align: right; }
</style>
