# Backend review: multi-club schema

Review of the multi-club migrations (`supabase/migrations/20261128000000` to `20261128000005`) before the production push. Blockers B1 and B2 and should-fix items S1 to S4 are fixed. Nits N1 to N6 are fixed or handled in the data step.

## Findings and status

| ID | Severity | Finding | Status | Test |
|---|---|---|---|---|
| B1 | Blocker | `join_club` restores the removed admin role when a removed admin rejoins | Fixed. A removed member can't rejoin with the invite code: `update_member` sets `club_members.removed_at` and `join_club` refuses the membership until an admin adds them back from the Admin page (`update_member` with `active = true`, which clears it). A legacy inactive member (no `removed_at`) who rejoins comes back as a plain `member`. | `review_regressions.test.sql` (B1), `release_hardening.test.sql` |
| B2 | Blocker | New tables are open to `anon` between migration 000000 and 000001 | Fixed. RLS is enabled and anon/authenticated privileges are revoked inside 000000. `lock_timeout` is 10 s. | None committed. Checked by hand with `supabase db reset --version`. |
| S1 | Should fix | RSVP writes allowed on past sessions, so a late RSVP rewrites attendance | Fixed. `is_upcoming_session` gates the three RSVP policies (000001). | `review_regressions.test.sql` (S1) |
| S2 | Should fix | Headshots bucket readable by any signed-in user; `headshot_url` writable by the client | Fixed. Storage read limited to clubmates. The users update grant no longer includes `headshot_url`. Photos are set through `set_my_headshot`. | `review_regressions.test.sql` (S2) |
| S3 | Should fix | Legacy polls have no `nominator_id`, so rotation is wrong from day one | Handled by the data step in 20261128000000. The 2025-08-21 "Final Marcy movie club" poll gets Tyler as nominator (`multi_club.sql` lines 321-340). Other nominator-less polls stay NULL and are reported by a NOTICE. | Checked by hand against `legacy_fixture.sql` / `legacy_check.sql` |
| S4 | Should fix | Per-schema default-privilege revoke for functions does nothing | Fixed. Global default-privilege revoke in 000001. `pg_default_acl` now has `postgres` as the only EXECUTE grantee. | `review_regressions.test.sql` (S4) |
| N1 | Nit | Dropped user columns and deleted duplicate sessions are not kept anywhere | Fixed. Copies go to `private.migrated_users_legacy` and `private.migrated_duplicate_sessions` (created only when there is legacy data). | `review_regressions.test.sql` (N1) |
| N2 | Nit | `break_tie` accepted any closed poll | Fixed. Only the latest ballot can be decided by `break_tie`. | `review_regressions.test.sql` (N2) |
| N3 | Nit | `reviews.source_url` globally unique, so one user could block another's import | Fixed. `unique (user_id, source_url)`. The sync function scopes lookup and upsert by user. | `review_regressions.test.sql` (N3) |
| N4 | Nit | Data step did not report unlinked winners or polls without a nominator | Fixed. Several NOTICEs in the data step (see below). | None committed. Checked by hand against the fixture. |
| N5 | Nit | `cron.job_run_details` grows without bound (about 1,440 rows a day) | Fixed. Daily `purge-cron-history` job keeps 7 days. | `review_regressions.test.sql` (N5) |
| N6 | Nit | THE Movie Club has no schedule | Handled by the data step. Fridays at 20:00 `America/New_York`, 48 h voting, no default location (`multi_club.sql` lines 182-186). | Not tested |

## Related change (not in the review)

Admin sending a ballot on someone's turn (`send_ballot`):

- The ballot goes out as the current nominator's picks, and the rotation advances.
- The nominator gets `ballot_open` with `sent_by_name`.
- The sending admin gets no notification.
- Other members get `ballot_open` as usual.
- Frontend copy: `src/components/notifications/notificationCopy.ts`. Not browser-verified.
- Tests: `ballot_nominator.test.sql`.

## Data step NOTICEs

The data step in `20261128000000_multi_club.sql` prints these. Expected output on prod is listed in `docs/production-push.md`.

| NOTICE | When it appears |
|---|---|
| `no active admin in users.admin; promote one ...` | No active admin found. Promote one before relying on club admin actions. |
| `removed % duplicate club_sessions rows (same poll_id)` | Duplicate sessions existed. |
| `closed % extra open polls (one open ballot per club)` | More than one open poll. |
| `% decided polls match no option text; winning_option_id left NULL` | Some decided polls have no matching winning option. |
| `set Tyler as the nominator of the "Final Marcy movie club" poll` | Expected: one user named Tyler found, poll updated. |
| `% users are named Tyler; set the nominator ... by hand` | Not exactly one Tyler. Set `nominator_id` by hand. |
| `% polls have no nominator_id; check current_nominator before the first ballot` | Expected for legacy polls other than the Final Marcy poll. |
| `% letterboxd_name values could not be parsed into a username` | Some legacy Letterboxd names were not parseable. |

## Checked, no change needed

- NOT NULL and unique constraints added after backfill cannot fail on the migrated data.
- Rotation order keeps legacy `ordering`. Reels follow screening date. The newest open poll is kept open.
- Open polls with no `closes_at`: voting works, cron ignores them.
- Transactions: if 000003 fails, 000000 to 000002 stay committed; 000004 waits for the next push.
- Lock duration of 000000 is under a second, capped by `lock_timeout`.
- pg_cron: created `with schema pg_catalog`; `cron.schedule` is idempotent by job name.
- No cross-club leaks. Views use `security_invoker`. Helper functions only check the caller's membership.
- `search_path` is pinned in SECURITY DEFINER functions.
- `anon` has no table privileges, no function EXECUTE, and no USAGE on `private`.
- `movies`: authenticated SELECT only.
- Invite codes: 8 characters from 32 symbols (about 2^40). Not practically guessable.
- Edge Functions check the token with `auth.getUser(token)` first.
- Concurrency: `cast_vote` takes FOR SHARE, `close_ballot` takes FOR UPDATE. Close notifications are sent once. Reminders are claimed with `UPDATE ... RETURNING`. No lock-order cycle found.
- DST: Friday 20:00 local across 2026-11-01 and 2027-03-14. The nonexistent 02:30 on spring-forward shifts to 03:30.
- `current_nominator` wraps, skips inactive members, and returns NULL with an empty rotation.
- `member_stats` requires an active member.
- RSVP on past sessions: the frontend hides the RSVP control on past nights (`src/views/BallotResult.vue` line 57 with `upcoming`, line 107), matching the `is_upcoming_session` rule. `src/views/Schedule.vue` renders RSVP only for the next screening.

## Not verified

- Hosted pg_cron permissions. Tested only on local Supabase.
- Storage policy on hosted: `drop policy` / `create policy ... on storage.objects` runs as `postgres`. Works locally; not confirmed on hosted.
- S2 percent-encoding: the policy matches `headshot_url` ending in `/headshots/<object name>` without percent-decoding. Production data was not checked.
- HEIC / iOS Safari photo crop.
- `supabase db lint` reports one warning on `regenerate_invite_code`. Untouched.
