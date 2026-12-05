const messages: Record<string, string> = {
	invalid_credentials: 'That email and password don’t match.',
	user_already_exists: 'That email already has an account. Log in instead.',
	email_exists: 'That email already has an account. Log in instead.',
	email_not_confirmed: 'Confirm your email first. The link is in your inbox.',
	weak_password: 'Use at least 6 characters for your password.',
	validation_failed: 'That email is missing something. Check it and try again.',
	over_request_rate_limit: 'Too many tries. Wait a minute, then try again.',
	over_email_send_rate_limit: 'Too many emails sent. Wait a few minutes, then try again.',
	over_sms_send_rate_limit: 'Too many texts sent. Wait a few minutes, then try again.',
	otp_expired: 'That code didn’t work. Ask for a new one.',
	signup_disabled: 'Sign-ups are closed right now.',
}

/** Plain-language text for a sign-in or sign-up failure; falls back to the server's own sentence. */
export function authMessage(error: unknown, fallback: string): string {
	const code = error instanceof Error && 'code' in error ? String(error.code) : ''
	return messages[code] ?? (error instanceof Error && error.message ? error.message : fallback)
}
