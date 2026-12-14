<template>
	<div class="mb-4">
		<label v-if="label" class="mc-field-label">{{ label }}</label>
		<textarea
			v-if="type === 'textarea'"
			v-model="inputValue"
			:placeholder="placeholder"
			class="mc-input"></textarea>
		<input
			v-else
			:type="type"
			v-model="inputValue"
			:placeholder="placeholder"
			class="mc-input"/>
	</div>
</template>

<script lang="ts" setup>
import {computed} from 'vue';

const props = defineProps<{
	modelValue: string;
	label?: string;
	type?: string;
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
