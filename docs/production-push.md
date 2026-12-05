# Production push

Checklist for shipping the multi-club release to the production Supabase project (`pfzjqlnqszkkvaqonyge`) and Vercel. Run the steps in order. Keep steps 3 to 6 close together: the old frontend breaks as soon as the migrations land.

Review findings and the data-step NOTICEs: `docs/backend-review.md`. Feature decisions: `docs/features-plan.md`.

## Before you start

- Branch to ship: `design-system-multiclub`, merged into `main` in step 6.
- Prod already has the baseline and the three earlier migrations applied, but has no recorded migration history. Step 2 records them.
- Local checks passed: `supabase test db` (287 tests in 8 files; see the note under "Local tests").

## Steps

| # | Step | Command or action | Notes |
|---|---|---|---|
| 1 | Back up | `supabase db dump --linked -f backup-schema.sql` and `supabase db dump --linked --data-only -f backup-data.sql`. Also take a dashboard backup. | The default dump is schema only. The data-only dump is needed to restore data. Keep both files out of the repo. |
| 2 | Record existing migrations | `supabase migration repair --linked --status applied 20260515000000 20260516000000 20260516000001` | Prod has these applied but no history. Without this, `db push` tries to apply them again. |
| 3a | Dry run | `supabase db push --linked --dry-run` | Expect `20261128000000` to `20261128000005` and nothing else. Stop if anything else is listed. |
| 3b | Push | `supabase db push --linked` | Never add `--include-seed`. The old frontend breaks from this point until step 6. |
| 4 | Deploy functions | `supabase functions deploy tmdb letterboxd-sync` | `verify_jwt = false` for both in `supabase/config.toml`. Each function checks the token itself with `auth.getUser` and returns 401 without a user. |
| 5 | Set the TMDB secret | `supabase secrets set TMDB_READ_TOKEN=<TMDB v3 read token>` | Use the value from your password manager. Do not paste it into chat or commit it. |
| 6 | Ship the frontend | Merge `design-system-multiclub` into `main`. Vercel deploys `main` to production automatically. | Do this right after step 3b. |
| 7 | Allow the redirect | Supabase dashboard: Authentication > URL Configuration. Add the site URL to the redirect allow-list. | Without this, login redirects fail. |
| 8 | Get the join link | In the Supabase SQL editor: `select invite_code from clubs;` Share `https://<site>/join/<code>`. | The invite code is 8 characters. Regenerate from the Admin page if it leaks. |
| 9 | Match old films | On the Admin page, run "Match past films with TMDB". | Backfills TMDB ids and runtimes for legacy movies. |

## Context for each step

**Step 1, backup.** `supabase db dump` without `--data-only` writes schema only. The rollback in "If something goes wrong" needs the data file as well.

**Step 2, migration history.** Versions `20260515000000`, `20260516000000` and `20260516000001` are the remote baseline and the two earlier migrations. They are already in prod's schema, so only the history row is missing.

**Step 3, push.** The four new migrations (`20261128000000` to `20261128000005`) run in order. Transactions are per file: if `000003` fails, `000000` to `000002` stay committed, and `000004` waits for the next push. The data step in `000000` migrates legacy data into THE Movie Club (see the NOTICEs below).

**Step 4 and 5, functions and secrets.** The `tmdb` function needs `TMDB_READ_TOKEN` at runtime, so deploy the function and set the secret before using the Admin page.

**Step 6, frontend.** Vercel builds `main`. The old frontend reads tables and columns that the migration removed (`users.admin`, `users.ordering`, etc.), so it fails until this deploy is live.

**Step 7, redirects.** Local redirects are set in `supabase/config.toml`. Production needs the same URL added in the dashboard.

**Step 8, invite link.** Each club gets its own code. Members join at `/join/<code>`.

**Step 9, TMDB match.** Legacy movies have no TMDB id. The admin action fills them in.

## Expected NOTICEs from the data step

Step 3b prints the data step's NOTICEs. These are the messages to expect (see `docs/backend-review.md` for meaning):

| NOTICE | Expected on prod |
|---|---|
| `set Tyler as the nominator of the "Final Marcy movie club" poll` | Yes, if exactly one user is named Tyler. |
| `% users are named Tyler; set the nominator ... by hand` | Only if not exactly one Tyler. Then run `update public.polls set nominator_id = '<user id>' where question = 'Final Marcy movie club' and nominator_id is null;` by hand. |
| `% polls have no nominator_id; check current_nominator before the first ballot` | Yes, for legacy polls other than the Final Marcy poll. |
| `removed % duplicate club_sessions rows (same poll_id)` | Only if duplicates existed. |
| `closed % extra open polls (one open ballot per club)` | Only if more than one poll was open. |
| `% decided polls match no option text; winning_option_id left NULL` | Only if some decided polls do not match an option. |
| `no active admin in users.admin; promote one ...` | Only if no active admin. Promote one before step 7. |
| `% letterboxd_name values could not be parsed into a username` | Only if some legacy names were not parseable. |

## If something goes wrong

- **`create extension pg_cron` is refused.** Enable Cron in the Supabase dashboard (Database > Extensions), then run `supabase db push --linked` again.
- **Migration fails.** Earlier files in the same push stay committed. Fix the failing file, then push again.
- **Full rollback.** Restore both backup files (schema and data) into a new project or branch first and check them. Restoring over prod overwrites anything written since step 1.
- **Frontend fails after step 6.** Revert the merge on `main` only if the new frontend is broken and the database is fine. The reverted frontend still expects the old schema, so a revert alone does not bring the app back; a full rollback needs the backup.

## Local tests

`supabase test db` runs against the local stack, not prod. The count of "287 tests in 8 files" is the figure from the last test run. The `supabase/tests/` folder has 8 `.sql` files: six pgTAP test files, `legacy_check.sql` (a manual check, not pgTAP) and `legacy_fixture.sql` (fixture data). Check the count on your run.
