<template>
	<div class="mx-auto w-full max-w-[640px] px-5 pb-12 pt-6 sm:px-8 sm:pt-10">
		<template v-if="user.profile">
			<header class="flex items-center gap-4">
				<MovieClubAvatar :member="avatar" :size="72"/>
				<div class="min-w-0">
					<h1 class="font-display text-[34px] font-semibold leading-none">{{ user.profile.display_name?.trim() || 'Your profile' }}</h1>
					<p v-if="user.user?.email" class="mt-1 truncate text-[13px] text-mc-muted">{{ user.user.email }}</p>
				</div>
			</header>

			<section aria-labelledby="profile-photo" class="mt-6">
				<h2 id="profile-photo" class="sr-only">Photo</h2>
				<input ref="fileInput" type="file" accept="image/*" class="hidden" data-testid="photo-file" @change="choose">
				<div class="flex flex-col gap-2 sm:flex-row sm:flex-wrap">
					<button type="button" class="mc-btn mc-btn--secondary mc-btn--44 w-full sm:w-auto" :disabled="!!photoBusy" @click="fileInput?.click()">
						<MovieClubIcon name="plus" :size="18"/>{{ photoBusy === 'upload' ? 'Uploading…' : 'Upload a photo' }}
					</button>
					<button type="button" class="mc-btn mc-btn--secondary mc-btn--44 w-full sm:w-auto" :disabled="!!photoBusy" @click="openLetterboxdSheet">
						<MovieClubIcon name="link" :size="18"/>{{ photoBusy === 'letterboxd' ? 'Saving…' : 'Use my Letterboxd photo' }}
					</button>
					<button v-if="hasPhoto" type="button" class="mc-btn mc-btn--ghost mc-btn--44 w-full sm:w-auto" :disabled="!!photoBusy" @click="remove">
						{{ photoBusy === 'remove' ? 'Removing…' : 'Remove photo' }}
					</button>
				</div>
				<p v-if="photoError && !sheetOpen" class="mc-error mt-3" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ photoError }}</p>
				<p v-else class="mt-3 text-meta text-mc-muted">JPEG, PNG or WebP, up to 10 MB. It’s cropped to a square.</p>
			</section>

			<form class="mt-8 space-y-4" novalidate @submit.prevent="save">
				<div>
					<label for="profile-name" class="mc-field-label">Display name</label>
					<input id="profile-name" v-model="name" class="mc-input" autocomplete="name" maxlength="60" required
						:aria-invalid="!!nameError" :aria-describedby="nameError ? 'profile-name-error' : undefined">
					<p v-if="nameError" id="profile-name-error" class="mc-error mt-2" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ nameError }}</p>
				</div>
				<div>
					<label for="profile-letterboxd" class="mc-field-label">Letterboxd username</label>
					<input id="profile-letterboxd" v-model="letterboxd" class="mc-input" autocapitalize="none" autocomplete="off" spellcheck="false"
						placeholder="davidehrlich" :aria-invalid="!!usernameError"
						:aria-describedby="usernameError ? 'profile-letterboxd-error' : 'profile-letterboxd-hint'">
					<p v-if="usernameError" id="profile-letterboxd-error" class="mc-error mt-2" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ usernameError }}</p>
					<p v-else id="profile-letterboxd-hint" class="mt-2 text-meta text-mc-muted">Paste your profile link if that’s easier.</p>
				</div>
				<p v-if="saveError" class="mc-error" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ saveError }}</p>
				<button type="submit" class="mc-btn mc-btn--primary w-full sm:w-auto" :disabled="saving || !dirty">
					{{ saving ? 'Saving…' : 'Save changes' }}
				</button>
			</form>

			<div class="mt-9 space-y-9">
				<LetterboxdSync :username="user.profile.letterboxd_username" :dirty="dirty"/>
				<WatchlistImport/>
			</div>

			<LetterboxdPhotoSheet :open="sheetOpen" :busy="photoBusy === 'letterboxd'" :error="photoError"
				@close="closeLetterboxdSheet" @submit="useLetterboxdAddress"/>
		</template>
		<template v-else-if="loadError">
			<p class="mc-error" role="alert"><MovieClubIcon name="alert" :size="16"/>{{ loadError }}</p>
			<button type="button" class="mc-btn mc-btn--secondary mt-4" @click="loadProfile">Try again</button>
		</template>
		<p v-else class="text-mc-muted" role="status">Loading your profile…</p>
	</div>
</template>

<script setup lang="ts">
import {computed, onMounted, ref, watch} from 'vue'
import MovieClubAvatar from '@/components/movieClubUI/MovieClubAvatar.vue'
import MovieClubIcon from '@/components/movieClubUI/MovieClubIcon.vue'
import LetterboxdPhotoSheet from '@/components/stats/LetterboxdPhotoSheet.vue'
import LetterboxdSync from '@/components/stats/LetterboxdSync.vue'
import WatchlistImport from '@/components/stats/WatchlistImport.vue'
import {tableError} from '@/composables/plainError'
import {useOwnAvatar, useProfilePhoto} from '@/composables/useProfilePhoto'
import {useToast} from '@/composables/useToast'
import {supabase} from '@/database/supabaseClient'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'

const user = useUserStore()
const club = useClubStore()
const toast = useToast()
const avatar = useOwnAvatar()
const {busy: photoBusy, error: photoError, upload, remove, fromLetterboxd, clearError: clearPhotoError} = useProfilePhoto()
const fileInput = ref<HTMLInputElement>()
const sheetOpen = ref(false)
const name = ref('')
const letterboxd = ref('')
const saving = ref(false)
const nameError = ref('')
const usernameError = ref('')
const saveError = ref('')
const loadError = ref('')

const hasPhoto = computed(() => !!user.profile?.headshot_url)
// A pasted profile link, an @handle or the bare username all end up as the bare username.
const username = computed(() => {
	const text = letterboxd.value.trim()
	if (!text) return {value: null, valid: true}
	const candidate = text.match(/letterboxd\.com\/([A-Za-z0-9_]+)/i)?.[1] ?? text.replace(/^@/, '')
	return /^[A-Za-z0-9_]{1,40}$/.test(candidate) ? {value: candidate, valid: true} : {value: null, valid: false}
})
const dirty = computed(() => !!user.profile && (
	name.value.trim() !== (user.profile.display_name ?? '').trim()
	|| !username.value.valid
	|| username.value.value !== user.profile.letterboxd_username
))

function fillForm() {
	name.value = user.profile?.display_name ?? ''
	letterboxd.value = user.profile?.letterboxd_username ?? ''
}

async function loadProfile() {
	loadError.value = ''
	try {
		await user.loadUserProfile()
	} catch (caught) {
		loadError.value = tableError(caught, 'Couldn’t load your profile. Try again.')
	}
}

async function choose(event: Event) {
	const input = event.target as HTMLInputElement
	const file = input.files?.[0]
	// Clearing the field lets the same file be chosen again.
	input.value = ''
	if (file) await upload(file)
}

function openLetterboxdSheet() {
	clearPhotoError()
	sheetOpen.value = true
}

function closeLetterboxdSheet() {
	sheetOpen.value = false
	clearPhotoError()
}

async function useLetterboxdAddress(address: string) {
	if (await fromLetterboxd(address)) sheetOpen.value = false
}

async function save() {
	const id = user.user?.id
	if (!id || saving.value) return
	nameError.value = ''
	usernameError.value = ''
	saveError.value = ''
	const displayName = name.value.trim()
	if (!displayName) {
		nameError.value = 'Add the name you want the club to see.'
		return
	}
	if (!username.value.valid) {
		usernameError.value = 'That doesn’t look like a Letterboxd username. Paste your profile link or the part after letterboxd.com/.'
		return
	}
	const parsed = username.value.value
	saving.value = true
	try {
		const {error} = await supabase.from('users').update({display_name: displayName, letterboxd_username: parsed}).eq('id', id)
		if (error) {
			saveError.value = tableError(error, 'Couldn’t save your profile. Try again.')
			return
		}
		// The nav and the club's member list read the name from these stores. The save is done either way.
		await Promise.allSettled([user.loadUserProfile(), club.refresh()])
		name.value = displayName
		letterboxd.value = parsed ?? ''
		toast.show('Profile saved.')
	} finally {
		saving.value = false
	}
}

// The form is filled once per signed-in profile, so edits aren't overwritten by later refreshes.
watch(() => user.profile?.id, fillForm, {immediate: true})
// An error describes the text it was raised for, so editing the field retires it.
watch(name, () => { nameError.value = '' })
watch(letterboxd, () => { usernameError.value = '' })
onMounted(() => {
	if (!user.profile) void loadProfile()
})
</script>
