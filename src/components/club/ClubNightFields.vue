<template>
	<div class="space-y-4">
		<div>
			<label for="club-name" class="mc-field-label">Club name</label>
			<input id="club-name" v-model.trim="settings.name" class="mc-input" required>
		</div>
		<div class="grid grid-cols-2 gap-3">
			<div>
				<label for="club-night" class="mc-field-label">Night of the week</label>
				<select id="club-night" v-model="settings.screeningWeekday" class="mc-input">
					<option :value="null">No fixed night</option>
					<option v-for="(day, index) in days" :key="day" :value="index">{{ day }}</option>
				</select>
			</div>
			<div>
				<label for="club-time" class="mc-field-label">Time</label>
				<input id="club-time" v-model="settings.screeningTime" class="mc-input" type="time">
			</div>
		</div>
		<div>
			<label for="club-location" class="mc-field-label">Place</label>
			<input id="club-location" v-model.trim="settings.location" class="mc-input" placeholder="Maya’s place">
		</div>
		<div>
			<label for="club-timezone" class="mc-field-label">Time zone</label>
			<input id="club-timezone" v-model.trim="settings.timeZone" class="mc-input" aria-describedby="club-timezone-hint" required>
			<p id="club-timezone-hint" class="mt-2 text-meta text-mc-muted">Use a time zone like America/New_York.</p>
		</div>
	</div>
</template>

<script lang="ts">
export interface ClubNightDraft {
	name: string
	screeningWeekday: number | null
	screeningTime: string
	location: string
	timeZone: string
}
</script>

<script setup lang="ts">
const settings = defineModel<ClubNightDraft>({required: true})
const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
</script>
