<template>
	<section class="mt-8 border-t border-mc-border pt-5" aria-labelledby="dev-login-heading">
		<h2 id="dev-login-heading" class="text-meta text-mc-muted">Log in as…</h2>
		<div class="mt-3 grid grid-cols-2 gap-2">
			<button v-for="account in accounts" :key="account.handle" type="button"
				class="mc-btn mc-btn--secondary mc-btn--44 justify-start" :disabled="disabled"
				@click="pick(account.handle)">
				{{ account.label }}
			</button>
		</div>
	</section>
</template>

<script setup lang="ts">
// Dev-only seed accounts (supabase/seed.sql). Imported from LoginView under import.meta.env.DEV only.
defineProps<{ disabled?: boolean }>()
const emit = defineEmits<{ pick: [email: string, password: string] }>()

const accounts = [
	{handle: 'tyler', label: 'Tyler (admin)'},
	{handle: 'maya', label: 'Maya'},
	{handle: 'sam', label: 'Sam'},
	{handle: 'jules', label: 'Jules'},
	{handle: 'ana', label: 'Ana'},
	{handle: 'ben', label: 'Ben'},
	{handle: 'cleo', label: 'Cleo'},
	{handle: 'dev', label: 'Dev'},
	{handle: 'eli', label: 'Eli'},
	{handle: 'fran', label: 'Fran'},
	{handle: 'gus', label: 'Gus'},
	{handle: 'newbie', label: 'Newbie (no club)'},
]

function pick(handle: string) {
	emit('pick', `${handle}@local.test`, 'movieclub')
}
</script>
