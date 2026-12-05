// Run with: DENO_NO_PACKAGE_JSON=1 deno test supabase/functions/letterboxd-sync/
import assert from 'node:assert/strict'
import { parseFeed } from './feed.ts'

const head = `<?xml version='1.0' encoding='utf-8'?>
<rss version="2.0" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:letterboxd="https://letterboxd.com" xmlns:tmdb="https://themoviedb.org">
<channel><title>Letterboxd - someone</title>`
const tail = '</channel></rss>'
const poster = '<p><img src="https://a.ltrbxd.com/resized/film-poster/1/1/1-0-600-0-900-crop.jpg"/></p>'

function film(options: { path: string, tmdb?: string, rating?: string, watched?: string, description: string }) {
	return `<item>
<title>Some Film, 2025</title>
<link>https://letterboxd.com/someone/${options.path}</link>
<letterboxd:watchedDate>${options.watched ?? '2026-11-25'}</letterboxd:watchedDate>
<letterboxd:filmTitle>Some Film</letterboxd:filmTitle>
${options.rating ? `<letterboxd:memberRating>${options.rating}</letterboxd:memberRating>` : ''}
${options.tmdb === undefined ? '<tmdb:movieId>1092936</tmdb:movieId>' : options.tmdb}
<description><![CDATA[ ${poster} ${options.description} ]]></description>
</item>`
}

Deno.test('keeps written reviews and turns the description into plain text', () => {
	const { reviews, spoilers } = parseFeed(`${head}
${film({
		path: 'film/the-holy-boy/',
		rating: '3.5',
		description: '<p>&quot;It&#039;s uncanny&quot; &amp; <em>strange</em>.</p><p><br />Second   paragraph &lt;b&gt;.</p>',
	})}${tail}`)
	assert.equal(spoilers, 0)
	assert.deepEqual(reviews, [{
		tmdbId: 1092936,
		url: 'https://letterboxd.com/someone/film/the-holy-boy/',
		rating: 3.5,
		body: '"It\'s uncanny" & strange.\n\nSecond paragraph <b>.',
		watchedOn: '2026-11-25',
	}])
})

Deno.test('skips log entries, lists, TV, spoilers and bad data', () => {
	const { reviews, spoilers } = parseFeed(`${head}
${film({ path: 'film/logged/', rating: '4.0', description: '<p>Watched on Sunday November 22, 2026.</p>' })}
${film({ path: 'film/spoiler/', description: '<p><em>This review may contain spoilers.</em></p><p>He was dead all along.</p>' })}
${film({ path: 'film/tv-show/', tmdb: '<tmdb:tvId>77</tmdb:tvId>', description: '<p>A show.</p>' })}
${film({ path: 'film/poster-only/', description: '' })}
<item><title>A list</title><link>https://letterboxd.com/someone/list/best/</link><description><![CDATA[<p>Ranked.</p>]]></description></item>
${film({ path: 'film/odd-values/1/', rating: '9', watched: '2026-02-30', description: '<p>Rewatched.</p>' })}${tail}`)
	assert.equal(spoilers, 1)
	assert.deepEqual(reviews, [{
		tmdbId: 1092936,
		url: 'https://letterboxd.com/someone/film/odd-values/1/',
		rating: null,
		body: 'Rewatched.',
		watchedOn: null,
	}])
})

Deno.test('reads a feed with a single item, no items, or no feed at all', () => {
	assert.equal(parseFeed(`${head}${film({ path: 'film/one/', description: '<p>Only one.</p>' })}${tail}`).reviews.length, 1)
	assert.deepEqual(parseFeed(`${head}${tail}`), { reviews: [], spoilers: 0 })
	assert.throws(() => parseFeed('<html><body>Not a feed</body></html>'))
})
