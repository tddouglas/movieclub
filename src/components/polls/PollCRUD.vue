<template>
	<div class="mb-6">
		<div class="shadow px-6 rounded-lg">
			<form @submit.prevent="" class="space-y-4">
				<MovieClubInputTitle
					v-model="activePollQuestion"
					label="Poll Question"
					type="textarea"
					placeholder="Poll Question"
				/>
				<transition-group
					tag="div"
					enter-active-class="transition-all duration-500 ease-out"
					enter-from-class="opacity-0 -translate-y-5"
					enter-to-class="opacity-100 translate-y-0"
					leave-active-class="transition-all duration-500 ease-in"
					leave-from-class="opacity-100 translate-y-0"
					leave-to-class="opacity-0 -translate-y-5"
				>
					<div
						v-for="(element, index) in activePollOptions"
						:key="element.order"
					>
						<MovieClubInputs
							v-model="element.text"
							type="text"
							:label="`Option ${element.order + 1}`"
							:placeholder="`Enter option ${element.order + 1}`"
						/>
					</div>
				</transition-group>
				<div class="flex justify-center space-between pt-4">
					<div v-if="selectedPollId" class="flex flex-row gap-4">
						<MovieClubButton
							buttonText="Update Poll"
							:loading="pollLoading"
							@movieButtonClick="handleUpdate"
						/>
						<MovieClubButton
							v-if="selectedPollId"
							buttonText="Close Poll"
							:loading="pollLoading"
							@movieButtonClick="handleClose"
						/>
					</div>
					<div v-else>
						<MovieClubButton
							class="min-w-40"
							buttonText="Create Poll"
							:loading="pollLoading"
							@movieButtonClick="handleCreate"
						/>
					</div>
				</div>
			</form>

			<!-- Tie-breaker Modal -->
			<div
				v-if="showTieModal"
				class="fixed inset-0 bg-darkerMain bg-opacity-50 flex items-center justify-center"
			>
				<div class="bg-main p-6 rounded-lg shadow-lg mx-4 relative">
					<button
						@click="showTieModal = false"
						class="absolute top-3 right-3 text-main hover:text-gray-700"
					>
						✕
					</button>
					<h2 class="text-xl font-semibold mb-4 text-center">Tie Detected</h2>
					<p class="pb-4">Select the winning option:</p>
					<select
						v-model="chosenWinner"
						class="w-full p-3 bg-darkerMain text-white border border-gray-400 rounded-lg shadow-sm focus:outline-none focus:ring-2 focus:ring-gray-500 focus:border-gray-500 hover:bg-opacity-80 transition-all"
					>
						<option
							v-for="option in tiedOptions"
							:key="option.poll_option_id"
							:value="option.poll_option_id"
							class="text-black bg-white"
						>
							{{ option.text }} ({{ option.count }} votes)
						</option>
					</select>
				</div>
			</div>
		</div>
	</div>
</template>
<script setup lang="ts">
import { ref, onMounted, watch, PropType } from 'vue'
import type { PollOption, PollVoteCount } from '@/types/pollTypes'
import MovieClubInputs from '@/components/movieClubUI/MovieClubInput.vue'
import MovieClubButton from '@/components/movieClubUI/MovieClubButton.vue'
import MovieClubInputTitle from '@/components/movieClubUI/MovieClubInputTitle.vue'
import { createPoll } from '@/composables/usePollCreation'
import { updatePoll } from '@/composables/usePollUpdate'
import {
	fetchVoteCounts,
	finalizePollClose
} from '@/composables/usePollClosure'

const props = defineProps({
	selectedPollId: { type: String, required: true },
	question: { type: String, required: true },
	options: { type: Array as PropType<PollOption[]>, required: true }
})
const emits = defineEmits(['poll-updated'])

const activePollQuestion = ref<string>(props.question)
const activePollOptions = ref<PollOption[]>(
	JSON.parse(JSON.stringify(props.options))
)

const pollLoading = ref(false)
const showTieModal = ref(false)
const tiedOptions = ref<PollVoteCount[]>([])
const chosenWinner = ref<string | null>(null)

const handleCreate = async () => {
	pollLoading.value = true
	await createPoll(activePollQuestion.value, activePollOptions.value)
	emits('poll-updated')
	pollLoading.value = false
}

const handleUpdate = async () => {
	pollLoading.value = true
	if (!props.selectedPollId) throw new ReferenceError('No Selected Poll ID')

	const updated = await updatePoll(
		props.selectedPollId,
		activePollQuestion.value,
		props.question,
		activePollOptions.value,
		props.options
	)
	if (updated) {
		emits('poll-updated')
	} else {
		pollLoading.value = false
	}
}

const handleClose = async () => {
	if (!props.selectedPollId) throw new ReferenceError('No Selected Poll ID')

	const voteCounts = await fetchVoteCounts(props.selectedPollId)
	if (!voteCounts.length) {
		alert('No votes found for this poll.')
		return
	}

	const sorted = [...voteCounts].sort((a, b) => b.count - a.count)
	const maxVotes = sorted[0].count
	const winners = sorted.filter((v) => v.count === maxVotes)

	if (winners.length > 1) {
		showTieModal.value = true
		tiedOptions.value = winners

		try {
			const winningOptionId = await waitForWinnerSelection()
			const winner = voteCounts.find(
				(v) => v.poll_option_id === winningOptionId
			)!
			await finalizePollClose(props.selectedPollId, winner.text)
		} catch {
			// user cancelled
		}
		return
	}

	await finalizePollClose(props.selectedPollId, winners[0].text)
	emits('poll-updated')
}

function waitForWinnerSelection(): Promise<string> {
	return new Promise((resolve, reject) => {
		const stopWinner = watch(chosenWinner, (value) => {
			if (value) {
				stopWinner()
				showTieModal.value = false
				resolve(value)
			}
		})

		const stopModal = watch(showTieModal, (isVisible) => {
			if (!isVisible) {
				stopModal()
				stopWinner()
				reject(new Error('Cancelled'))
			}
		})
	})
}

const checkIfActivePollsFull = () => {
	const allFilled = activePollOptions.value.every(
		(o) => o.text && o.text.trim().length > 0
	)
	if (activePollOptions.value.length < 4 && allFilled) {
		activePollOptions.value.push({
			id: '',
			text: '',
			order: activePollOptions.value.length
		})
	}
}

// Expose a method so the parent can re-enable the button.
defineExpose({
	enableButton: (): void => {
		pollLoading.value = false
	}
})

// Add additional options to poll when pollOptions list changes
watch(
	() => activePollOptions.value.map((o) => o.text),
	(newValues, oldValues) => {
		newValues.forEach((newText, index) => {
			if (
				activePollOptions.value.length < 4 &&
				oldValues[index] === '' &&
				newText !== ''
			) {
				activePollOptions.value.push({
					id: '',
					text: '',
					order: activePollOptions.value.length
				})
			}
		})
		checkIfActivePollsFull()
	},
	{ deep: false }
)

watch(
	() => props.options,
	(newOptions) => {
		activePollOptions.value = JSON.parse(JSON.stringify(newOptions))
	}
)

onMounted(() => {
	checkIfActivePollsFull()
})
</script>

<style scoped>
.fixed {
	display: flex;
	align-items: center;
	justify-content: center;
}

button.absolute {
	font-size: 1.25rem;
	background: none;
	border: none;
	cursor: pointer;
}
</style>
