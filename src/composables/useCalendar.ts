export interface CalendarScreening {
	id: string
	clubName: string
	filmTitle: string
	screeningAt: string
	runtimeMinutes?: number | null
	location?: string | null
	description: string
	reelNumber?: number | null
}

function escapeText(value: string): string {
	return value.replace(/\\/g, '\\\\').replace(/\r\n|\r|\n/g, '\\n').replace(/,/g, '\\,').replace(/;/g, '\\;')
}

// RFC 5545 limits each physical line to 75 octets, including the continuation space.
function foldLine(line: string): string {
	const encoder = new TextEncoder()
	const lines: string[] = []
	let current = ''
	let octets = 0
	for (const character of line) {
		const size = encoder.encode(character).length
		if (octets + size > 75) {
			lines.push(current)
			current = ' '
			octets = 1
		}
		current += character
		octets += size
	}
	lines.push(current)
	return lines.join('\r\n')
}

function utcStamp(date: Date): string {
	return date.toISOString().replace(/[-:]/g, '').replace(/\.\d{3}Z$/, 'Z')
}

export function calendarContents(screening: CalendarScreening): string {
	const start = new Date(screening.screeningAt)
	if (Number.isNaN(start.getTime())) throw new Error('The screening needs a date before it can be added to your calendar.')
	const runtime = screening.runtimeMinutes && screening.runtimeMinutes > 0 ? screening.runtimeMinutes : 180
	const end = new Date(start.getTime() + runtime * 60_000)
	const lines = [
		'BEGIN:VCALENDAR',
		'VERSION:2.0',
		'PRODID:-//Movieclub//Screenings//EN',
		'CALSCALE:GREGORIAN',
		'METHOD:PUBLISH',
		'BEGIN:VEVENT',
		`UID:${escapeText(`${screening.id}@movieclub`)}`,
		`DTSTAMP:${utcStamp(new Date())}`,
		`DTSTART:${utcStamp(start)}`,
		`DTEND:${utcStamp(end)}`,
		`SUMMARY:${escapeText(`${screening.clubName}: ${screening.filmTitle}`)}`,
		`LOCATION:${escapeText(screening.location ?? '')}`,
		`DESCRIPTION:${escapeText(screening.description)}`,
		'END:VEVENT',
		'END:VCALENDAR',
	]
	return `${lines.map(foldLine).join('\r\n')}\r\n`
}

export function useCalendar() {
	function download(screening: CalendarScreening) {
		const blob = new Blob([calendarContents(screening)], { type: 'text/calendar;charset=utf-8' })
		const url = URL.createObjectURL(blob)
		const link = document.createElement('a')
		link.href = url
		link.download = screening.reelNumber ? `movieclub-reel-${screening.reelNumber}.ics` : 'movieclub-screening.ics'
		document.body.appendChild(link)
		link.click()
		link.remove()
		window.setTimeout(() => URL.revokeObjectURL(url), 1000)
	}
	return { download }
}
