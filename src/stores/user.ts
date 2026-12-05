import {ref} from "vue"
import {defineStore} from "pinia"
import {supabase} from "@/database/supabaseClient"
import {getSignedUrl, clearSignedUrlCache} from "@/composables/useSignedUrls"

export const useUserStore = defineStore("user", () => {
	const authUser = ref()
	const accessToken = ref("")
	const isLoggedIn = ref(false)
	const profile = ref()

	supabase.auth.onAuthStateChange((event, session) => {
		authUser.value = session ? session.user : null
		accessToken.value = session ? session.access_token : ""
		isLoggedIn.value = !!authUser.value

		if (authUser.value) {
			loadUserProfile()
		} else {
			profile.value = null
		}
	})

	// Function to load session on app start
	const loadUserSession = async () => {
		const {data, error} = await supabase.auth.getSession()
		if (error) {
			console.error("Error getting session:", error)
			return
		}
		if (data.session) {
			authUser.value = data.session.user
			accessToken.value = data.session.access_token
			isLoggedIn.value = !!authUser.value
			await loadUserProfile()
		}
	}

	// Function to load the full user profile from the 'users' table using the user's id
	async function loadUserProfile() {
		if (authUser.value && authUser.value.id) {
			const {data, error} = await supabase
				.from('users')
				.select('*')
				.eq('id', authUser.value.id)
				.single()
			if (error) {
				console.error("Error loading user profile:", error)
				return
			}
			if (data.headshot_url) {
				data.headshot_url = await getSignedUrl(data.headshot_url)
			}
			profile.value = data
		}
	}

	async function createAccount(
		email: string,
		password: string,
		displayName?: string
	) {
		return await supabase.auth.signUp({
			email,
			password
		})
	}

	async function loginEmail(email: string, password: string) {
		const {data, error} = await supabase.auth.signInWithPassword({email, password})
		if (error) throw error
		await loadUserProfile()
		return data
	}

	async function sendOtp(phone: string) {
		const {error} = await supabase.auth.signInWithOtp({phone})
		if (error) throw error
	}

	async function verifySmsOtp(phone: string, otp: string) {
		const {data, error} = await supabase.auth.verifyOtp({phone, token: otp, type: 'sms'})
		if (error) throw error
		await loadUserProfile()
		return data
	}

	async function logout() {
		authUser.value = null
		accessToken.value = ""
		profile.value = null
		clearSignedUrlCache()
		return await supabase.auth.signOut()
	}

	return {
		user: authUser,
		accessToken,
		isLoggedIn,
		profile,
		loadUserSession,
		createAccount,
		loginEmail,
		sendOtp,
		verifySmsOtp,
		logout
	}
})
