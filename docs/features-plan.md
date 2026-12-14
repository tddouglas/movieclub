# Movieclub: all flagged features (HANDOFF steps 3–4 + backend)
## Decisions made after the plan

- **Tone colors:** option C. A type card uses the film's own dominant color darkened: same hue, lightness 0.17, saturation capped at 0.55 (`src/components/film/tone.ts`). The server-side `tone` fallback is `ink` for saturation < 0.25, otherwise the nearest of red, gold or teal (`supabase/functions/_shared/tmdb.ts`).
- **Admin sending on someone's turn:** the ballot goes out as the current nominator's picks and the rotation advances. The nominator gets `ballot_open` with `sent_by_name`; the sending admin gets no notification. Other members get `ballot_open` as usual.
- **Profile photos:** upload a photo, cropped to a 512 px square. Or paste a Letterboxd avatar image URL; only the host `a.ltrbxd.com` is allowed, and the function never fetches profile pages. Photos are visible only to clubmates. The RPCs `set_my_headshot` and `clear_my_headshot` return the old file names, and the caller deletes them through the Storage API.
- **Local login:** in DEV, the login page shows email plus a one-click "Log in as…" list of the seed accounts, and no SMS. Production is unchanged.
- **Times:** always "Friday at 8", with no AM/PM.
- **Local Supabase API port:** 54331 (`api.port` in `supabase/config.toml`), because 54321 collided with macOS usbmuxd.
- **Vote secrecy:** UI-only.
- **Phone tabs:** Club, Ballot, Schedule, Stats.
- **Function JWT check:** `verify_jwt = false` for `tmdb` and `letterboxd-sync` (`supabase/config.toml`), because local GoTrue issues ES256 JWTs that the gateway rejects. Each function calls `auth.getUser` itself and returns 401 without a user.

Repo: `/Users/tyler/Documents/dev/Website/movieclub` (Vue 3 + Vite 6 + Tailwind 3 + Pinia + Supabase). Design handoff: `~/Downloads/movieclub/design-handoff/` (`HANDOFF.md`, `reference/*.html` = exact markup per screen/component).

Design system already in place: tokens (`src/styles/tokens.css`, `--mc-*`), Tailwind preset (`tailwind.preset.js`: `mc-*` colors, `font-display`, `text-title|film-title|meta|…`, `rounded-frame|control|sheet|pill`, `shadow-halation|vote-ring|feature-ring|overlay`, `duration-fade|fade-slow|dissolve`), primitives in `src/styles/components.css` (`.mc-btn*`, `.mc-input`, `.mc-field-label`, `.mc-error`, `.mc-seg*`, `.mc-navlink`, `.mc-tabbar`, `.mc-tab`, `.mc-cue`, `.mc-icon-btn`), `MovieClubIcon.vue` (23 icons), `MovieClubWordmark.vue`, `MovieClubButton.vue` (`variant`, `size`).

Historical build plan; the codebase is the source of truth.

## User decisions (final)
| Topic | Decision |
|---|---|
| DB during build | Local Supabase in Docker, schema from a read-only dump of prod. Migrations written to `supabase/migrations/`; Tyler pushes to prod himself. |
| Clubs | Full multi-club. First-time users (no memberships) go through onboarding: start a club or join one. A user can belong to several clubs and switch between them. Existing data becomes one club named **"THE Movie Club"**; active users become members, `users.admin` → club `admin` role. |
| Vote secrecy | **UI-only.** Until the ballot closes, the UI hides counts and who-voted-for-what; it shows only who has voted. No RLS-level hiding of votes. |
| Notifications | In-app only: bell + unread feed. |
| Letterboxd | Reviews from the member's public RSS feed (`https://letterboxd.com/<user>/rss/`). Watchlist from an uploaded Letterboxd CSV export (`watchlist.csv`). |
| Nav | Handoff tabs: **Club, Ballot, Schedule, Stats**. Club History + Members fold into Club and Stats. |
| TMDB | `TMDB_READ_TOKEN` in `supabase/functions/.env` locally (Mac Mini: `supabase/functions/.env.mini` via `op-mini`) and `supabase secrets` in production; used only by an Edge Function. |
| Rotation | Random rotation per club, admin can reorder/reshuffle. |
| Fell asleep | Any member can log it for anyone; the logger or the subject can delete it. |
| Deadlines | Ballots auto-close at `closes_at` via pg_cron; nominator/admin can close early. |
| Vote confirm | Pick, then "Lock in my vote". After locking in, a ghost "Change my vote" stays available until close. |
| Ties | At close, a tie leaves the ballot closed with no winner; the nominator (or a club admin) breaks it from the result screen; members get notified. |

## Data model contract
Names are binding.

- `clubs(id uuid pk, name text not null, invite_code text unique not null, timezone text not null default 'America/New_York', screening_weekday smallint null /*0=Sun*/, screening_time time null, default_location text null, voting_hours int not null default 48 /*ballot open→closes_at*/, created_by uuid → users, created_at)`
- `club_members(club_id → clubs, user_id → users, role text check in ('admin','member') default 'member', joined_at timestamptz default now(), active bool default true, rotation_position int null, club_title text null, pk(club_id,user_id))`
- `users` (existing) + `letterboxd_username text null` (backfilled by parsing `letterboxd_name` URLs). `users.admin`, `users.active`, `club_title`, `ordering` migrate into `club_members` and are then dropped (clean cutover; update every reader).
- `seasons` + `club_id not null`.
- `movies` (global catalog) + `tmdb_id int unique null, runtime_minutes int null, backdrop_path text null, poster_path text null, overview text null, dominant_color text null /*#rrggbb*/, tone text null check in ('red','gold','teal','ink')`.
- `polls` + `club_id not null, closes_at timestamptz null, note text null, winning_option_id uuid null → poll_options`; existing `active`, `closed_at` (= voting closed), `nominator_id`.
- `poll_options` + `movie_id uuid null → movies, position int not null default 0`.
- `poll_votes` unchanged (one row per user per poll; changing vote = update or delete+insert).
- `club_sessions` + `club_id not null, reel_number int not null /*1..n per club by date, assigned by trigger*/, screening_at timestamptz null, location text null`. A session is created when a ballot is sent (`poll_id`, `screening_at`, `location`, `date`), `winning_movie_id` set when the winner is decided. Legacy sessions backfilled with reel numbers by date.
- `rsvps(session_id → club_sessions, user_id → users, status text check in ('going','maybe','cant'), updated_at, pk(session_id,user_id))`.
- `sleep_log(id, session_id → club_sessions, user_id /*who fell asleep*/, logged_by, created_at, unique(session_id,user_id))`.
- `reviews(id, user_id, movie_id → movies, rating numeric(2,1) null, body text null, watched_on date null, source text default 'letterboxd', source_url text unique, created_at)`.
- `watchlist_items(user_id, movie_id → movies, added_on date null, source text default 'letterboxd_csv', pk(user_id,movie_id))`.
- `notifications(id, user_id, club_id, kind text /*ballot_open|ballot_closing|winner|tie_break|your_turn|rsvp_reminder*/, payload jsonb, created_at, read_at timestamptz null)`; realtime-published.
- Attendance view `session_attendance(club_id, session_id, user_id, attended bool)`: RSVP `going` for sessions with any RSVP; legacy sessions fall back to the existing vote-derived rule.
- RPCs (all `security definer`, `search_path=public`, membership-checked, `EXECUTE` revoked from `anon`):
  - `create_club(name, timezone, screening_weekday, screening_time, default_location) returns clubs` — creator becomes `admin`, rotation position 1.
  - `join_club(invite_code) returns clubs` — idempotent.
  - `regenerate_invite_code(club_id)`, `shuffle_rotation(club_id)`, `set_rotation(club_id, user_ids uuid[])` — admin only.
  - `current_nominator(club_id) returns uuid` — next member in rotation after the most recent ballot's nominator.
  - `send_ballot(club_id, note, closes_at, screening_at, location, movie_ids uuid[]) returns polls` — caller must be `current_nominator` or admin; 1–4 films; creates poll + options (position = array order) + session; notifies members.
  - `cast_vote(poll_id, option_id)` — rejects after `closes_at`/close; upsert.
  - `close_ballot(poll_id)` — nominator/admin; sets `closed_at`; sets winner if no tie; notifies.
  - `break_tie(poll_id, option_id)` — nominator/admin; only among tied top options.
  - `close_due_ballots()` — called by pg_cron every minute; also queues `ballot_closing` notifications ~24 h before `closes_at` once.
  - `member_stats(club_id, user_id) returns jsonb` — separate migration.
- RLS enabled on **every** public table: rows visible to members of the row's club; profile rows visible to users sharing a club; writes only through RPCs or own-row policies (`rsvps`, `reviews`, `watchlist_items`, `sleep_log`, `notifications.read_at`). Clubs/invites: a club row is readable by its members; `join_club` handles invite lookup.
- Generated types regenerated to `src/database/supabaseTypes.ts` (`supabase gen types typescript --local`).

## Shared frontend contracts
- **Club store** `src/stores/club.ts`: `useClubStore()` → `clubs: Club[]`, `currentClubId`, `currentClub`, `membership` (`role`, `rotation_position`…), `isAdmin`, `members` (with profiles), `load()`, `switchClub(id)` (persisted in `localStorage['mc.currentClubId']`), `refresh()`. Every club-scoped query filters by `currentClubId`.
- **Toasts** `src/composables/useToast.ts` + `src/components/movieClubUI/MovieClubToaster.vue`: `const toast = useToast(); toast.show(message: string, opts?: { tone?: 'neutral'|'going'|'danger', action?: { label: string, onClick: () => void } })`. Mounted once in `App.vue`. Replace every `alert()` in the app.
- **Signature components** in `src/components/film/`: `BallotCell.vue`, `TypeCard.vue`, `TitleCard.vue`, `FilmStrip.vue`, `ColorScript.vue`, `StatRow.vue`, `SubtitleReview.vue`, `NominatorNote.vue`, `VoteStatus.vue`, `FilmStill.vue` (letterboxed TMDB image with grain + credit, falls back to TypeCard); in `src/components/movieClubUI/`: `MovieClubAvatar.vue`, `MovieClubChip.vue`, `RsvpSegmented.vue`, `MovieClubSheet.vue` (modal sheet). Props take plain view-model types from `src/types/film.ts` (`FilmVM { id, title, year?, director?, runtimeMinutes?, backdropPath?, posterPath?, tone? }`, `MemberVM { id, name, headshotUrl? }`), never Supabase rows, so they don't depend on the schema.
- **TMDB client** `src/composables/useTmdb.ts`: `searchFilms(q)`, `ensureMovie(tmdbId) → movies row`, `matchWatchlist(rows)`, `imageUrl(path, size)`.
- **Routes** (binding paths):

| Path | View file | Auth |
|---|---|---|
| `/` | `src/views/Landing.vue` (logged-in → redirect `/club`) | public |
| `/login`, `/signup` | existing | public |
| `/join/:code` | `src/views/JoinClub.vue` | public → auth |
| `/onboarding` | `src/views/Onboarding.vue` | auth |
| `/club` | `src/views/ClubHome.vue` (club overview, members w/ join dates, history list) | auth+club |
| `/ballot` | `src/views/BallotVote.vue` | auth+club |
| `/ballot/:pollId/result` | `src/views/BallotResult.vue` | auth+club |
| `/nominate` | `src/views/NominateYourTurn.vue` | auth+club |
| `/nominate/pick` | `src/views/NominatePick.vue` | auth+club |
| `/nominate/review` | `src/views/NominateReview.vue` | auth+club |
| `/schedule` | `src/views/Schedule.vue` (next screening, RSVP, add to calendar, coming-up rotation) | auth+club |
| `/stats`, `/stats/:userId` | `src/views/MemberStats.vue` | auth+club |
| `/profile` | `src/views/Profile.vue` (name, Letterboxd username + sync, watchlist CSV upload) | auth |
| `/notifications` | `src/views/Notifications.vue` | auth |
| `/admin` | `src/views/AdminPage.vue` (club settings, invite link, members/roles, rotation order/shuffle, "Match past films with TMDB") | auth+club admin |

  Obsolete after cutover (delete, update references): `Home.vue`, `Nominations.vue`, `ClubHistory.vue`, `ClubMembers.vue`, `MeetingSchedule.vue`, `NotFound.vue` "under construction" route, `PollCRUD.vue`, `PollUpdate.vue`, `PollHistory.vue`, `SelectionOrder.vue`, `usePollCreation.ts`, `usePollUpdate.ts`, legacy charts if Stats replaces them.
- **Edge Functions** (Deno, `supabase/functions/`): `tmdb`: actions `search`, `movie` (upsert into `movies` with runtime, director from credits, backdrop/poster, dominant color + nearest tone from the w300 backdrop), `match` (title+year list → tmdb ids), `match_missing` (admin: backfill legacy `movies` of a club). `letterboxd-sync`: fetch RSS for the caller's `letterboxd_username`, upsert movies via TMDB id in the feed (`tmdb:movieId`) and `reviews`. Local secrets in `supabase/functions/.env` (gitignored) containing only `TMDB_READ_TOKEN`.
