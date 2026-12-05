// A member's Letterboxd photo. Letterboxd's profile pages sit behind a bot challenge, so
// nothing here reads a profile: the member copies the address of their photo from their
// profile and pastes it, and the only thing this fetches is that image, from Letterboxd's
// image host.

/** The one host Letterboxd serves member photos from, and the folder avatars live in. */
const PHOTO_HOST = 'a.ltrbxd.com'
const PHOTO_PATH = '/resized/avatar/'
const ADDRESS_LIMIT = 2048
const PHOTO_LIMIT = 5 * 1024 * 1024
const TOO_BIG = 'That photo is too big. Letterboxd photos are well under 5 MB.'
const MAX_REDIRECTS = 3
// Letterboxd resizes on request to a fixed set of squares (80, 220 and 1000 px work; other
// sizes are refused). The file name carries the size: ...-0-220-0-220-crop.jpg
const SIZE = /-0-(\d+)-0-\1-crop(?=\.\w+$)/
const BIGGEST = '-0-1000-0-1000-crop'

export type PhotoType = 'image/jpeg' | 'image/png' | 'image/webp'

export const photoExtension: Record<PhotoType, string> = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' }

export class PhotoError extends Error {
	constructor(message: string, readonly status: number) {
		super(message)
	}
}

type Fetcher = (input: URL, init: RequestInit) => Promise<Response>

function badAddress() {
	return new PhotoError('That isn’t a Letterboxd photo address. On your profile, right-click your photo and choose Copy Image Address.', 400)
}

/** Takes only an https address on Letterboxd's photo host: no credentials, no port, nothing outside the avatar folder. */
export function photoAddress(input: unknown): URL {
	const text = typeof input === 'string' ? input.trim() : ''
	if (!text) throw new PhotoError('Paste the image address of your Letterboxd photo.', 400)
	if (text.length > ADDRESS_LIMIT) throw badAddress()
	let url: URL
	try {
		url = new URL(text)
	} catch {
		throw badAddress()
	}
	if (url.protocol !== 'https:' || url.hostname !== PHOTO_HOST || url.port || url.username || url.password
		|| !url.pathname.startsWith(PHOTO_PATH)) throw badAddress()
	url.hash = ''
	return url
}

/** The same photo at the largest size Letterboxd offers, when the address names a size. */
export function largestVariant(url: URL): URL {
	const larger = new URL(url)
	larger.pathname = url.pathname.replace(SIZE, BIGGEST)
	return larger
}

/** What the bytes are, whatever the server called them. Only the types a profile photo may be. */
export function sniffType(bytes: Uint8Array): PhotoType | null {
	if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg'
	if (bytes.length >= 8 && [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a].every((byte, index) => bytes[index] === byte)) return 'image/png'
	if (bytes.length >= 12 && String.fromCharCode(...bytes.subarray(0, 4)) === 'RIFF' && String.fromCharCode(...bytes.subarray(8, 12)) === 'WEBP') return 'image/webp'
	return null
}

/** The body, stopping as soon as it passes the limit: a missing or wrong Content-Length can't get around it. */
async function readCapped(response: Response): Promise<Uint8Array> {
	if (Number(response.headers.get('content-length')) > PHOTO_LIMIT) {
		await response.body?.cancel()
		throw new PhotoError(TOO_BIG, 400)
	}
	const reader = response.body?.getReader()
	if (!reader) throw new PhotoError('That address isn’t a photo.', 400)
	const chunks: Uint8Array[] = []
	let total = 0
	try {
		for (;;) {
			const { done, value } = await reader.read()
			if (done) break
			total += value.length
			if (total > PHOTO_LIMIT) {
				await reader.cancel()
				throw new PhotoError(TOO_BIG, 400)
			}
			chunks.push(value)
		}
	} catch (error) {
		if (error instanceof PhotoError) throw error
		throw new PhotoError('Letterboxd stopped sending the photo. Try again in a minute.', 502)
	}
	const bytes = new Uint8Array(total)
	let offset = 0
	for (const chunk of chunks) {
		bytes.set(chunk, offset)
		offset += chunk.length
	}
	return bytes
}

/** One GET. A redirect is followed only to another address that passes the same check, so it can't lead off Letterboxd's photo host. */
async function fetchImage(start: URL, fetcher: Fetcher): Promise<Response> {
	let url = start
	for (let hops = 0; hops <= MAX_REDIRECTS; hops++) {
		let response: Response
		try {
			response = await fetcher(url, {
				redirect: 'manual',
				headers: { accept: 'image/jpeg,image/png,image/webp', 'user-agent': 'MovieClub/1.0 (profile photo)' },
				signal: AbortSignal.timeout(10000),
			})
		} catch {
			throw new PhotoError('Could not reach Letterboxd. Try again in a minute.', 502)
		}
		if (response.status < 300 || response.status > 399) return response
		await response.body?.cancel()
		const location = response.headers.get('location')
		url = photoAddress(location ? new URL(location, url).href : '')
	}
	throw new PhotoError('That address sends you around in circles. Copy it again from your profile.', 400)
}

async function fetchPhoto(url: URL, fetcher: Fetcher): Promise<{ bytes: Uint8Array, type: PhotoType }> {
	const response = await fetchImage(url, fetcher)
	if (response.status === 403 || response.status === 404 || response.status === 410) {
		await response.body?.cancel()
		throw new PhotoError('Letterboxd has no photo at that address. Copy it again from your profile.', 404)
	}
	if (!response.ok) {
		await response.body?.cancel()
		throw new PhotoError('Letterboxd didn’t answer. Try again in a minute.', 502)
	}
	if (!response.headers.get('content-type')?.trim().toLowerCase().startsWith('image/')) {
		await response.body?.cancel()
		throw new PhotoError('That address isn’t a photo.', 400)
	}
	const bytes = await readCapped(response)
	const type = sniffType(bytes)
	if (!type) throw new PhotoError('That address isn’t a JPEG, PNG or WebP photo.', 400)
	return { bytes, type }
}

/** Downloads the photo behind a pasted address: the largest size if Letterboxd has it, otherwise the size that was pasted. */
export async function downloadPhoto(address: URL, fetcher: Fetcher = fetch): Promise<{ bytes: Uint8Array, type: PhotoType }> {
	const larger = largestVariant(address)
	if (larger.href !== address.href) {
		try {
			return await fetchPhoto(larger, fetcher)
		} catch {
			// Not every photo has the biggest size. The pasted one is what the member can see.
		}
	}
	return await fetchPhoto(address, fetcher)
}
