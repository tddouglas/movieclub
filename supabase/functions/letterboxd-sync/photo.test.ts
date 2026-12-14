// Run with: DENO_NO_PACKAGE_JSON=1 deno test supabase/functions/letterboxd-sync/
import assert from 'node:assert/strict'
import { downloadPhoto, largestVariant, PhotoError, photoAddress, sniffType } from './photo.ts'

const small = 'https://a.ltrbxd.com/resized/avatar/upload/1/2/3/4/5/shard/avtr-0-220-0-220-crop.jpg?v=abc123'
const big = 'https://a.ltrbxd.com/resized/avatar/upload/1/2/3/4/5/shard/avtr-0-1000-0-1000-crop.jpg?v=abc123'
const jpeg = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00])
const png = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00])
const webp = new Uint8Array([0x52, 0x49, 0x46, 0x46, 0x10, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50])

function refused(status: number, message: RegExp) {
	return (error: unknown) => error instanceof PhotoError && error.status === status && message.test(error.message)
}

/** Answers each request from `answers`, keyed by the URL asked for, and keeps the requests. */
function fakeFetch(answers: Record<string, () => Response>) {
	const calls: { url: string, init: RequestInit }[] = []
	const fetcher = (input: URL, init: RequestInit) => {
		calls.push({ url: input.href, init })
		const answer = answers[input.href]
		return answer ? Promise.resolve(answer()) : Promise.reject(new TypeError('no route'))
	}
	return { fetcher, calls }
}

function image(bytes: Uint8Array, type = 'image/jpeg', headers: Record<string, string> = {}) {
	return () => new Response(new Uint8Array(bytes), { headers: { 'content-type': type, ...headers } })
}

Deno.test('accepts an https address on the photo host and nothing else', () => {
	assert.equal(photoAddress(`  ${small}#frag `).href, small)
	for (const bad of [
		'http://a.ltrbxd.com/resized/avatar/x/avtr-0-220-0-220-crop.jpg',
		'https://a.ltrbxd.com:8443/resized/avatar/x.jpg',
		'https://user:pass@a.ltrbxd.com/resized/avatar/x.jpg',
		'https://a.ltrbxd.com@evil.example/resized/avatar/x.jpg',
		'https://a.ltrbxd.com.evil.example/resized/avatar/x.jpg',
		'https://evil.example/?https://a.ltrbxd.com/resized/avatar/x.jpg',
		'https://letterboxd.com/davidehrlich/',
		'https://s.ltrbxd.com/static/img/avatar1000.png',
		'https://a.ltrbxd.com/resized/film-poster/9/8/5/poster-0-600-0-900-crop.jpg',
		'https://a.ltrbxd.com/resized/avatar/../film-poster/poster.jpg',
		'a.ltrbxd.com/resized/avatar/x.jpg',
		'not an address',
	]) {
		assert.throws(() => photoAddress(bad), refused(400, /isn’t a Letterboxd photo address/), bad)
	}
	assert.throws(() => photoAddress(''), refused(400, /Paste the image address/))
	assert.throws(() => photoAddress(undefined), refused(400, /Paste the image address/))
	assert.throws(() => photoAddress(`${small}&${'x'.repeat(3000)}`), refused(400, /isn’t a Letterboxd photo address/))
})

Deno.test('asks for the largest square when the address names a size', () => {
	assert.equal(largestVariant(new URL(small)).href, big)
	assert.equal(largestVariant(new URL(big)).href, big)
	// Not square, not a size, or not in the file name: left as pasted.
	const rectangle = 'https://a.ltrbxd.com/resized/avatar/x/avtr-0-600-0-900-crop.jpg'
	const unsized = 'https://a.ltrbxd.com/resized/avatar/x/avtr.jpg?v=1'
	assert.equal(largestVariant(new URL(rectangle)).href, rectangle)
	assert.equal(largestVariant(new URL(unsized)).href, unsized)
})

Deno.test('recognises JPEG, PNG and WebP by their bytes', () => {
	assert.equal(sniffType(jpeg), 'image/jpeg')
	assert.equal(sniffType(png), 'image/png')
	assert.equal(sniffType(webp), 'image/webp')
	assert.equal(sniffType(new TextEncoder().encode('GIF89a......')), null)
	assert.equal(sniffType(new TextEncoder().encode('<!DOCTYPE html>')), null)
	assert.equal(sniffType(new Uint8Array()), null)
})

Deno.test('downloads the biggest size, with an honest user agent and no automatic redirects', async () => {
	const { fetcher, calls } = fakeFetch({ [big]: image(jpeg) })
	const photo = await downloadPhoto(new URL(small), fetcher)
	assert.equal(photo.type, 'image/jpeg')
	assert.deepEqual([...photo.bytes], [...jpeg])
	assert.deepEqual(calls.map(call => call.url), [big])
	assert.equal(calls[0].init.redirect, 'manual')
	assert.match(String((calls[0].init.headers as Record<string, string>)['user-agent']), /^MovieClub\//)
})

Deno.test('goes back to the pasted size when the biggest one is refused', async () => {
	const { fetcher, calls } = fakeFetch({
		[big]: () => new Response('<html>forbidden</html>', { status: 403, headers: { 'content-type': 'text/html' } }),
		[small]: image(png, 'image/png'),
	})
	const photo = await downloadPhoto(new URL(small), fetcher)
	assert.equal(photo.type, 'image/png')
	assert.deepEqual(calls.map(call => call.url), [big, small])
})

Deno.test('names what went wrong', async () => {
	const download = (answer: () => Response) => downloadPhoto(new URL(big), fakeFetch({ [big]: answer }).fetcher)

	await assert.rejects(download(() => new Response('', { status: 404 })), refused(404, /no photo at that address/))
	await assert.rejects(download(() => new Response('', { status: 503 })), refused(502, /didn’t answer/))
	await assert.rejects(download(image(jpeg, 'text/html')), refused(400, /isn’t a photo/))
	// An image content type over bytes that aren't an image.
	await assert.rejects(download(image(new TextEncoder().encode('<html></html>'))), refused(400, /isn’t a JPEG, PNG or WebP/))
	await assert.rejects(downloadPhoto(new URL(big), () => Promise.reject(new TypeError('offline'))), refused(502, /Could not reach Letterboxd/))
})

Deno.test('stops at 5 MB whether or not the server says how big the photo is', async () => {
	const limit = 5 * 1024 * 1024
	await assert.rejects(
		downloadPhoto(new URL(big), fakeFetch({ [big]: image(jpeg, 'image/jpeg', { 'content-length': String(limit + 1) }) }).fetcher),
		refused(400, /too big/),
	)
	// No Content-Length: the stream is cut off as soon as it passes the limit.
	let sent = 0
	const stream = new ReadableStream<Uint8Array>({
		pull(controller) {
			const chunk = new Uint8Array(1024 * 1024).fill(0xff)
			sent += chunk.length
			controller.enqueue(chunk)
		},
	})
	await assert.rejects(
		downloadPhoto(new URL(big), fakeFetch({ [big]: () => new Response(stream, { headers: { 'content-type': 'image/jpeg' } }) }).fetcher),
		refused(400, /too big/),
	)
	assert.ok(sent <= limit + 2 * 1024 * 1024, `read ${sent} bytes`)
	// Exactly at the limit is fine.
	const exact = new Uint8Array(limit)
	exact.set(jpeg)
	assert.equal((await downloadPhoto(new URL(big), fakeFetch({ [big]: image(exact) }).fetcher)).bytes.length, limit)
})

Deno.test('follows a redirect only to the same kind of address', async () => {
	const moved = 'https://a.ltrbxd.com/resized/avatar/upload/9/9/9/shard/avtr-0-1000-0-1000-crop.jpg'
	const followed = fakeFetch({
		[big]: () => new Response(null, { status: 301, headers: { location: moved } }),
		[moved]: image(jpeg),
	})
	assert.equal((await downloadPhoto(new URL(small), followed.fetcher)).type, 'image/jpeg')
	assert.deepEqual(followed.calls.map(call => call.url), [big, moved])

	// A redirect to anywhere else is refused without being requested. The pasted size is tried next and is refused the same way.
	const elsewhere = fakeFetch({
		[big]: () => new Response(null, { status: 302, headers: { location: 'https://evil.example/photo.jpg' } }),
		[small]: () => new Response(null, { status: 302, headers: { location: '//evil.example/photo.jpg' } }),
	})
	await assert.rejects(downloadPhoto(new URL(small), elsewhere.fetcher), refused(400, /isn’t a Letterboxd photo address/))
	assert.deepEqual(elsewhere.calls.map(call => call.url), [big, small])

	// And a redirect that never ends gives up.
	const loop = fakeFetch({ [big]: () => new Response(null, { status: 302, headers: { location: big } }) })
	await assert.rejects(downloadPhoto(new URL(big), loop.fetcher), refused(400, /around in circles/))
	assert.equal(loop.calls.length, 4)
})
