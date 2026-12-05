<template>
  <Analytics v-if="isProd" />
  <SpeedInsights v-if="isProd" />
  <div class="min-h-screen bg-main text-main">
    <template v-if="!appReady">
      <div class="flex items-center justify-center min-h-screen">
        <div class="w-12 h-12 rounded-full border-4 border-primary border-t-transparent animate-spin"></div>
      </div>
    </template>
    <template v-else>
      <NavBar v-if="userStore.isLoggedIn"/>
      <main :class="[userStore.isLoggedIn ? 'container mx-auto pt-20' : '']">
        <router-view></router-view>
      </main>
    </template>
  </div>
</template>

<script setup lang="ts">
import {ref, onMounted} from 'vue'
import NavBar from './components/navbar/NavBar.vue'
import {Analytics} from '@vercel/analytics/vue'
import {SpeedInsights} from '@vercel/speed-insights/vue'
import {useUserStore} from "@/stores/user"

const userStore = useUserStore()
const appReady = ref(false)
const isProd = import.meta.env.MODE === 'production'

onMounted(async () => {
  await userStore.loadUserSession()
  appReady.value = true
})
</script>