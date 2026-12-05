<template>
  <div class="p-6">
    <h1 class="text-3xl font-bold mb-6">Admin Dashboard</h1>
    <CardBox v-for="activePoll in activePolls">
      <PollCrud :selected-poll-id="activePoll.id" :question="activePoll.question"
                :options="activePoll.options" @poll-updated="handlePollUpdated(activePoll.id)"
                :ref="(el: Element | ComponentPublicInstance | null) => setPollRef(activePoll.id, el)"></PollCrud>
    </CardBox>

<!--    TODO: Add Poll Update Component-->
<!--    <CardBox>-->
<!--      <PollUpdate/>-->
<!--    </CardBox>-->
  </div>
</template>

<script lang="ts" setup>
import {ref, onMounted, computed, ComponentPublicInstance} from 'vue';
import {useUserStore} from "@/stores/user"
import router from "@/router"
import PollCrud from "@/components/polls/PollCRUD.vue";
import CardBox from "@/components/movieClubUI/CardBox.vue";
import type {Poll, PollCrudInstance} from "@/types/pollTypes"
import PollUpdate from "@/components/polls/PollUpdate.vue";
import {fetchActivePollsWithOptions} from "@/composables/usePolls"

const userStore = useUserStore()
const userProfile = computed(() => userStore.profile);

const activePolls = ref<Poll[]>([]);
const pollCrudRefs = ref<Record<string, PollCrudInstance | null>>({})

function setPollRef(id: string | null, el: Element | ComponentPublicInstance | null): void {
  if (id) {
    pollCrudRefs.value[id] = el as PollCrudInstance | null
  }
}

const loadActivePolls = async () => {
  activePolls.value = await fetchActivePollsWithOptions()
  if (activePolls.value.length === 0) {
    activePolls.value.push({id: '', question: "", options: [{id: "", text: "", order: 0}]})
  }
}

async function handlePollUpdated(pollId: string | null): Promise<void> {
  await loadActivePolls()

  if (pollId) {
    const childComponent = pollCrudRefs.value[pollId]
    if (childComponent && typeof childComponent.enableButton === 'function') {
      childComponent.enableButton()
    }
  }
}

onMounted(() => {
  if (!userProfile.value?.admin) {
    router.push('/');
  }
  loadActivePolls();
});
</script>