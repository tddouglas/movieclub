const momentFormatters = new Map<string, Intl.DateTimeFormat>()
const calendarFormatter = new Intl.DateTimeFormat('en-US', {timeZone: 'UTC', dateStyle: 'long'})

export function clubMoment(iso: string, timeZone: string) {
	let formatter = momentFormatters.get(timeZone)
	if (!formatter) {
		formatter = new Intl.DateTimeFormat('en-US', {
			timeZone, weekday: 'long', hour: 'numeric', minute: '2-digit', hour12: true,
		})
		momentFormatters.set(timeZone, formatter)
	}
	const parts = formatter.formatToParts(new Date(iso))
	const get = (type: Intl.DateTimeFormatPartTypes) => parts.find((part) => part.type === type)?.value
	const minute = get('minute')
	return `${get('weekday')} at ${get('hour')}${minute === '00' ? '' : `:${minute}`}`
}

export function clubCalendarDate(date: string) {
	return calendarFormatter.format(new Date(`${date}T00:00:00Z`))
}
