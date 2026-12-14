import {computed, onScopeDispose, ref} from 'vue'
import {defineStore} from 'pinia'
import type {Session, User} from '@supabase/supabase-js'
import {supabase} from '@/database/supabaseClient'
import type {Tables} from '@/database/supabaseTypes'
import {getSignedUrl, clearSignedUrlCache} from '@/composables/useSignedUrls'

export const useUserStore = defineStore('user', () => {
	const authUser = ref<User | null>(null)
	const accessToken = ref('')
	const isLoggedIn = computed(() => !!authUser.value)
	const profile = ref<Tables<'users'> | null>(null)
	let sessionRequest: Promise<void> | undefined
	let profileRequest: Promise<void> | undefined
	let identity = 0

	function setSession(session: Session | null) {
		const changed = authUser.value?.id !== session?.user.id
		if (changed) {
			identity++
			profileRequest = undefined
			profile.value = null
			clearSignedUrlCache()
		}
		authUser.value = session?.user ?? null
		accessToken.value = session?.access_token ?? ''
		return changed
	}

	const {data: {subscription}} = supabase.auth.onAuthStateChange((_event, session) => {
		if (setSession(session) && session) {
			// Auth holds a lock while delivering this event; start profile queries afterward.
			setTimeout(() => {
				if (authUser.value?.id === session.user.id && !profile.value) void ensureProfile()
			}, 0)
		}
	})
	onScopeDispose(() => subscription.unsubscribe())

	function loadUserSession() {
		return sessionRequest ??= (async () => {
			const {data, error} = await supabase.auth.getSession()
			if (error) console.error('Could not load the user session:', error)
			else setSession(data.session)
			await ensureProfile()
		})()
	}

	function loadUserProfile() {
		const id = authUser.value?.id
		if (!id) return Promise.resolve()
		if (profileRequest) return profileRequest
		const atIdentity = identity
		const request = (async () => {
			const {data, error} = await supabase.from('users').select('*').eq('id', id).single()
			if (error) throw new Error(error.message)
			if (data.headshot_url) data.headshot_url = await getSignedUrl(data.headshot_url)
			if (atIdentity === identity) profile.value = data
		})().finally(() => {
			if (profileRequest === request) profileRequest = undefined
		})
		profileRequest = request
		return request
	}

	function ensureProfile() {
		if (!profile.value) return loadUserProfile().catch((error) => console.error('Could not load the user profile:', error))
	}

	async function createAccount(email: string, password: string, displayName: string, emailRedirectTo: string) {
		const response = await supabase.auth.signUp({
			email, password, options: {data: {display_name: displayName}, emailRedirectTo},
		})
		if (response.data.session) {
			setSession(response.data.session)
			await ensureProfile()
		}
		return response
	}

	async function loginEmail(email: string, password: string) {
		const {data, error} = await supabase.auth.signInWithPassword({email, password})
		if (error) throw error
		setSession(data.session)
		await ensureProfile()
		return data
	}

	async function sendOtp(phone: string) {
		const {error} = await supabase.auth.signInWithOtp({phone})
		if (error) throw error
	}

	async function verifySmsOtp(phone: string, otp: string) {
		const {data, error} = await supabase.auth.verifyOtp({phone, token: otp, type: 'sms'})
		if (error) throw error
		setSession(data.session)
		await ensureProfile()
		return data
	}

	async function logout() {
		const {error} = await supabase.auth.signOut()
		if (error) throw error
		setSession(null)
	}

	return {
		user: authUser, accessToken, isLoggedIn, profile, loadUserSession, loadUserProfile,
		createAccount, loginEmail, sendOtp, verifySmsOtp, logout,
	}
})
