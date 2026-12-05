<template>
	<div class="px-4">
		<h1 class="text-2xl font-bold text-center">Live Vote</h1>
		<div v-if="polls && polls.length" class="mt-4 space-y-4">
			<div v-for="poll in polls" :key="poll.id">
				<CardBox>
					<Poll :poll="poll"/>
					<PollLiveVotes :poll_id="poll.id"/>
				</CardBox>
			</div>
		</div>
		<p v-else class="text-center text-gray-500">No active polls</p>
	</div>
</template>


<script setup lang="ts">
import {ref, onMounted} from "vue";
import Poll from "@/components/polls/Poll.vue"
import type {Tables} from "@/database/supabaseTypes.ts"
import PollLiveVotes from "@/components/polls/PollLiveVotes.vue";
import CardBox from "@/components/movieClubUI/CardBox.vue";
import {fetchActivePolls} from "@/composables/usePolls"

type PollType = Tables<"polls">

const polls = ref<PollType[] | null>([])

onMounted(async () => {
	polls.value = await fetchActivePolls()
})
</script>

