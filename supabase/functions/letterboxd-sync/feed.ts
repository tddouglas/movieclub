import { XMLParser } from 'npm:fast-xml-parser@4.5.0'

export interface FeedReview {
	tmdbId: number
	url: string
	rating: number | null
	body: string
	watchedOn: string | null
}

export interface Feed {
	reviews: FeedReview[]
	/** Written reviews held back because the member flagged them as spoilers. */
	spoilers: number
}

const MAX_REVIEWS = 50
const MAX_BODY = 4000
const NAMED_ENTITIES: Record<string, string> = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ' }
const SPOILER_MARKER = /<em>\s*This review may contain spoilers\.?\s*<\/em>/i
// Diary entries without a review get "Watched on Sunday November 22, 2026." as their description.
const WATCHED_ONLY = /^Watched on [^\n]*\d{4}\.$/

const parser = new XMLParser({
	ignoreAttributes: true,
	// Keep every value a string: a film called "1917" must not become a number.
	parseTagValue: false,
	isArray: (_name, path) => path === 'rss.channel.item',
})

function decodeEntities(text: string): string {
	return text.replace(/&(?:#(\d{1,7})|#x([\da-f]{1,6})|(\w+));/gi, (entity, decimal, hex, name) => {
		if (name) return NAMED_ENTITIES[name.toLowerCase()] ?? entity
		const code = decimal ? Number(decimal) : parseInt(hex, 16)
		return code > 0 && code <= 0x10ffff && (code < 0xd800 || code > 0xdfff) ? String.fromCodePoint(code) : entity
	})
}

/** Tags go first, entities last, so text like `&lt;b&gt;` stays text. */
function plainText(html: string): string {
	let text = decodeEntities(html
		.replace(/<br\s*\/?>/gi, '\n')
		.replace(/<\/p>/gi, '\n\n')
		.replace(/<[^>]*>/g, ''))
	text = text.replace(/[^\S\n]+/g, ' ').replace(/ ?\n ?/g, '\n').replace(/\n{3,}/g, '\n\n').trim()
	return text.length > MAX_BODY ? `${text.slice(0, MAX_BODY - 1).trimEnd()}…` : text
}

function field(item: Record<string, unknown>, key: string): string | undefined {
	const value = item[key]
	return typeof value === 'string' ? value.trim() : undefined
}

function validDate(value: string | undefined): string | null {
	if (!value || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return null
	const date = new Date(`${value}T00:00:00Z`)
	return !Number.isNaN(date.getTime()) && date.toISOString().startsWith(value) ? value : null
}

function validRating(value: string | undefined): number | null {
	const rating = Number(value)
	return Number.isFinite(rating) && rating >= 0.5 && rating <= 5 ? Math.round(rating * 2) / 2 : null
}

/** Reads a member's Letterboxd RSS feed and keeps the film entries that carry a written review. */
export function parseFeed(xml: string): Feed {
	const channel = parser.parse(xml)?.rss?.channel
	if (channel === undefined || channel === null) throw new Error('Not an RSS feed.')
	const items: unknown[] = Array.isArray(channel.item) ? channel.item : []
	const reviews: FeedReview[] = []
	let spoilers = 0

	for (const entry of items) {
		if (reviews.length >= MAX_REVIEWS) break
		if (typeof entry !== 'object' || entry === null) continue
		const item = entry as Record<string, unknown>
		// Lists and TV shows carry no tmdb:movieId.
		const tmdbId = Number(field(item, 'tmdb:movieId'))
		const url = field(item, 'link')
		const description = field(item, 'description')
		if (!Number.isInteger(tmdbId) || tmdbId <= 0 || tmdbId > 2147483647) continue
		if (!url || url.length > 300 || !url.startsWith('https://letterboxd.com/') || description === undefined) continue

		// The first paragraph is always the poster.
		const html = description.replace(/<p>\s*<img\b[^>]*>\s*<\/p>/i, '')
		const body = plainText(html)
		if (!body || WATCHED_ONLY.test(body)) continue
		if (SPOILER_MARKER.test(html)) {
			spoilers++
			continue
		}
		reviews.push({
			tmdbId,
			url,
			rating: validRating(field(item, 'letterboxd:memberRating')),
			body,
			watchedOn: validDate(field(item, 'letterboxd:watchedDate')),
		})
	}
	return { reviews, spoilers }
}
