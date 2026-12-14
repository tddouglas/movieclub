import {onScopeDispose, ref} from 'vue'
import {supabase} from '@/database/supabaseClient'
import {useUserStore} from '@/stores/user'
import {matchWatchlist} from '@/composables/useTmdb'
import {tableError} from '@/composables/plainError'

export interface WatchlistRow {
	title: string
	year?: number
	/** Letterboxd's "Date" column: when the film joined the watchlist. */
	addedOn?: string
}

export interface WatchlistSummary {
	added: number
	alreadyListed: number
	/** "Title (year)" for each row TMDB had no match for. */
	unmatched: string[]
	/** Rows left over once the per-upload limit was reached; uploading the file again picks them up. */
	remaining: number
}

const BATCH = 20
const MAX_ROWS = 1000
const MAX_BYTES = 2_000_000

/** RFC 4180: quoted fields may hold commas, doubled quotes and line breaks. */
export function parseCsv(text: string): string[][] {
	const rows: string[][] = []
	let row: string[] = []
	let field = ''
	let quoted = false
	for (let i = text.charCodeAt(0) === 0xfeff ? 1 : 0; i < text.length; i++) {
		const char = text[i]
		if (quoted) {
			if (char !== '"') field += char
			else if (text[i + 1] === '"') {
				field += '"'
				i++
			} else quoted = false
		} else if (char === '"' && field === '') quoted = true
		else if (char === ',') {
			row.push(field)
			field = ''
		} else if (char === '\n' || char === '\r') {
			if (char === '\r' && text[i + 1] === '\n') i++
			row.push(field)
			field = ''
			if (row.length > 1 || row[0] !== '') rows.push(row)
			row = []
		} else field += char
	}
	if (field !== '' || row.length) {
		row.push(field)
		rows.push(row)
	}
	return rows
}

/** Reads Letterboxd's watchlist.csv (Date, Name, Year, Letterboxd URI). */
export function parseWatchlistCsv(text: string): WatchlistRow[] {
	const [header = [], ...records] = parseCsv(text)
	const columns = header.map(column => column.trim().toLowerCase())
	const name = columns.indexOf('name')
	if (name < 0 || !columns.includes('year')) {
		throw new Error('That doesn’t look like Letterboxd’s watchlist.csv. It should have Date, Name, Year and Letterboxd URI columns.')
	}
	const year = columns.indexOf('year')
	const date = columns.indexOf('date')
	const rows: WatchlistRow[] = []
	for (const record of records) {
		const title = record[name]?.trim().slice(0, 250)
		if (!title) continue
		const released = Number(record[year])
		const addedOn = record[date]?.trim()
		rows.push({
			title,
			year: Number.isInteger(released) && released >= 1850 && released <= 2200 ? released : undefined,
			addedOn: addedOn && /^\d{4}-\d{2}-\d{2}$/.test(addedOn) ? addedOn : undefined,
		})
	}
	if (!rows.length) throw new Error('That file has no films in it.')
	return rows
}

/** Same folding the matcher uses, so a title already on the list is recognised before asking TMDB again. */
function titleKey(title: string, year?: number | null): string {
	return `${title.normalize('NFKD').toLowerCase().replace(/&/g, 'and').replace(/[^\p{L}\p{N}]/gu, '')}|${year ?? ''}`
}

function label(row: WatchlistRow): string {
	return row.year ? `${row.title} (${row.year})` : row.title
}

async function listedTitles(userId: string): Promise<Set<string>> {
	const keys = new Set<string>()
	for (let from = 0; ; from += 1000) {
		const {data, error} = await supabase.from('watchlist_items')
			.select('movie:movies!watchlist_items_movie_id_fkey!inner(title, year)')
			.eq('user_id', userId).order('movie_id').range(from, from + 999)
		if (error) throw new Error(tableError(error, 'Couldn’t read your watchlist. Try again.'))
		for (const {movie} of data) keys.add(titleKey(movie.title, movie.year))
		if (data.length < 1000) return keys
	}
}

export function useWatchlistImport() {
	const user = useUserStore()
	const count = ref<number | null>(null)
	const running = ref(false)
	const progress = ref({done: 0, total: 0})
	const summary = ref<WatchlistSummary | null>(null)
	const error = ref('')
	let cancelled = false
	onScopeDispose(() => { cancelled = true })

	async function loadCount() {
		const id = user.user?.id
		if (!id) return
		const result = await supabase.from('watchlist_items').select('movie_id', {count: 'exact'}).eq('user_id', id).limit(0)
		if (!result.error) count.value = result.count ?? 0
	}

	async function importFile(file: File) {
		const userId = user.user?.id
		if (!userId || running.value) return
		running.value = true
		cancelled = false
		error.value = ''
		summary.value = null
		progress.value = {done: 0, total: 0}
		const result: WatchlistSummary = {added: 0, alreadyListed: 0, unmatched: [], remaining: 0}
		try {
			if (file.size > MAX_BYTES) throw new Error('That file is too big to be a watchlist. Is it the right one?')
			const rows = parseWatchlistCsv(await file.text())
			const listed = await listedTitles(userId)
			const fresh = rows.filter(row => !listed.has(titleKey(row.title, row.year)))
			const todo = fresh.slice(0, MAX_ROWS)
			result.alreadyListed = rows.length - fresh.length
			result.remaining = fresh.length - todo.length
			progress.value = {done: 0, total: todo.length}

			for (let offset = 0; offset < todo.length && !cancelled; offset += BATCH) {
				const chunk = todo.slice(offset, offset + BATCH)
				const matches = await matchWatchlist(chunk.map(({title, year}) => ({title, year})))
				const films = new Map<string, string | null>()
				chunk.forEach((row, index) => {
					const movie = matches[index]?.movie
					if (!movie) result.unmatched.push(label(row))
					else if (!films.has(movie.id)) films.set(movie.id, row.addedOn ?? null)
				})
				if (films.size) {
					const {data, error: insertError} = await supabase.from('watchlist_items')
						.upsert([...films].map(([movie_id, added_on]) => ({user_id: userId, movie_id, added_on})),
							{onConflict: 'user_id,movie_id', ignoreDuplicates: true})
						.select('movie_id')
					if (insertError) throw new Error(tableError(insertError, 'Couldn’t save those films. Upload the file again.'))
					result.added += data.length
					result.alreadyListed += films.size - data.length
				}
				progress.value = {done: offset + chunk.length, total: todo.length}
			}
			summary.value = result
		} catch (caught) {
			error.value = caught instanceof Error ? caught.message : 'Couldn’t import that file.'
			// Whatever was added before things stopped is still on the list.
			if (result.added || result.alreadyListed || result.unmatched.length) summary.value = result
		} finally {
			running.value = false
			await loadCount()
		}
	}

	return {count, running, progress, summary, error, loadCount, importFile}
}
