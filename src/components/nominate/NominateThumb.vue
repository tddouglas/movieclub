<template>
	<div aria-hidden="true" class="overflow-hidden rounded-frame bg-mc-letterbox">
		<div v-if="film.backdropPath && !failed" class="mc-grain h-full w-full">
			<img :src="imageUrl(film.backdropPath, 'w300')" alt="" class="h-full w-full object-cover" loading="lazy" @error="failed = true"/>
		</div>
		<TypeCard v-else :film="film" compact class="!h-full !w-full"/>
	</div>
</template>

<script setup lang="ts">
import { ref, watch } from 'vue'
import TypeCard from '@/components/film/TypeCard.vue'
import { imageUrl } from '@/composables/useTmdb'
import type { FilmVM } from '@/types/film'

const props = defineProps<{ film: FilmVM }>()
const failed = ref(false)
watch(() => props.film.backdropPath, () => { failed.value = false })
</script>
