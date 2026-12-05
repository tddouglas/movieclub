<template>
	<button
		:class="['mc-btn', `mc-btn--${variant}`, size !== 48 && `mc-btn--${size}`]"
		:disabled="loading"
		@click="click">
		{{ props.buttonText }}
	</button>
</template>

<script setup lang="ts">
const props = withDefaults(defineProps<{
	buttonText?: string
	loading?: boolean
	variant?: 'primary' | 'secondary' | 'spotlight' | 'ghost' | 'danger'
	size?: 44 | 48 | 56
}>(), {
	loading: false,
	variant: 'primary',
	size: 48,
})

const emits = defineEmits(['movieButtonClick'])

const click = () => {
	emits('movieButtonClick')
}
</script>
