<template>
	<div class="mb-4 flex justify-center">
		<div class="relative w-2/3">
			<input
				v-model="inputValue"
				:placeholder="placeholder"
				class="w-full min-h-16 bg-transparent text-center font-display text-[32px] font-semibold leading-tight text-mc-text placeholder:text-mc-muted border-0 border-b border-mc-border-strong focus:border-mc-spotlight outline-none"/>
		</div>
	</div>
</template>

<script lang="ts" setup>
import {computed} from 'vue';

const props = defineProps<{
	modelValue: string;
	placeholder?: string;
}>();

const emits = defineEmits<{
	(e: 'update:modelValue', value: string): void;
}>();

const inputValue = computed({
	get: () => props.modelValue,
	set: (value: string) => emits('update:modelValue', value)
});
</script>
