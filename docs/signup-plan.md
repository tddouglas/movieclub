# Sign-ups plan

How to keep public sign-ups on in production (project `pfzjqlnqszkkvaqonyge`, https://www.movieclub.club) without paying for abuse. The multi-club release has shipped and sign-ups were left on. Read "Current state" first. Nothing in the tasks has been run yet, and no setting, deploy or migration was touched while writing this plan. It settles two things the runbook leaves open: the CAPTCHA row of step 5 ("Leave off for this release", line 455) and the sign-up switch in step 13 (line 641).

Owner = someone with the Supabase, Vercel, Cloudflare or Twilio dashboard. Operator = whoever runs code and CLI commands (the laptop, or an agent on the Mini, with the `rel`, `q` and `pg` helpers from step 1 of the runbook). Claims I could not check from the repo or the docs are marked [INFERENCE] and each has a check in the tasks.

## Current state (2026-12-14)

Sign-ups are on in production. That is the owner's choice: they were on before the multi-club release, stayed on through it, and the owner accepts the risk. The plan below was first written assuming sign-ups stay off until T13. Now the no-code protections come first (phase 0), and every check that creates accounts is written for sign-ups being on.

| Control | State |
|---|---|
| Allow new users to sign up | On |
| CAPTCHA | Off |
| Phone one-time code | Open to any number. `signInWithOtp` creates an account and sends an SMS. Nothing blocks it until the hook (T12). |
| Twilio Verify geo permissions, Fraud Guard, usage triggers | Not set, so any country [INFERENCE: nothing in the repo records them; T1 confirms] |
| Supabase SMS limit | Not 20 per hour; the default is 30 [INFERENCE; T1 confirms] |
| Already set | Site URL, three exact redirect URLs, minimum password length 8, SMS provider Twilio Verify, email and phone providers on, pg_cron on |

## Do now (phase 0, no code)

Owner only, about half an hour, no deploy. These cap what a phone-number flood can cost, and they run before any code ships. Do them first, then T1.

| # | Action | Where | Done when |
|---|---|---|---|
| U1 | Safe-list the Owner's own number, then set geo permissions to United States only (Canada only if D5 says so). | Twilio Console > Verify > Settings > Geo permissions (section B) | The list shows United States allowed and everything else disabled. The Owner can still log in by SMS. |
| U2 | Turn Fraud Guard on, level Basic. | Twilio Console > Verify > Services > the service Supabase uses > Fraud & Geo Permissions (section B) | Fraud Guard is on for that service. |
| U3 | Add two usage triggers on total price: $5 per day and $25 per month, email alerts (D9). | Twilio Console > Billing > Usage triggers (section B) | Both exist. |
| U4 | Set the Supabase SMS limit to 20 per hour. | Authentication > Rate Limits, "Rate limit for sending SMS messages" | The value shows 20. A flood also blocks SMS login for an hour; members can use email. |

Until the hook is on (phase 3), a US phone number can still create an account. The US-only rule limits the cost, and the spend alerts are the warning. Watch them.

## The plan in one table

| Area | Do | Why |
|---|---|---|
| Sign-up policy | Keep sign-ups open. Gate them with CAPTCHA, a phone sign-up block and caps, not with invite codes. | "Start a club" is the growth path (`src/views/Landing.vue:11,28,107,135`). An invite gate would close it. |
| CAPTCHA | Cloudflare Turnstile on sign-up, password login and "text me a code". Frontend first, then the dashboard switch. | Today the Auth API takes any request with the public key (`src/database/supabaseClient.ts:11`). |
| Phone accounts | New accounts are email only. A "before user created" hook rejects phone sign-ups. SMS stays for people who already have a phone account. | The sign-up form is email only (`src/views/SignUpView.vue:72`), but `signInWithOtp` also creates users (`src/stores/user.ts:90`). Only the hook binds the API. |
| SMS cost | Phase 0, now: Twilio Verify United States only, Fraud Guard on, spend alerts. Supabase SMS limit 20 per hour. | The +1 check lives in the browser only (`LoginView.vue:102`). +1 also covers Caribbean numbers. |
| Email | Custom SMTP, confirmations on, exact redirect list. | The built-in sender sends 2 emails per hour, and only to members of the Supabase organization. |
| Passwords | Minimum 8 (already set on prod). Fix the 6-character form and message. Leaked-password check needs Pro. | `SignUpView.vue:19` and `authMessage.ts:6` still say 6. |
| Clubs | Cap `create_club` per account. | It is open to every account and unlimited (`supabase/migrations/20261128000002_club_rpcs.sql:354-389`). |
| Edge Functions | Only club members can call `tmdb` and `letterboxd-sync`. A per-user limiter waits for a trigger. | Both accept any signed-in user (`supabase/functions/tmdb/index.ts:150-167`). |

## What "sign-ups on" means

### Who can make an account

| Path | Where | Creates an account | Enforced by the server |
|---|---|---|---|
| Email and password sign-up | `/signup` (`SignUpView.vue:62-81`, `stores/user.ts:70-79`) | Yes, unconfirmed until the email link is opened | Dashboard: sign-ups on, email provider on, confirmations on |
| Phone one-time code | `/login`, SMS tab (`LoginView.vue:99-111`, `stores/user.ts:89-92`) | Yes, for any number: `signInWithOtp` creates a user when none exists | Nothing today; open now. The hook (T4, switched on in T12) rejects it. Until then, phase 0 limits the cost. |
| Admin adds a user | Dashboard > Authentication > Users | Yes | Dashboard access |
| Anonymous sign-in | Not used by the app | Only if the dashboard switch is on | Must be off (T1) |

"Anyone can create an account" is true today. An account is not a membership: nobody is added to a club by signing up.

### How an account becomes a member

| Intent | Flow | Cites |
|---|---|---|
| Join | `/join/:code` is public. It sends a signed-out visitor to `/signup?intent=join&code=...`, then back to the join page. `club_invite_preview` shows the club name and size. "Join club" calls `join_club`. | `router/index.ts:24`, `JoinClub.vue:9,54,74`, `SignUpView.vue:52-60`, `club_rpcs.sql:434-452`, `release_hardening.sql:122-166` |
| Start | `/signup?intent=start`, then `/onboarding`: a name, then `create_club`. The creator becomes admin. | `Landing.vue:135`, `Onboarding.vue:86,103-106`, `club_rpcs.sql:354-389` |
| Neither | The account has a profile row (made by the sign-up trigger) and no club. Any club page redirects to `/onboarding`. | `release_hardening.sql:285-302`, `router/index.ts:62` |

A removed member cannot rejoin with the same link (`release_hardening.sql:144-149`).

### What an account with no club can see and do

Checked against the policies in `supabase/migrations/20261128000001_rls.sql`. There is no club-scoped data in the first block.

| Surface | Result for a no-club account | Cite |
|---|---|---|
| `clubs`, `club_members`, `seasons`, `polls`, `poll_options`, `poll_votes`, `club_sessions`, `rsvps`, `sleep_log` | 0 rows. Each policy requires an active membership. | `rls.sql:197-203,214-216,222-240,257-259` |
| `users` | Only their own row. `shares_club_with` is true for yourself or for people in a club you are an active member of. | `rls.sql:53-69,205-207` |
| `notifications` | Their own (none). | `rls.sql:314-316` |
| `reviews`, `watchlist_items` | Their own rows: read, write, delete. | `rls.sql:280-312` |
| `public.movies` | **Every row is readable**, including THE Movie Club's legacy free-text titles. Titles only, no user ids. | `rls.sql:218-220` (audit finding 14) |
| `create_club`, `join_club`, `club_invite_preview` | Callable by any signed-in account. `create_club` has no limit. The other two are unlimited guess oracles for invite codes (12 characters now: 60 bits). | `club_rpcs.sql:354-452`, `release_hardening.sql:172-193` |
| Every other RPC | Refuses with "You are not a member of this club." | Audit, "Checked and found fine" |
| Storage `headshots` | Their own folder only, 5 MB per file, images only. No limit on the number of files. | Audit, "Storage" |
| Edge Functions `tmdb`, `letterboxd-sync` | Run for any signed-in account and spend TMDB quota. | `tmdb/index.ts:150-167` |
| Routes | `/profile` and `/notifications` need only a login. | `router/index.ts:35-36` |

Residual risks with sign-ups open, and what this plan does about each:

- **Many junk accounts.** CAPTCHA, confirmations and rate limits make each one cost effort. Monitoring (below) counts them.
- **Junk clubs.** The `create_club` cap (T4) bounds them per account.
- **Catalog read.** Accept for launch. Fix later by narrowing `movies_select_authenticated` to TMDB-backed rows and rows used by the caller's clubs (audit finding 14).
- **File uploads by no-club accounts.** Accept for launch and watch the storage size (monitoring). The later fix is to require membership in the `headshots` upload policy.
- **Invite-code guessing.** The migrated club still has an 8-character code until someone regenerates it (`production-push.md:650`). Regenerate it now (T1); sign-ups are already open, so this is not a later step.

## Decisions for Tyler

| # | Decision | Options | Recommendation |
|---|---|---|---|
| D1 | Sign-up policy | Open with controls. Invite-only by hook. Closed (add members in the dashboard). | Open with controls (see "Invite-only gating"). |
| D2 | New phone-only accounts | Allow, or block with the hook | Block. New members use email. Existing phone accounts keep logging in by SMS. |
| D3 | Edge Functions for no-club accounts | Open, or club members only | Members only (T5). Add a per-user limiter when a trigger fires (below). |
| D4 | `create_club` caps | Numbers | 5 clubs per account, 2 in any 24 hours. |
| D5 | SMS countries and limit | US only, or US and Canada. Hourly limit. | US only unless a member has a Canadian number. 20 SMS per hour. |
| D6 | Email sender | Provider, sender address, where the DNS lives | Resend with `no-reply@movieclub.club`, DNS records added where the domain's DNS is hosted [INFERENCE: Vercel DNS; the Owner confirms]. Any provider with SMTP works. |
| D7 | Upgrade to Pro | Stay on Free, or Pro | Pro if you can: leaked-password protection, daily backups, no pausing (`production-push.md:73`). The plan works on Free without the leaked-password check. [INFERENCE: the plan of prod is not recorded in the repo; T1 records it.] |
| D8 | Accept the catalog read and the upload exposure above | Accept, or fix now | Accept and monitor. |
| D9 | Twilio alert thresholds | Dollar amounts | $5 per day and $25 per month as a start. The Supabase SMS limit caps the worst case at 20 codes per hour times the price of one code. |

## Abuse controls

### A. Cloudflare Turnstile

How Supabase uses it: with CAPTCHA on, Auth refuses sign-up, password login, "send code" and password recovery that lack a valid token. It answers HTTP 400 with error code `captcha_failed`. Session refresh does not need a token, so members who are signed in stay signed in. [INFERENCE: `verifyOtp` needs no token either; T11 checks both.]

**Cloudflare (Owner, T2).** Create a Turnstile widget, mode Managed, with these hostnames and no others: `www.movieclub.club`, `movieclub.club`, and the exact preview host of the branch under test (see "Preview checks"). Do not add `localhost`. The widget gives a site key (public) and a secret key. The secret goes only into the Supabase dashboard and into the Owner's own 1Password. It does not go into the `Mac-Mini` vault: the Mini never needs it, and that vault holds only what the Mini needs.

**Supabase (Owner, T11).** Authentication > Attack Protection (the page is also called Bot and Abuse Protection): enable CAPTCHA protection, provider Turnstile, paste the secret, save. Do this only after the frontend is live with the site key (rollout order, below).

**Vercel (Owner, T2 for Preview, T10 for Production).** Add `VITE_TURNSTILE_SITE_KEY` to Preview when the widget is created, so the preview checks can load the widget. Add it to Production only at T10, after the code has shipped. Leave Development empty. Vite bakes the value into the build, so redeploy afterwards (same rule as the Supabase variables, `production-push.md:742`).

**Frontend (Operator, T3).**

| File | Change |
|---|---|
| `src/composables/useTurnstile.ts` (new) | Exports the site key (`import.meta.env.VITE_TURNSTILE_SITE_KEY`, possibly empty) and a loader that adds `https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit` once. |
| `src/components/auth/TurnstileWidget.vue` (new) | Renders nothing when there is no site key. Otherwise renders the widget (`appearance: 'interaction-only'`, automatic refresh of expired tokens), exposes the token as a model, clears it on expiry or error, and calls `turnstile.remove` on unmount. Exposes `reset()`. |
| `src/vite-env.d.ts` | Declare `VITE_TURNSTILE_SITE_KEY?: string` on `ImportMetaEnv`. |
| `src/stores/user.ts:70-100` | `createAccount(..., captchaToken?)` passes `options.captchaToken` to `signUp` (`:71-73`). `loginEmail(..., captchaToken?)` passes `options: {captchaToken}` to `signInWithPassword` (`:82`). `sendOtp(phone, captchaToken?)` passes it to `signInWithOtp` (`:90`). `verifySmsOtp` (`:95`) stays as is. |
| `src/views/LoginView.vue` | Put the widget in the email form (`:7-17`) and in the first step of the SMS form (`:19-22`), not on the code step (`:23-26`). The two forms are `v-if`/`v-else`, so each mounts its own widget. `logInWithEmail(address, secret)` is also called by the dev picker (`:36,92`), so read the token from component state, not from a new parameter. Disable the submit buttons (`:16,27`) while a site key is set and no token has arrived. After every attempt, in `finally` (`:87-89`), call `reset()`: a token works once, even when the attempt fails. |
| `src/views/SignUpView.vue` | Same widget above the button (`:22`). Pass the token at `:72`. Reset in `finally` (`:78-80`). |
| `src/composables/authMessage.ts` | Add `captcha_failed`: "We couldn’t check that you’re a person. Reload the page and try again." (An old tab open when CAPTCHA turns on gets this error until reloaded.) |
| `vercel.json:7` | The Content Security Policy blocks Turnstile today: `script-src 'self'` and no `frame-src` (it falls back to `default-src 'self'`). Add `https://challenges.cloudflare.com` to `script-src`, and add `frame-src https://challenges.cloudflare.com`. Cloudflare asks for those two directives only. |

Local development: no site key means no widget and no token. The local Auth server has CAPTCHA off (`supabase/config.toml:192-196` is commented out, and stays that way), so nothing changes for `npm run dev`, the seeded logins and the dev picker. To exercise the widget locally, opt in with Cloudflare's test keys: `VITE_TURNSTILE_SITE_KEY=1x00000000000000000000AA` in `.env.development.local`, and in `config.toml` set `[auth.captcha] enabled = true`, `provider = "turnstile"`, `secret = "1x0000000000000000000000000000000AA"`. Do not commit that config change. The test secret rejects real tokens and the real secret rejects test tokens, so never mix them.

### B. SMS

| Setting | Where | Value | Who |
|---|---|---|---|
| Countries | Twilio Console > Verify > Settings > Geo permissions | United States on. Every other country, including the other +1 countries (Caribbean and the rest of the NANP), set to Disable all traffic. Canada only if D5 says so. Safe-list the Owner's number first. Changes apply at once. | Owner |
| Fraud Guard | Twilio Console > Verify > Services > the service Supabase uses > Fraud & Geo Permissions > Channel protection level | On, level Basic (the level Twilio recommends for a mostly North American service). | Owner |
| Spend alerts | Twilio Console, Billing, Usage triggers (menus move; search "usage triggers") | Two triggers on total price: $5 daily and $25 monthly (D9), notify by email. | Owner |
| Supabase SMS limit | Authentication > Rate Limits > "Rate limit for sending SMS messages" | 20 per hour (the default is 30). The limit is for the whole project, so a flood can also lock members out of SMS login for an hour. That is the price of a spend cap. Members can use email login. | Owner |
| Phone provider | Authentication > Sign In / Providers > Phone | On, provider Twilio Verify (already set). | Owner |

Which Twilio Verify service Supabase uses: the Service SID in the same Phone settings panel.

### C. Block new phone accounts (before user created hook)

Why: with the sign-up form email only, a phone account can only come from calling `signInWithOtp` directly. That is exactly the SMS pumping route. A client option (`shouldCreateUser: false`) would not help: the attacker sets their own options. A server hook does.

Design (T4): `private.hook_before_user_created(event jsonb) returns jsonb`, `language plpgsql`, `security definer`, `set search_path = ''`. If `event #>> '{user,app_metadata,provider}'` is `phone` it returns `{"error": {"http_code": 403, "message": "New accounts use an email address. Sign up with email first."}}`. Otherwise it returns `{}`. Grants: `grant usage on schema private to supabase_auth_admin; grant execute on function private.hook_before_user_created(jsonb) to supabase_auth_admin; revoke execute on function private.hook_before_user_created(jsonb) from public, anon, authenticated;`. It lives in `private` so PostgREST never exposes it. The migration only creates the function; enabling the hook is a dashboard action (T12).

Enable (Owner, T12): Authentication > Auth Hooks > Before User Created, type Postgres function, schema `private`, function `hook_before_user_created`. Local: add `[auth.hook.before_user_created]` with `enabled = true` and `uri = "pg-functions://postgres/private/hook_before_user_created"` to `supabase/config.toml` (the commented example is at `:257-260`).

Checks and risks:

- The hook runs in the sign-up path and fails closed: a broken function blocks every new account, and `hook_timeout` is an Auth error code. Keep the body trivial. The pgTAP test covers it.
- [INFERENCE] Hooks are available on every plan. The dashboard page shows whether yours has it.
- [INFERENCE] Auth creates the phone user before it sends the SMS, so the hook stops pumping to unknown numbers before Twilio is called. T13 (P6) checks that a rejected request leaves no row in `auth.users` and shows no Verify log entry. Sign-ups are on, so the check needs no switch change; it needs the hook on (T12) first. Before T12, a test number gets a real SMS.
- [INFERENCE] Users made by the admin API (dashboard > Add user) skip the hook. T13 checks it.
- UX today: the login page opens on the SMS tab in production (`LoginView.vue:55`), and the sign-up link leads to email sign-up. A new email member who comes back and types their phone number would get a second, empty account. With the hook they get the message above instead. Also remember the last method used (`localStorage`) so a member who signs up by email returns to the email tab (T3).

### D. Email

| Setting | Where | Value | Who |
|---|---|---|---|
| Custom SMTP | Authentication > Emails > SMTP Settings | Host, port (465 or 587), user, password and sender from D6. Without it Auth returns `email_address_not_authorized` for anyone outside the Supabase organization, and sends 2 emails per hour project-wide. | Owner |
| Provider DNS | The DNS host of `movieclub.club` | The SPF and DKIM records the provider shows, and a DMARC record. | Owner |
| Email rate limit | Authentication > Rate Limits (shown once SMTP is set) | 30 per hour. | Owner |
| Confirm email | Sign In / Providers > Email | On (prod already has it). Also check Secure email change and Secure password change. | Owner |
| Confirm signup template | Authentication > Emails > Templates | Uses `{{ .ConfirmationURL }}`. Subject and body in plain words. Send a test to a mailbox you control. | Owner |
| Site URL | Authentication > URL Configuration | `https://www.movieclub.club` (already set). | Owner |
| Redirect URLs | same page | `https://www.movieclub.club/**`, `https://movieclub.club/**`, plus one exact preview host while testing. Never `https://*.vercel.app/**` or `*-tyler-douglas-projects.vercel.app` (`production-push.md:451`). | Owner |

Where the code sets the redirect: `SignUpView.vue:72` passes `new URL(path, location.origin).href`. A preview sign-up therefore asks for a preview address. If it is not in the list, Auth falls back to the Site URL and the link lands on production. That is a check, not a bug.

Known gap: there is no "resend confirmation" in the app (`authMessage.ts:5` only tells people to look in the inbox). The Owner can resend from Authentication > Users. A resend button is a later feature. Some mail scanners open links before the member does and spend the single-use token; the error then is `otp_expired`. Watch for it in the Auth logs.

### E. Passwords

- Minimum length 8 on prod is already set. Keep it. Existing passwords keep working.
- Fix the form: `SignUpView.vue:19` says `minlength="6"` and `authMessage.ts:6` says "at least 6 characters". Change both to 8 (T3).
- Local config: set `minimum_password_length = 8` in `supabase/config.toml:171` so local matches prod. The seeded password `movieclub` has 9 characters and the rule only applies when a password is set (T4).
- Leaked-password protection (Sign In / Providers > Email) is Pro only. Turn it on with D7.
- No required-character rules: they add friction, and length plus the leak check is better.

### F. Invite-only gating

| Option | How | For | Against |
|---|---|---|---|
| 1. Open, with controls (recommended) | CAPTCHA, phone block, caps, email confirmation | Keeps "Start a club" and the `/signup` page working. No new moving part in the sign-up path beyond a trivial hook. A no-club account sees no club data, so open sign-up exposes little. | Junk accounts are possible. Monitoring and cleanup are manual. |
| 2. Invite-only by hook | The sign-up form sends `options.data.invite_code` (the join page already has the code: `SignUpView.vue:53-55`). The hook accepts email sign-ups only when `user_metadata.invite_code` matches `clubs.invite_code` (normalized like `join_club`: upper case, letters and digits only, `release_hardening.sql:132`) or a code in a new `private.signup_codes` table that the Owner issues. | Stops junk accounts at the door and protects SMS and email cost fully. | "Start a club" needs a code you hand out, so the landing page promise is false. The hook reads a client-supplied field and hits the database on every sign-up: if it breaks, nobody can sign up (fail closed). Every sign-up now has a code oracle (60 bits, rate limited per IP and by CAPTCHA). The code stays in `raw_user_meta_data` for good. Needs its own tests and UI. |
| 3. Closed | Sign-ups off. The Owner adds each member in the dashboard. Members join by link. | Zero abuse surface. | Not a product: nobody can start a club. Good as the emergency state. |
| 4. Open join, approved club creation | Add `users.can_create_clubs`, default false, and require it in `create_club`. | Keeps junk accounts away from clubs. | The "Start a club" button leads to a dead end. Needs a UI for the request. |

Recommendation: Option 1 now. Escalate in this order when monitoring shows abuse that the controls do not stop: tighten the `create_club` cap, then Option 2 (T15), then Option 3 as the emergency switch. Option 3 is already one dashboard click, so there is nothing to build for it.

### G. Limits on `create_club`

Change (T4): in a new migration, `create or replace function public.create_club(...)` with the same signature and body as `club_rpcs.sql:354-389`, plus, right after the sign-in check (`:375-377`):

```sql
	-- One at a time per account, so two parallel calls cannot both pass the caps below.
	perform 1 from public.users u where u.id = v_uid for update;
	if (select count(*) from public.clubs c where c.created_by = v_uid) >= 5 then
		raise exception 'You have started the most clubs one account can. Ask a club admin for an invite instead.' using errcode = 'PT429';
	end if;
	if (select count(*) from public.clubs c where c.created_by = v_uid and c.created_at > now() - interval '24 hours') >= 2 then
		raise exception 'You started two clubs today. Try again tomorrow.' using errcode = 'PT429';
	end if;
```

`create or replace` keeps the existing grants. `clubs_created_by_idx` already exists (`20261128000000_multi_club.sql:87`). The error text shows as is in `Onboarding.vue:111`. `PT429` becomes HTTP 429 in PostgREST, the same way `PT404` is used in `join_club`. The numbers are D4.

The invite-code oracle (audit finding 8) stays unlimited per account. At 12 characters that is out of reach, so no limiter now. It matters only while the migrated club has its 8-character code: T1 requires the regenerate.

### H. Edge Functions and the TMDB quota

- **Now (T5).** In `supabase/functions/tmdb/index.ts`, after the `getUser` check (`:158-159`), and in `supabase/functions/letterboxd-sync/index.ts` after its own (`:146-156`), refuse accounts with no active membership: `user.from('club_members').select('club_id', {count: 'exact', head: true}).eq('user_id', identity.user.id).eq('active', true)`, on the caller's own client so row security applies (`club_members_select_member` lets a member read their own membership). Put the check in `supabase/functions/_shared/` and use it from both. Answer 403 with "Join a club first." Redeploy both functions (command at `production-push.md:468`). Cost: a no-club account can no longer sync Letterboxd from the profile page; they can after they join.
- **Later, on a trigger.** A per-user limiter (`private.edge_calls`, `public.allow_edge_call`, audit finding 10: 60 per hour for `movie` and `match`, 10 per hour for sync). Build it when any of these happens: TMDB answers 429 or bans the token, Edge invocations pass about a quarter of the plan's quota in a month, or one member makes more than 500 calls in a day. Until then CAPTCHA, the account cap and the membership gate keep the price of a call high enough. This is the one control the plan postpones, on purpose.

### I. Other Auth switches to confirm (T1, T8)

Authentication > Sign In / Providers: Anonymous Sign-Ins off, Manual Linking off, no OAuth provider on, Email on, Phone on. Authentication > Sessions: nothing to change.

## Tests

| What | How | Pass when |
|---|---|---|
| Database | New `supabase/tests/signup_controls.test.sql` (pgTAP, same shape as `release_hardening.test.sql`, rolls back). Run `supabase test db`. | Passes, with these cases below. |
| Frontend | The repo has no unit-test runner and this plan does not add one. `npx vue-tsc -p tsconfig.app.json --noEmit` and `npm run build`, then the preview checks. | Both exit 0. |
| Auth integration | Preview checks, then CAPTCHA checks (T11) and the account checks on production (T13). | Every row passes. |

Cases for `signup_controls.test.sql` (fixtures built inside the test, like `release_hardening.test.sql:14-21`):

1. The hook returns the 403 error for provider `phone`, `{}` for `email`, and `{}` when the provider is missing.
2. `supabase_auth_admin` can run the hook; `anon` and `authenticated` cannot (`has_function_privilege`).
3. `create_club` for one account: five succeed, the sixth raises `PT429`. Another account is not affected.
4. Two clubs in 24 hours succeed, the third raises `PT429`. After `update public.clubs set created_at = now() - interval '2 days'` (as `postgres`) the next one succeeds.
5. A no-club account sees 0 rows in `clubs`, `club_members`, `seasons`, `polls`, `poll_options`, `poll_votes`, `club_sessions`, `rsvps`, `sleep_log`, and in `users` sees only itself, while a populated club exists. `club_invite_preview('NOSUCHCODE')` returns no rows. This is the "nothing club-scoped" guarantee that opening sign-ups depends on: `rls_and_rpcs.test.sql` exercises that account only for `join_club` (`:64-75,759-764`). Do not assert that `movies` is readable: that is a contract we may change.
6. `create_club` still returns the new club with the caller as admin (the existing assertion at `rls_and_rpcs.test.sql:83-94` keeps covering it).

After it runs, update the count in the "Local tests" paragraph of `production-push.md` (line 857).

### Preview checks (manual)

A preview talks to the production project, so everything here is real. Use plus-addressed mailboxes you control (Auth refuses `example` and test domains: `email_address_invalid`), a disposable club, and delete everything afterwards (step 11 has the club delete statement, `production-push.md:607-609`).

Sign-ups are on, so the account checks (P2, P3, P4, P6, P10) can run now: first on the preview host, then on the production host in T13. A preview talks to production data either way, so keep every test account and club disposable. P6 sends a real SMS to a number with no account until the hook is on (T12), so run it only with a US number you own, after phase 0 is done. P1, P5, P7, P8 and P9 can run on the preview at any time. The redirect list already holds the production host.

Preview host: Vercel names the branch alias `moveclub-git-<branch>-tyler-douglas-projects.vercel.app`. For a branch called `signup-controls` that is `https://moveclub-git-signup-controls-tyler-douglas-projects.vercel.app`. Before testing add that exact host to the Supabase redirect list (`https://moveclub-git-signup-controls-tyler-douglas-projects.vercel.app/**`) and to the Turnstile hostnames, and set `VITE_TURNSTILE_SITE_KEY` for Preview. Previews ask for a Vercel sign-in, so the Owner runs the browser checks. Remove both entries when done (`production-push.md:664`).

| # | Check | Expect |
|---|---|---|
| P1 | Open `/login` (email tab and SMS tab) and `/signup`. | The widget loads (visible only if Cloudflare asks). No Content Security Policy error in the console. |
| P2 | Sign up by email with a plus address. | "Check your email". The email comes from the custom sender within a minute. The link lands on the preview host, not production, and you are signed in and sent to onboarding. |
| P3 | As that no-club account open `/club`. | Redirect to `/onboarding`. `/profile` and `/notifications` load. |
| P4 | Start a disposable club, then join it from a second account through `/join/<code>`. | Both are members. The join page shows the club name and size. |
| P5 | Log in by SMS as an existing member (the Owner's phone), then enter the code. | Success. The code step needs no second widget. |
| P6 | On the SMS tab enter a number that has no account. | The hook's sentence appears. The Operator confirms `q <<< "select count(*) from auth.users where phone = '<digits>'"` prints 0 and that Twilio Verify logs show no send. (Needs the hook on: T12. Before T12, use a US number you own, since it gets a real SMS.) |
| P7 | Log in by email with a wrong password. | "That email and password don’t match." (`authMessage.ts:2`). This proves the token passes through. |
| P8 | With CAPTCHA on, load `/login` and wait over five minutes before submitting. | The widget refreshes itself, and submit works. |
| P9 | Call `tmdb` (search a film) as a member, then as a no-club account. | Member: results (at T9). No-club: "Join a club first." (after P2 makes a no-club account). |
| P10 | Delete the test users in Authentication > Users and the disposable clubs. | Counts back to what they were. |

### Checking that CAPTCHA is enforced (Operator, after T11)

Read the publishable key from the production build or Vercel (it is public) into `KEY`. Every request below must be refused before any account, SMS or email is created. Run these only after CAPTCHA is on (T11): sign-ups are on now, so until then the sign-up and code requests would create real accounts and send real SMS.

```sh
API=https://pfzjqlnqszkkvaqonyge.supabase.co
post() { curl -s -X POST "$API/auth/v1/$1" -H "apikey: $KEY" -H 'Content-Type: application/json' -d "$2" | jq -c '{status: .code, error_code: .error_code, msg: .msg}'; }

# Request bodies are JSON; `post` prints the Auth error code of each answer.
post signup '{"email":"captcha-check@movieclub.club","password":"a-long-enough-password"}'
post otp '{"phone":"+15555550100"}'
post 'token?grant_type=password' '{"email":"captcha-check@movieclub.club","password":"wrong-password-here"}'
post 'token?grant_type=password' '{"email":"captcha-check@movieclub.club","password":"wrong-password-here","gotrue_meta_security":{"captcha_token":"not-a-real-token"}}'
post verify '{"type":"sms","phone":"+15555550100","token":"000000"}'
```

Expected: the first four answer `captcha_failed` ("captcha protection: request disallowed"). The last is refused for its own reason (an expired or invalid code), not `captcha_failed`: that confirms verification needs no token [INFERENCE]. Then confirm in the UI that a signed-in member's session still refreshes (the Owner stays logged in across the switch). Before T11, run only the third request: it answers `invalid_credentials`, which shows the test can tell the two apart. The others would create an account or send an SMS.

## Rollout order

The order matters: with CAPTCHA on and a frontend that sends no token, every login and sign-up fails (`production-push.md:455`).

| Phase | Tasks | Effect on members |
|---|---|---|
| 0. Do now (no code) | U1 to U4 above, then T1 | None for email members. SMS from outside the United States stops. A flood can lock SMS login for an hour. |
| 1. Prepare in parallel | T2, T7, T8 (dashboards, Owner) and T3, T4, T5 (code, Operator) | None. SMTP applies as soon as it is saved. |
| 2. Ship code | T9: PR, preview checks, merge, database push, functions deploy | None. The hook function exists but is off. The new frontend has no site key in production yet, so it shows no widget and sends no token. |
| 3. Hook on | T12, right after T9 and before T10 | None for existing members: the hook runs only when an account is created [INFERENCE]. New phone-only accounts are refused. |
| 4. Frontend knows the site key | T10: Vercel variable, redeploy production, check the widget on production | The widget appears. CAPTCHA is still off, so tokens are ignored. |
| 5. CAPTCHA on | T11 | Logins and sign-ups now need the token. |
| 6. Account checks | T13: prove the account paths on production | Sign-ups stay on. Nothing changes for members. |

Sign-ups are on now, so the runbook's step 4c (switch them off) does not apply to this plan. If they are off for any reason, keep them off until phase 5 has passed: an account made before CAPTCHA and the hook would skip both.

## Rollback

Switch the dashboard side off first, then the code. Each row is independent.

| Problem | Undo | Time |
|---|---|---|
| Logins or sign-ups fail with `captcha_failed` for everyone (Cloudflare down, wrong secret, hostname missing) | Authentication > Attack Protection: turn CAPTCHA off. The frontend keeps sending tokens and Auth ignores them. | Seconds |
| Sign-ups are refused with the hook's error or a hook timeout | Authentication > Auth Hooks: turn the hook off. | Seconds |
| An abuse wave | Authentication > Sign In / Providers: Allow new users to sign up off (Option 3). Logins continue. | Seconds |
| Twilio cost or blocked members | Twilio: change Geo permissions or the Fraud Guard level, or safe-list a number. | Seconds |
| SMS login locked by the project limit | Raise the SMS limit, or use email login. | Seconds |
| Emails fail | Switch SMTP off to fall back to the built-in sender (2 per hour), or fix the provider. | Minutes |
| The frontend change is faulty | CAPTCHA off first, then Vercel > Deployments > roll back, or fix forward. The database is not tied to the frontend change. | Minutes |
| The migration is faulty | Fix forward with a new migration that restores the previous `create_club` body (`club_rpcs.sql:354-389`). Turn the hook off before dropping `private.hook_before_user_created`. Never edit an applied file. | Minutes |

## Monitoring

There is no alert in Supabase for abuse: Twilio's emails (Fraud Guard, usage triggers) are the only push signals. Check the rest by hand: twice a day for the first two days after phase 6, then weekly.

| Signal | Where | Normal | Act when |
|---|---|---|---|
| Auth errors by code | Supabase dashboard > Logs > Auth (filter on `captcha_failed`, `over_sms_send_rate_limit`, `over_request_rate_limit`, `over_email_send_rate_limit`, `otp_expired`, `hook`) | A few `captcha_failed` | A burst of `captcha_failed` from one address is the CAPTCHA working. A burst of `over_*` codes means the limits are being hit: check for lockout, then see the next rows. |
| Sign-ups per day | `q` below | Single digits | More than 20 in a day: tighten, or Option 2 or 3. |
| Unconfirmed accounts | `q` below | Under a quarter of the sign-ups | Many unconfirmed from one email domain: block that domain in the hook. Delete the old ones (below). |
| Clubs per day, creators with 3 or more | `q` below | A few | Lower the cap. |
| SMS cost and fraud | Twilio Console > Monitor > Insights > Verify > Fraud, and Verify logs > Blocked Verifications | Cents, with a few blocked attempts | Any spend alert email. Then check the countries in the logs and tighten Geo permissions. |
| TMDB | The TMDB account's API usage page, and Edge Function logs | Well under the limit | 429 answers: build the limiter (H). |
| Storage size | `q` below | Small | Growing by more than 1 GB: add the upload membership rule. |
| Project health | `rel supabase issues --remote --type health` and `--type security` | No elevated errors | Anything about `anon`, RLS, or a mutable `search_path`. |

Queries (aggregate only, no emails or phone numbers, safe for `q`, which saves its output):

```sh
q <<'SQL'
select date_trunc('day', created_at)::date as day, count(*) as accounts,
       count(*) filter (where email_confirmed_at is null and phone_confirmed_at is null) as unconfirmed,
       count(*) filter (where phone is not null) as phone_accounts
from auth.users where created_at > now() - interval '14 days' group by 1 order by 1 desc
SQL

q <<'SQL'
select date_trunc('day', created_at)::date as day, count(*) as clubs, count(distinct created_by) as creators, max(per_creator) as most_by_one
from (select c.*, count(*) over (partition by created_by) as per_creator from public.clubs c) c
where created_at > now() - interval '14 days' group by 1 order by 1 desc
SQL

q <<'SQL'
select count(*) as no_club_accounts_older_than_a_day
from public.users u
where u.created_at < now() - interval '1 day'
  and not exists (select 1 from public.club_members m where m.user_id = u.id and m.active)
SQL

q <<'SQL'
select bucket_id, count(*) as objects, pg_size_pretty(sum((metadata ->> 'size')::bigint)) as size
from storage.objects group by 1 order by 1
SQL
```

Cleanup of abandoned sign-ups (Operator, with `pg`): accounts that never confirmed for a week. Read the count first and let the Owner agree to it.

```sh
q <<< "select count(*) from auth.users where email_confirmed_at is null and phone_confirmed_at is null and created_at < now() - interval '7 days'"
pg -c "delete from auth.users where email_confirmed_at is null and phone_confirmed_at is null and created_at < now() - interval '7 days'"
```

[INFERENCE] The delete cascades to `public.users` (check the foreign key with `\d public.users` before the first run). A scheduled job (pg_cron is on) can do this later.

## Tasks

Do them in the rollout phases above. "Done when" is the acceptance test.

| # | Task | Who | Where | Done when |
|---|---|---|---|---|
| T1 | Record the current Auth state and check the preconditions. | Owner, Operator | Dashboard (read-only); `q` | The notes list: plan (Free or Pro), sign-up switch, providers, SMS provider, SMS and email rate limits, SMTP host or "built-in", password minimum (8), anonymous sign-ins (off), Site URL, redirect list, CAPTCHA (off). Step 10 of the runbook passed. `q <<< "select count(*) from pg_policies where schemaname = 'public' and policyname like '%authenticated_all'"` prints 0, and `finalize_poll_close` is gone. The migrated club's code has 12 characters (regenerate it on the Admin page; step 10 shows the lengths). No `@local.test` accounts (`production-push.md:200,217`). |
| T2 | Create the Turnstile widget. | Owner | Cloudflare dashboard; Vercel Settings > Environment Variables (Preview only) | Managed widget with exactly the hostnames of section A (the preview host of the branch under test included). Site key sent to the Operator in chat (it is public) and set as `VITE_TURNSTILE_SITE_KEY` for Preview. The secret is in the Owner's 1Password only, not in chat and not in the `Mac-Mini` vault. |
| T3 | Frontend: CAPTCHA, 8-character form, CSP, remembered login tab. | Operator | Files in section A and E; `src/stores/user.ts`, `LoginView.vue`, `SignUpView.vue`, `authMessage.ts`, `vercel.json`, `src/vite-env.d.ts`, the two new files; `README.md:98-99,179` and `docs/new-machine.md:44-54` (note that `VITE_TURNSTILE_SITE_KEY` is Vercel only and unset locally) | `npx vue-tsc -p tsconfig.app.json --noEmit` and `npm run build` exit 0. Locally no widget shows and the seeded logins work. With the Cloudflare test key and the local opt-in, the widget passes and login works. Both `minlength` and the message say 8. `LoginView` reopens on the tab last used. The built `dist` has no secret and no `service_role`. |
| T4 | Migration `supabase/migrations/20261214000000_signup_controls.sql`, tests and local config. | Operator | New migration (hook function, grants, `create_club` caps); `supabase/tests/signup_controls.test.sql`; `supabase/config.toml` (`minimum_password_length = 8`, the local hook block) | `supabase test db` passes, including every case in "Tests". `supabase db lint` shows only the known false positive. |
| T5 | Edge Functions: members only. | Operator | `supabase/functions/_shared/` (new helper), `tmdb/index.ts:158-159`, `letterboxd-sync/index.ts:146-156` | A call with no token still answers 401. A no-club account gets 403 "Join a club first." A member gets results. Checked in P9 after deploy. |
| T6 | Twilio: geo permissions, Fraud Guard, usage triggers. **Phase 0, now (U1 to U3).** | Owner | Twilio Console (section B) | Geo permissions list shows United States only (plus Canada if D5 says so) as allowed. Fraud Guard is on. Two usage triggers exist. The Owner can still log in by SMS (safe list, then test). |
| T7 | Email: SMTP, DNS, template, redirect list. | Owner | Supabase dashboard and the DNS host (section D) | A test sign-up email arrives from the new sender, passes SPF and DKIM in the mailbox's "show original", and its link opens the host named by `emailRedirectTo`. Email rate limit is 30 per hour. |
| T8 | Supabase Auth settings: SMS limit (**phase 0, now: U4**), anonymous and linking off, password minimum. | Owner | Authentication > Rate Limits; Sign In / Providers | SMS limit 20 per hour. Anonymous sign-ins off. Password minimum 8. Leaked-password protection on if D7 is Pro. |
| T9 | Ship the code. | Operator, Owner | Branch `signup-controls`, pull request to `main`; the runbook's rules (`rel`, never `config push`) | Preview checks P1, P5 and P7 pass, and P9 passes as a member. `rel supabase db push --remote --dry-run --skip-vault` lists exactly the one new migration; the push exits 0. `rel supabase functions deploy tmdb letterboxd-sync --remote=pfzjqlnqszkkvaqonyge --use-api --no-verify-jwt --yes` exits 0, and both still answer 401 without a token (`production-push.md:487-488`). `rel supabase issues --remote --type security` shows nothing new. Merge, wait for the production deploy. |
| T10 | Site key in Vercel Production, redeploy, check production. | Owner, Operator | Vercel Settings > Environment Variables (Production) | The production page has the widget on `/login` and `/signup`, no console errors. CAPTCHA is still off in Supabase, and logging in still works. |
| T11 | Turn CAPTCHA on and prove it. | Owner, Operator | Supabase dashboard > Authentication > Attack Protection | Provider Turnstile, secret saved. The negative checks above give the expected answers. Log in by email and by SMS on production as an existing member (P5). The Owner's open session keeps working. |
| T12 | Turn the hook on. **Phase 3: right after T9, before the CAPTCHA steps.** | Owner | Authentication > Auth Hooks | The hook is saved and listed as enabled, schema `private`, function `hook_before_user_created`. Existing members still log in by SMS and email. Proved in T13 (P6). |
| T13 | Prove the account paths on production. Sign-ups stay on. | Owner, Operator | Sign In / Providers > Allow new users to sign up (leave on); runbook step 13 item 1 | The switch is on. P2, P3, P4, P6, P9 (no-club) and P10 pass on the production host `https://www.movieclub.club`. If admin-created users matter, add a test user in the dashboard and confirm it is created. The first dashboard check after one day shows normal numbers in the monitoring table. Share the club link after those checks, if it is not already shared. |
| T14 | Update the runbook. | Operator | `docs/production-push.md`: CAPTCHA row of step 5 (`:455`), step 13 item 1 (`:641`), follow-ups (`:665`), "Local tests" (`:857`) | Each now points here and no longer says CAPTCHA is blocked or still to plan. Test count is the current one. |
| T15 | Only if D1 is invite-only: gate sign-ups by invite code. | Operator, Owner | `SignUpView.vue:72` and `stores/user.ts:71-73` (send `options.data.invite_code`); extend the hook in a new migration; `private.signup_codes` if wanted; tests | The hook refuses an email sign-up with no valid code and accepts one with a club code. `/signup` explains where to get a code. The landing page "Start a club" text is changed to match. |

Stop and ask if: a Turnstile hostname would need a wildcard, CAPTCHA enforcement cannot be shown by the negative checks, the hook is not available on the plan, or step 10 of the runbook has an open item.
