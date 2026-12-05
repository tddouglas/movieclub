<template>
	<Teleport to="body">
		<div class="mc-toaster" aria-live="polite">
			<TransitionGroup name="mc-toast">
				<div
					v-for="item in toast.items.value"
					:key="item.id"
					role="status"
					class="mc-toast"
					:class="item.tone === 'danger' && 'mc-toast--danger'">
					<span
						v-if="item.tone !== 'neutral'"
						class="mc-toast__icon"
						:class="`mc-toast__icon--${item.tone}`">
						<MovieClubIcon
							:name="item.tone === 'going' ? 'check' : 'alert'"
							:size="20"/>
					</span>
					<span class="flex-1">{{ item.message }}</span>
					<button
						v-if="item.action"
						type="button"
						class="mc-toast__action"
						@click="onAction(item.id, item.action.onClick)">
						{{ item.action.label }}
					</button>
				</div>
			</TransitionGroup>
		</div>
	</Teleport>
</template>

<script setup lang="ts">
import MovieClubIcon from './MovieClubIcon.vue'
import { useToast } from '@/composables/useToast'

const toast = useToast()

function onAction(id: string, cb: () => void) {
	cb()
	toast.dismiss(id)
}
</script>
