import {computed, ref} from 'vue'
import {FunctionsHttpError} from '@supabase/supabase-js'
import {supabase} from '@/database/supabaseClient'
import {isOffline, OFFLINE, rpcError, SIGNED_OUT} from '@/composables/plainError'
import {clearSignedUrlCache} from '@/composables/useSignedUrls'
import {useToast} from '@/composables/useToast'
import {useClubStore} from '@/stores/club'
import {useUserStore} from '@/stores/user'
import type {MemberVM} from '@/types/film'

const BUCKET = 'headshots'
const MAX_SOURCE_BYTES = 10 * 1024 * 1024
const SIDE = 512
const JPEG_QUALITY = 0.85
const GENERIC = 'Couldn’t update your photo. Try again.'

/** A failure whose sentence is written for the screen. Anything else shows the generic one. */
class PhotoError extends Error {}

type Busy = '' | 'upload' | 'remove' | 'letterboxd'

/** The signed-in member the way the avatar component wants them. */
export function useOwnAvatar() {
	const user = useUserStore()
	return computed<MemberVM>(() => ({
		id: user.profile?.id ?? '',
		name: user.profile?.display_name?.trim() || 'You',
		headshotUrl: user.profile?.headshot_url ?? null,
	}))
}

/** Centre-crops to a square and scales to 512 px. EXIF orientation is applied while decoding. */
async function squareJpeg(file: File): Promise<Blob> {
	let bitmap: ImageBitmap
	try {
		bitmap = await createImageBitmap(file, {imageOrientation: 'from-image'})
	} catch {
		throw new PhotoError('We couldn’t read that image. Try a different photo.')
	}
	try {
		const side = Math.min(bitmap.width, bitmap.height)
		const canvas = document.createElement('canvas')
		canvas.width = SIDE
		canvas.height = SIDE
		const context = canvas.getContext('2d')
		if (!context) throw new PhotoError('Your browser can’t resize photos. Try another browser.')
		// A transparent PNG would turn black as a JPEG. Lay the avatar's own fill under it.
		const fill = getComputedStyle(document.documentElement).getPropertyValue('--mc-surface-raised').trim()
		if (fill) {
			context.fillStyle = fill
			context.fillRect(0, 0, SIDE, SIDE)
		}
		context.imageSmoothingQuality = 'high'
		context.drawImage(bitmap, (bitmap.width - side) / 2, (bitmap.height - side) / 2, side, side, 0, 0, SIDE, SIDE)
		return await new Promise<Blob>((resolve, reject) => {
			canvas.toBlob(blob => blob ? resolve(blob) : reject(new PhotoError('We couldn’t prepare that photo. Try a different one.')), 'image/jpeg', JPEG_QUALITY)
		})
	} finally {
		bitmap.close()
	}
}

function uploadMessage(error: {message?: string, status?: number, statusCode?: string}): string {
	if (isOffline(error)) return OFFLINE
	switch (String(error.statusCode ?? error.status)) {
		case '401':
		case '403':
			return SIGNED_OUT
		case '413':
			return 'That photo is too big. Choose a smaller one.'
		case '415':
			return 'Use a JPEG, PNG or WebP photo.'
		default:
			return 'Couldn’t upload your photo. Try again.'
	}
}

/** Removes files through the Storage API, which deletes the file as well as its row. A leftover is only clutter, so failures stay quiet. */
async function removeFiles(paths: string[]) {
	if (!paths.length) return
	try {
		await supabase.storage.from(BUCKET).remove(paths)
	} catch {
		// The next change of photo sweeps the folder again.
	}
}

/** Uploading, replacing and removing the signed-in member's photo. */
export function useProfilePhoto() {
	const user = useUserStore()
	const club = useClubStore()
	const toast = useToast()
	const busy = ref<Busy>('')
	const error = ref('')

	/** Signed addresses are cached by stored path, so drop them and read the profile and members again. */
	async function refreshEverywhere(): Promise<boolean> {
		clearSignedUrlCache()
		const results = await Promise.allSettled([user.loadUserProfile(), club.refresh()])
		return results.every(({status}) => status === 'fulfilled')
	}

	async function run(kind: Exclude<Busy, ''>, work: (userId: string) => Promise<string>): Promise<boolean> {
		const userId = user.user?.id
		if (!userId || busy.value) return false
		busy.value = kind
		error.value = ''
		try {
			const message = await work(userId)
			const shown = await refreshEverywhere()
			toast.show(shown ? message : `${message} Reload the page if it doesn’t show up everywhere yet.`)
			return true
		} catch (caught) {
			error.value = caught instanceof PhotoError ? caught.message : GENERIC
			return false
		} finally {
			busy.value = ''
		}
	}

	/** Points the profile at an uploaded file, then clears out the member's earlier files. */
	async function attach(path: string) {
		const {data, error: rpcFailure} = await supabase.rpc('set_my_headshot', {object_path: path})
		if (rpcFailure) {
			await removeFiles([path])
			throw new PhotoError(rpcError(rpcFailure, GENERIC))
		}
		await removeFiles(data)
	}

	function upload(file: File) {
		return run('upload', async (userId) => {
			if (!file.type.startsWith('image/')) throw new PhotoError('That file isn’t an image. Choose a JPEG, PNG or WebP photo.')
			if (file.size > MAX_SOURCE_BYTES) throw new PhotoError('That photo is over 10 MB. Choose a smaller one.')
			const blob = await squareJpeg(file)
			const path = `${userId}/${Date.now()}.jpg`
			const {error: uploadFailure} = await supabase.storage.from(BUCKET).upload(path, blob, {contentType: 'image/jpeg', upsert: false})
			if (uploadFailure) throw new PhotoError(uploadMessage(uploadFailure))
			await attach(path)
			return 'Photo updated.'
		})
	}

	function remove() {
		return run('remove', async () => {
			const {data, error: rpcFailure} = await supabase.rpc('clear_my_headshot')
			if (rpcFailure) throw new PhotoError(rpcError(rpcFailure, 'Couldn’t remove your photo. Try again.'))
			await removeFiles(data)
			return 'Photo removed.'
		})
	}

	/** The function fetches the image address itself; only Letterboxd's image host is accepted there. */
	function fromLetterboxd(address: string) {
		return run('letterboxd', async () => {
			const {error: invokeFailure} = await supabase.functions.invoke('letterboxd-sync', {body: {action: 'photo', url: address.trim()}})
			if (invokeFailure instanceof FunctionsHttpError) {
				const detail = await invokeFailure.context.json().catch(() => null) as {error?: string} | null
				throw new PhotoError(detail?.error ?? GENERIC)
			}
			if (invokeFailure) throw new PhotoError(OFFLINE)
			return 'Photo updated.'
		})
	}

	function clearError() {
		error.value = ''
	}

	return {busy, error, upload, remove, fromLetterboxd, clearError}
}
