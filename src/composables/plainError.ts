/** What supabase-js hands back for a failed call: a Postgres or PostgREST code plus the server's own text. */
interface Failure {
	code?: string
	message?: string
}

export const SIGNED_OUT = 'That didn’t go through. You may have been signed out. Sign in again and try once more.'
export const OFFLINE = 'Couldn’t reach the server. Check your connection and try again.'

function failure(error: unknown): Failure {
	if (typeof error === 'string') return {message: error}
	return typeof error === 'object' && error !== null ? error : {}
}

/** True when the request got no answer at all: offline, blocked, or the server is down. */
export function isOffline(error: unknown): boolean {
	return /failed to fetch|networkerror|network request failed|load failed/i.test(failure(error).message ?? '')
}

/**
 * Plain words for a failed read or write on a table. Postgres and row-level-security text
 * never reaches the screen: `overrides` hold the sentence for a code the caller can explain
 * (keyed by code), and `fallback` covers anything unrecognised.
 */
export function tableError(error: unknown, fallback: string, overrides: Record<string, string> = {}): string {
	const {code = '', message = ''} = failure(error)
	if (overrides[code]) return overrides[code]
	if (isOffline(error)) return OFFLINE
	// An error rethrown as new Error(error.message) has lost its code but still says what it was.
	if (!code && /permission denied|row-level security|jwt/i.test(message)) return SIGNED_OUT
	switch (code) {
		// Row-level security, a missing grant for the anon role, or an expired token: all mean the session isn't good.
		case '42501':
		case 'PGRST301':
		case 'PGRST302':
		case 'PGRST303':
			return SIGNED_OUT
		case '23503':
			return 'Something this refers to is gone. Reload the page and try again.'
		case '22001':
		case '22P02':
		case '23514':
			return 'Check what you entered and try again.'
		default:
			return fallback
	}
}

/**
 * For RPCs that raise their own plain sentences (42501, PT404 and P0001 with a message written for
 * the screen): those pass through. A permission error from Postgres itself, such as a signed-out
 * caller, and anything else becomes plain words.
 */
export function rpcError(error: unknown, fallback: string): string {
	const {code = '', message = ''} = failure(error)
	if (isOffline(error)) return OFFLINE
	if (/^permission denied/i.test(message)) return SIGNED_OUT
	return message && ['42501', 'PT404', 'P0001'].includes(code) ? message : fallback
}
