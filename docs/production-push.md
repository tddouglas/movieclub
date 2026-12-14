# Production push

Runbook for shipping the multi-club release to the production Supabase project (`pfzjqlnqszkkvaqonyge`) and Vercel. Run the steps in order, from the laptop or from the Mac Mini (see "Running from the Mac Mini"). Steps marked Owner need a dashboard (Supabase or Vercel). The Mini has no browser, so the owner does those on a laptop or phone.

Review findings and the data-step messages: `docs/backend-review.md`. Feature decisions: `docs/features-plan.md`.

## Before you start

| Item | Value |
|---|---|
| Branch to ship | `design-system-multiclub`, merged into `main` in step 12. |
| Supabase project | `pfzjqlnqszkkvaqonyge` (`movieclub`, us-east-1). Paused until step 0. |
| Vercel | Project `moveclub` in team `tyler-douglas-projects`. `main` deploys to production at https://www.movieclub.club. Other branches get protected preview deploys. |
| Preview to test | `https://moveclub-git-design-system-multiclub-tyler-douglas-projects.vercel.app` (stable branch alias). Previews ask for a Vercel sign-in. |
| Migration history on prod | None recorded. The baseline and the two earlier migrations are already in the schema. |
| To repair (step 7) | 3 versions: `20260515000000` (baseline), `20260516000000`, `20260516000001`. |
| Pending (steps 7 and 9) | 7 versions: `20261128000000` to `20261128000005`, and `20261211000000_release_hardening.sql`. |
| Supabase CLI | 3.5.0. Nothing is linked: remote commands name the project with `--remote=$REF` (`REF` is set in step 1). Don't upgrade in the middle of the release. |
| Local checks | `supabase test db` passes (see "Local tests"). |

## How the release is ordered

- **Production stays read-only until the backup has been restored.** The owner's resume (step 0) is the only change before that. Steps 1 to 4b read production, take dumps and restore them in an isolated rehearsal environment, which you prepare (4a) before the resume. The first production changes come in 4c. If the project is paused, no isolated environment is available or the backup does not restore, stop.
- **Production is exposed until 4c.** From the resume to 4c, prod runs the legacy schema with sign-ups on. The publishable key is in today's JavaScript bundle, and with it anyone can call `finalize_poll_close` (`SECURITY DEFINER`, granted to `anon`). Any signed-in user can rewrite polls, votes and sessions. So do steps 0 to 4c in one go, and don't resume the project days ahead. 4c switches sign-ups off and closes the anonymous hole. Sign-ups stay off until step 13, which is the recommendation. The owner may instead keep them on through the release, accepting the legacy-schema risk: anyone who can sign up could then rewrite polls, votes and sessions until the push replaces the legacy policies. That choice is the owner's, and it is recorded in `$BK/notes.txt` with the date.
- **The legacy site breaks at the push.** `20261128000000` drops `users.admin`, `users.ordering`, the legacy views and `finalize_poll_close`, which the frontend on `main` uses. From the push (step 9) until the new frontend is live (step 12), production is broken, and reverting the frontend does not help. This is the window. Everything that can be staged or checked is done before it, so keep it short: a few minutes of checks, then merge.
- **Settings and functions go before the push**, so the new frontend works the moment the schema changes: Auth settings (step 5), Edge Functions and the TMDB secret (step 6).

Rules for the whole release:

- Never run `supabase config push` from this repo. `supabase/config.toml` is local-only (`site_url` is localhost, SMS is off, passwords can be 6 characters); pushing it would break production login.
- Never add `--include-seed` or `--include-all` to `db push`.
- Never run `supabase db dump --dry-run` with `--remote=$REF`. The script it prints exports `PGPASSWORD`.
- Production is read-only until the backup has been restored in the isolated rehearsal environment (4b). Before that only the owner's resume changes anything: no setting, grant, function, secret or migration-history change.
- Production data never goes into a normal dev stack. A local Supabase stack publishes the database, the API and Studio on all network interfaces, and Studio has no login, so on the laptop or the Mini the LAN and Tailscale could reach it. `supabase db reset` would also wipe the dev database. The restore (step 4) runs only in the isolated environment that 4a describes.
- Fail closed. Step 1 sets `pipefail`, so a failing command inside `... | tee` fails the whole line. After every command that changes the project, read `echo $?` and stop at the first non-zero one. Run those commands one at a time, never chained with `;`.
- Secrets never go on a command line, into shell history, into a file in the repo or into chat, and nothing in this runbook needs one typed. The token and password come from 1Password through `rel` (step 1), `supabase/.env.release.mini` holds only references, and the TMDB token goes through `op inject` into a pipe. A tool being installed (`gh`, `vercel`, `supabase`) does not mean the machine has its credential: step 1 checks each one.
- Backups hold every member's data. They live in the gitignored `dbbackup/` folder (owner-only, step 1), never in the repo root, and the repo is public. `git status` must show nothing from them.

## Steps at a glance

| # | Step | Who | Changes prod? | Stop if |
|---|---|---|---|---|
| 0 | Resume the project | Owner | The resume only | Status is not `ACTIVE_HEALTHY` |
| 1 | Set up this machine | Operator | No | An access check fails |
| 2 | Preflight | Operator, Owner | No (read-only) | A "stop" in the tables |
| 3 | Back up | Operator, Owner | No (read-only) | A dump fails, a file is empty or the counts differ |
| 4 | Verify the backup in isolation, then lock down | Owner, Operator | Only 4c: sign-ups off (or the recorded choice to keep them on), grants | No isolated environment, the backup does not restore, or a difference you can't explain |
| 5 | Auth settings, Cron | Owner | Auth settings, one extension | |
| 6 | Deploy functions, set the TMDB secret | Operator | Edge Functions, one secret | An unauthenticated call is not `401` |
| 7 | Record migration history, dry run | Operator | History table only | The dry run lists anything but the seven |
| 8 | Go or no-go, dry-run sign-off | Owner, Operator | No | A box is unchecked, or the project is paused |
| 9 | Push | Operator | **Schema and data. The legacy site breaks.** | Any error |
| 10 | Verify the database | Operator | No | A row differs from `expect` |
| 11 | Smoke test the preview | Owner, Operator | A test club only | A check fails |
| 12 | Merge `main`, verify production | Operator | The production site | A check fails |
| 13 | Reopen sign-ups, share the invite link | Owner | Sign-up switch | |
| 14 | Follow-ups | Owner, Operator | | |

"Operator" is whoever runs the commands: the owner on the laptop, or an agent on the Mini.

## Step 0: Resume the project (Owner)

The resume is the only change to production before the backup has been restored (step 4b). Change no setting yet.

1. Supabase dashboard: open the project `movieclub`, click **Resume project** and confirm. A Free plan project can be resumed for a limited time after it was paused. Supabase's current docs say 1 year; earlier limits were shorter (90 days), so check that the dashboard still offers Resume. Past the limit it offers only a backup download. Then stop: recovering into a new project means a new ref, new keys and new Vercel variables, and most of this runbook changes.
2. Wait for `ACTIVE_HEALTHY` (a few minutes):

   ```sh
   supabase projects list -o json | jq -r '.[] | select(.ref == "pfzjqlnqszkkvaqonyge") | .status'
   ```

3. Go straight on to steps 1 to 4 without a break. Until 4c, prod runs the legacy schema with sign-ups still on (see "How the release is ordered").
4. Free projects pause again after about a week of low activity, and have no scheduled backups. The release needs the project up for a day or two. If the club needs it to stay up (and daily backups), upgrade to Pro: paid projects can't be paused.

## Step 1: Set up this machine

Use one shell for the whole release, from the repo root. In a new shell, run these lines again and point `BK` at the existing folder.

```sh
umask 077                                  # backups are private: owner-only files and folders
BK=dbbackup/prod-$(date +%Y%m%d-%H%M)      # gitignored. Never write backups to the repo root.
mkdir -p "$BK"
set -o pipefail                            # a failing command inside a pipe (... | tee) fails the whole line
export REF=pfzjqlnqszkkvaqonyge            # the production project. Every remote command takes --remote=$REF; nothing is linked

# rel: run a command with SUPABASE_ACCESS_TOKEN and SUPABASE_DB_PASSWORD in its environment (supabase/.env.release.mini holds only op:// references).
rel() { op run --env-file=supabase/.env.release.mini -- "$@"; }            # laptop with the 1Password app
# rel() { op-mini run --env-file=supabase/.env.release.mini -- "$@"; }     # Mac Mini: use this line instead

# q: read-only SQL on prod, from stdin. The CLI's Target line (on stderr) names the project and must say pfzjqlnqszkkvaqonyge.
q() { rel supabase db query --remote=$REF --read-only -o table -f /dev/stdin | tee -a "$BK/queries.txt"; }

# w: SQL writes on prod, from stdin. --yes is needed (no terminal to confirm on over ssh). Not psql: psql needs a pooler URL that a linked repo would hold, and nothing is linked.
w() { rel supabase db query --remote=$REF --yes -f /dev/stdin; }
```

`rel` needs the `SUPABASE_ACCESS_TOKEN` and `SUPABASE_DB_PASSWORD` fields in the 1Password item (see "One-time setup" under "Running from the Mac Mini"). A laptop without 1Password: run `supabase login` once, define `rel() { "$@"; }`, and for dumps, repairs and pushes set the password for this shell only (`read -rs SUPABASE_DB_PASSWORD; export SUPABASE_DB_PASSWORD`). Never keep it in `.env`. Storage commands never use `rel`: they run with the laptop's own `supabase login` (step 3b).

`w` is the one helper that has not been tried with the Mini's scoped token: `db query` over the Management API with only the Database permission should accept writes, but no one has run it that way. Test it in step 1 on something harmless (`w <<< 'select 1'`). If it fails, do the writes from the laptop with psql: copy the Session pooler connection string from the dashboard (Connect panel), set `PGPASSWORD` for that shell (`read -rs PGPASSWORD; export PGPASSWORD`), and run the same statement with `psql "<pooler string>" -X -v ON_ERROR_STOP=1 -c '<statement>'` (or `-1 -f -` for a script on stdin).

Laptop with the 1Password app (how the release ran). Run `supabase login` once. The CLI keeps the access token, so the env file needs only the database password. Replace the `rel` line above with this one:

```sh
rel() { op run --env-file=<(printf 'SUPABASE_DB_PASSWORD=op://Mac-Mini/MovieClub Env Secrets/SUPABASE_DB_PASSWORD\n') -- "$@"; }   # laptop: one-line env file, no access token
```

Don't put `SUPABASE_ACCESS_TOKEN` into this file. The Mini's item has no such field until the owner adds it (One-time setup under "Running from the Mac Mini"), and a reference to a missing field makes `op run` fail.

1Password's desktop integration asks for approval once per terminal session (tied to the tty; it expires after 10 minutes idle and 12 hours at most). A command without a terminal, such as an agent's bash call, has no session, so each `op` call prompts again. Run every `op`-backed command from one terminal pane. For example, `tern split @focused right --keep-open -- zsh`, then send each command with `tern run <block> '<command> > log; echo rc=$? >> log'` and read the log.

Check every capability before the window, not during it:

```sh
rel supabase db query --remote=$REF --read-only "select current_user" 2>&1 | grep 'Target:'   # must show (pfzjqlnqszkkvaqonyge); nothing is linked

supabase --version                                          # 3.5.0
supabase projects list -o json | jq -r '.[] | select(.ref == "pfzjqlnqszkkvaqonyge") | .status'   # LAPTOP ONLY, no rel: needs the Projects permission the Mini's token lacks. ACTIVE_HEALTHY
q <<< "select current_user"                                 # reaches the database
w <<< "select 1"                                            # the write path works (see the note on w above)
rel supabase functions list --remote=$REF                  # reaches the Edge Function API (an empty list is fine)
rel supabase secrets list --remote=$REF                    # names and digests only
supabase storage ls ss:/// --remote=$REF --experimental    # LAPTOP ONLY, no rel (uses supabase login); lists the buckets (storage commands need --experimental)
docker info > /dev/null && echo docker ok                   # db dump runs pg_dump in a container
psql --version && jq --version                              # libpq and jq on PATH
gh auth status                                              # needed for the merge in step 12
```

The commands that change the project (`functions deploy`, `secrets set`, `migration repair`, `db push`, and the `w` writes) carry `--yes`. Over ssh, or piped through `tee`, the CLI has no terminal to ask on. Run each only in the step that names it, one at a time, and read `echo $?` before the next: with `pipefail`, a failure inside `... | tee` shows up there. Each check above uses a credential, not just a tool: a tool on PATH (`gh`, `vercel`, `supabase`) doesn't mean this machine is logged in.

Every dump, repair and push must log in with the database password that `rel` provides. Without it the CLI falls back to a temporary login role and says so ("Using a temporary login role"). That role is created inside the project's database, which is a production change. If you see that message on a dump, repair or push, stop and fix `rel` first.

## Step 2: Preflight (read-only)

Nothing here changes prod. Every `q` query runs in a read-only transaction. Its output is appended to `$BK/queries.txt` (counts and object names, no personal data). Where a table below asks for a fix, the fix is a production change: make it only after 4b has passed, and note it in `$BK/notes.txt`.

### 2a. Counts for the data step

One statement of counts. It follows what the data step in `20261128000000` will do, including which polls count as open. Run it as written.

```sh
q <<'SQL' | tee "$BK/step2a-counts.txt"
with kept_sessions as (
  select distinct on (s.poll_id) s.poll_id, s.winning_movie_id
  from public.club_sessions s
  where s.poll_id is not null
  order by s.poll_id, coalesce(s.created_at, '-infinity'::timestamptz) desc, s.id desc
), poll_counts as (
  select count(*) filter (where p.nominator_id is null) as missing_nominator_before,
         count(*) filter (where p.nominator_id is null
           and p.question = 'Final Marcy movie club'
           and date '2025-08-21' in ((p.created_at at time zone 'UTC')::date,
                                     (p.created_at at time zone 'America/New_York')::date)) as target_missing_nominator,
         count(*) filter (where p.closed_at is null and p.active is true
           and s.poll_id is null) as eligible_open_before_dedupe,
         count(*) filter (where s.winning_movie_id is not null and not exists (
           select 1 from public.movies m join public.poll_options o on o.poll_id = p.id
           where m.id = s.winning_movie_id and lower(btrim(o.text)) = lower(btrim(m.title))
         )) as decided_no_matching_option
  from public.polls p left join kept_sessions s on s.poll_id = p.id
), profiles as (
  select u.admin, u.active, u.display_name = 'Tyler' as is_tyler,
         nullif(btrim(u.letterboxd_name), '') as legacy_value,
         coalesce(substring(btrim(u.letterboxd_name) from '(?i)letterboxd\.com/([A-Za-z0-9_]+)'),
                  substring(btrim(u.letterboxd_name) from '^@?([A-Za-z0-9_]+)$')) as username
  from public.users u
), users_counts as (
  select count(*) as legacy_users, count(*) filter (where is_tyler) as tylers,
         count(*) filter (where active and admin) as active_admins,
         count(*) filter (where legacy_value is not null and
           (username is null or char_length(username) > 40 or lower(username) in
             ('film','films','list','lists','members','journal','search','activity','settings'))) as unparseable_letterboxd
  from profiles
)
select legacy_users, tylers, target_missing_nominator, missing_nominator_before,
       missing_nominator_before - case when tylers = 1 then target_missing_nominator else 0 end as missing_nominator_after,
       (select count(*) from public.club_sessions where poll_id is not null) -
         (select count(*) from kept_sessions) as duplicate_sessions_removed,
       eligible_open_before_dedupe, greatest(eligible_open_before_dedupe - 1, 0) as extra_open_closed,
       decided_no_matching_option, active_admins, unparseable_letterboxd,
       (select count(*) from auth.users a where not exists (select 1 from public.users u where u.id = a.id)) as auth_users_missing_profile
from poll_counts cross join users_counts;
SQL
```

The two Tyler messages need the exact poll: question `Final Marcy movie club`, no nominator, and a `created_at` date of 2025-08-21 in UTC or New York time. The output is saved in `$BK/queries.txt` and in `$BK/step2a-counts.txt`; step 4 compares with the second file offline, and "Data-step results" reads against it.

| Column | Result | What it means |
|---|---|---|
| `legacy_users` | 0 | Stop. This is not the club's database. (If users, polls, seasons and sessions are all empty, the data step does nothing and creates no club.) |
| `auth_users_missing_profile` | above 0 | Stop. These accounts have no profile row, and the app expects one per account. Delete each account (Authentication > Users) or create its profile deliberately, then run again. |
| `active_admins` | 0 | Decide who becomes admin before the push. The data step creates the club with no admin; "Data-step results" has the statement. |
| `target_missing_nominator` | 0 | Neither Tyler message will appear. If you expected that poll, look at its question and date privately. |
| `target_missing_nominator` | above 1 | The data step gives every match the same nominator. Check they are all the intended poll. |
| `tylers` | not 1, with `target_missing_nominator` above 0 | The nominator stays empty. Plan the manual update in "Data-step results". |
| `eligible_open_before_dedupe` | 1 or more | The newest open poll stays open with no deadline (`closes_at` empty), and the cron job never closes a poll without one. Close it in the old app before the freeze, or close it with the new UI after the release (the nominator or an admin). |
| `extra_open_closed` | above 0 | All open polls but the newest are closed. Check with the club that the newest is the right one. |
| other columns | above 0 | Informational. Each is explained in "Data-step results". |

### 2b. Hosted checks

One row per check. The `expect` column is what a healthy prod looks like.

```sh
q <<'SQL'
select 'server version' as check, current_setting('server_version') as result, '17.x' as expect
union all select 'migration history table', coalesce(to_regclass('supabase_migrations.schema_migrations')::text, 'none'), 'none, or empty'
union all select 'public table owners', coalesce(string_agg(distinct tableowner, ', '), 'no tables'), 'postgres' from pg_tables where schemaname = 'public'
union all select 'auth trigger', coalesce(string_agg(tgname || ':' || tgenabled::text, ', '), 'MISSING'), 'on_auth_user_created:O' from pg_trigger where tgrelid = 'auth.users'::regclass and not tgisinternal
union all select 'realtime publication', coalesce(string_agg(pubname || ' (owner ' || pg_get_userbyid(pubowner) || ')', ', '), 'MISSING'), 'supabase_realtime (owner postgres)' from pg_publication where pubname = 'supabase_realtime'
union all select 'realtime tables', coalesce(string_agg(tablename, ', ' order by tablename), 'none'), 'poll_votes' from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public'
union all select 'pg_cron', coalesce(max(installed_version), case when count(*) > 0 then 'available, not installed' else 'NOT AVAILABLE' end), 'available' from pg_available_extensions where name = 'pg_cron'
union all select 'unconfirmed email accounts', count(*)::text, '0' from auth.users where email is not null and email_confirmed_at is null
union all select '@local.test accounts', count(*)::text, '0' from auth.users where email like '%@local.test'
union all select 'anon can run finalize_poll_close', coalesce(has_function_privilege('anon', to_regprocedure('public.finalize_poll_close(uuid,text)')::oid, 'EXECUTE')::text, 'function not found'), 'true today (the release drops it)'
union all select 'assets bucket objects', count(*)::text, 'back up in step 3' from storage.objects where bucket_id = 'assets'
order by 1
SQL
```

| Check | Stop if |
|---|---|
| server version | Not 17.x. The tests and the rehearsal environment (4b) run on 17, so they would no longer match prod. Stop and compare before going on. |
| migration history table | The table exists and holds versions other than the three in step 7, or any of the seven pending ones. List them (`q <<< "select version, name from supabase_migrations.schema_migrations order by 1"`) and compare with `supabase/migrations/`. If it holds some of the three, repair only the missing ones. |
| public table owners | Any owner but `postgres`. The migrations alter these tables as `postgres`. |
| auth trigger | `MISSING`, or not `:O` (enabled). New accounts would get no profile. |
| realtime publication | `MISSING`, or an owner but `postgres`. The release alters it. Fix it in the dashboard (Database > Publications) after step 4b. |
| realtime tables | Not a stop. `poll_votes` should be there; if it is not, the release adds it. |
| pg_cron | `NOT AVAILABLE`: ballots can't close themselves. If `available, not installed`, enable Cron in step 5 so the push doesn't depend on `create extension` privileges. |
| unconfirmed email accounts | Above 0 while you plan to switch email confirmations on in step 5: those accounts could no longer sign in. Confirm or delete them first. |
| @local.test accounts | Above 0. Stop. The seed accounts' password is public (it is in this repo). After step 4b, delete those Auth users (Authentication > Users), then check `public.users`. |
| anon can run finalize_poll_close | `true` is expected today: it is the open hole that step 4c closes. `function not found` means someone already removed it. |
| assets bucket objects | Not a stop. The release removes the policy that lets every signed-in user read `assets` (security finding 13). The files stay, readable only by the service role. Step 3b backs them up. |

### 2c. Storage policies, buckets, views, functions

Four statements, run one at a time. Anything beyond the "expected" column is drift from the May baseline.

```sh
q <<< "select policyname, cmd, roles, qual, with_check from pg_policies where schemaname = 'storage' and tablename = 'objects'"
q <<< "select id, public, file_size_limit, allowed_mime_types from storage.buckets"
q <<< "select c.relname, c.relkind, c.reloptions from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relkind in ('v','m')"
q <<< "select p.proname, p.prosecdef, p.proconfig from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' order by 1"
```

| Statement | Expected on prod | Stop if |
|---|---|---|
| storage policies | Two, both `SELECT` for `authenticated`: `Authenticated users can view assets 1bqp9qb_0` and `Authenticated users can view headshots 1vpnil5_0`. | Any other policy. Policies are OR'd, so a loose one on `headshots` voids the new clubmate rule. Save its definition in `$BK`, then drop it before step 9 (`w <<< 'drop policy "<name>" on storage.objects'`). The release drops only the two names above. |
| buckets | `assets` and `headshots`, both `public = f`. | `headshots` is public: every photo is world-readable whatever the policies say. Set `public = false` first. `headshots` is missing: migration `000005` only updates the row. Create it before step 9: `w <<< "insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('headshots', 'headshots', false, 5242880, array['image/jpeg','image/png','image/webp'])"`. |
| views | `get_all_attendance` and `get_vote_summary` (`security_invoker=on`), and `vote_counts_by_option` (no options). | Any other view. Migration `000001` grants `SELECT` on every public table and view to signed-in users, and a view without `security_invoker` runs as its owner and bypasses RLS. Drop it or set `security_invoker = true` first. |
| functions | `finalize_poll_close` (definer, no `search_path`) and `handle_new_user` (definer, `search_path=public`). | Any other function. Read it. If it is `SECURITY DEFINER`, check what it exposes. |

### 2d. Photo paths, dependencies, length limits

```sh
q <<'SQL'
select count(*) filter (where u.headshot_url is not null) as with_photo,
       count(*) filter (where strpos(u.headshot_url, '%') > 0) as percent_encoded,
       count(*) filter (where u.headshot_url is not null and not exists (
         select 1 from storage.objects o
         where o.bucket_id = 'headshots'
           and right(u.headshot_url, char_length(o.name) + 11) = '/headshots/' || o.name
       )) as no_matching_file
from public.users u
SQL

q <<'SQL'
select pg_describe_object(d.classid, d.objid, d.objsubid) as depends_on_a_dropped_column_or_object
from pg_depend d
where d.deptype in ('n', 'a')
  and ((d.refclassid = 'pg_class'::regclass
        and d.refobjid = 'public.users'::regclass
        and d.refobjsubid in (select a.attnum from pg_attribute a
                              where a.attrelid = 'public.users'::regclass
                                and a.attname in ('admin', 'active', 'ordering', 'club_title')))
    or (d.refclassid = 'pg_class'::regclass
        and d.refobjid in ('public.get_vote_summary'::regclass, 'public.get_all_attendance'::regclass, 'public.vote_counts_by_option'::regclass))
    or (d.refclassid = 'pg_proc'::regclass
        and d.refobjid = 'public.finalize_poll_close(uuid,text)'::regprocedure))
order by 1
SQL

q <<'SQL'
select count(*) filter (where char_length(display_name) > 60) as long_display_names,
       count(*) filter (where char_length(btrim(club_title)) > 60) as long_club_titles,
       (select count(*) from public.polls where char_length(question) > 200) as long_poll_questions
from public.users
SQL
```

| Statement | Result | What it means |
|---|---|---|
| photo paths | `percent_encoded` or `no_matching_file` above 0 | Not a stop. The clubmate policy compares the unencoded `/headshots/<object name>` suffix of `headshot_url`, so those members' photos won't show for clubmates. Fix the URLs, or ask them to upload again. |
| dependencies | Anything besides two rows, `default value for column active of table users` and `... admin of table users` | Stop. A policy, view, trigger or function depends on a column or object the release drops, and `000000` would fail. Read it and plan the fix. |
| length limits | Any count above 0 | Not a stop. The matching length check stays `NOT VALID` after the push (step 10 lists it) and the rows need shortening by hand. |

### 2e. Security baseline and the dashboard (Owner)

```sh
rel supabase issues --remote=$REF --type security | tee -a "$BK/queries.txt"
```

Record the findings. The legacy ones (open `USING (true)` policies, anon grants) are what the release removes. Step 10 runs it again.

Owner, read-only in the dashboard (write the current values into `$BK/notes.txt`, step 3c):

- Project Settings > Data API: `public` is an exposed schema.
- Project Settings > API Keys: the legacy `anon` and `service_role` keys are enabled (the Edge Functions need them).
- Database > Backups: the plan, and whether any backup exists.
- Authentication: Sign In / Providers (Phone, Email), SMS provider, Rate Limits, URL Configuration, Attack Protection, email templates and SMTP settings.
- Edge Functions: none exist today.

Decisions to settle now and record: who becomes admin if there is none, the nominator plan, what happens to an open legacy poll, and what is in `assets`.

## Step 3: Back up

This step only reads from production. From here until step 12, members should not vote or close ballots. Whatever is written after the backup is lost if you restore it.

### 3a. Database dumps

```sh
rel supabase db dump --remote=$REF --role-only -f "$BK/roles.sql"
rel supabase db dump --remote=$REF -f "$BK/schema.sql"
rel supabase db dump --remote=$REF --data-only --use-copy -x "storage.buckets_vectors" -x "storage.vector_indexes" -f "$BK/data.sql"
```

If step 2b found a history table, keep it too:

```sh
rel supabase db dump --remote=$REF --schema supabase_migrations -f "$BK/history-schema.sql"
rel supabase db dump --remote=$REF --schema supabase_migrations --data-only --use-copy -f "$BK/history-data.sql"
```

Each dump command must exit 0: a failed dump can leave a partial file. Then check the files:

```sh
ls -ld "$BK" && ls -l "$BK"                      # drwx------ and -rw-------, none empty
grep -c '^COPY ' "$BK/data.sql"                  # one per table with data
grep -c '^COPY "auth"."users"' "$BK/data.sql"    # 1
grep -c '^CREATE TABLE' "$BK/schema.sql"         # 7 on a prod that matches the baseline
git status --short                               # nothing from dbbackup/ may show up
```

What the dumps hold: the public schema, and the data of every non-managed schema, including the `auth` and `storage` rows. The Realtime publication and its tables are in `schema.sql`. What they do not hold: the Auth trigger, Storage policies, extensions and cron jobs (`20260515000000_remote_baseline.sql` lines 471 to 473 and 478 to 484 recreate the first two), the migration history (unless dumped above), Storage files, passwords of custom roles, and every Auth, Edge Function and Vercel setting.

### 3b. Storage files

Database dumps carry Storage metadata, not the files.

Run this part on the laptop with its own login (`supabase login`), not through `rel`: the Mini's token can't read Storage (see "Running from the Mac Mini"). If the dumps were taken on the Mini, first copy the folder to the laptop with the `rsync` in 3c, set `BK` to it, and when this step is done copy the whole folder back: `rsync -a dbbackup/prod-<timestamp>/ agent@mac-mini:dev/movieclub/dbbackup/prod-<timestamp>/`.

```sh
supabase storage cp --remote=$REF -r ss:///headshots "$BK/storage/headshots" --experimental
supabase storage cp --remote=$REF -r ss:///assets "$BK/storage/assets" --experimental
q <<< "select bucket_id, count(*) as objects from storage.objects group by 1 order by 1"
for b in headshots assets; do echo "$b: $(find "$BK/storage/$b" -type f 2>/dev/null | wc -l)"; done
```

The two counts must match per bucket. After the release only the service role can read `assets`, so keep this copy.

### 3c. Notes and a second copy

Write `$BK/notes.txt` by hand, with no secret values:

- Plan (Free or Pro), whether dashboard backups or PITR exist, the newest backup time, and the restore path the dashboard offers.
- When the dumps were taken, and the server version from step 2b.
- The old value of "Allow new users to sign up", and the current Auth settings from step 2e: providers, SMS provider name, rate limits, password rules, confirmations, Site URL, redirect list, email template and SMTP host. Don't export the Auth config through the API: it can include provider secrets.
- Edge Function secret names (`rel supabase secrets list`), the Production environment variable names in Vercel (`VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`) and the URL of the current production deployment.

Keep a second copy of `$BK` on another machine. From the laptop: `rsync -a agent@mac-mini:dev/movieclub/dbbackup/prod-<timestamp>/ dbbackup/prod-<timestamp>/`. It holds personal data: no cloud folders, no repo, and delete it when the club no longer needs it.

### 3d. Save the counts the restore must reproduce

Step 4 has no access to production, so it compares with numbers saved now. This file and `step2a-counts.txt` (step 2a) are all the rehearsal checks against.

```sh
CHECK="select (select count(*) from auth.users) as auth_users, (select count(*) from public.users) as profiles, (select count(*) from public.polls) as polls, (select count(*) from public.club_sessions) as sessions, (select count(*) from storage.objects where bucket_id = 'headshots') as headshot_rows"
q <<< "$CHECK" | tee "$BK/restore-counts.txt"
```

## Step 4: Verify the backup in isolation, then lock down

A backup counts only once it has been restored. The restore loads every member's emails and phone numbers into a database, so it runs only in a disposable, private rehearsal environment (4a), never on a normal dev stack. 4b compares the schema and restores the dumps inside it. 4c, the first change to production, runs only after both passed. If no isolated environment is available, a dump failed, a restore step fails or the project is paused, stop. Don't fall back to the dev stack on the laptop or the Mini, and don't use a hosted project.

### 4a. The rehearsal environment

Why a dev stack is not allowed. A local Supabase stack publishes its database (54322), API (54331) and Studio (54323) on all network interfaces, and Studio has no login; the CLI also warns that Studio and pgMeta have no authentication. On a laptop or the Mini, anyone on the LAN or Tailscale could reach restored member data. And `supabase db reset` wipes the normal dev database. So step 4 never touches the dev stack of the laptop or the Mini.

What the environment must be. All of it, set up by the owner or operator before any backup file goes in:

- A disposable virtual machine (or an equivalent sandbox) with its own Docker daemon and its own clone of the repo at the release commit. Not the host's Docker, and not the host's clone. The container alternative below is the one accepted exception to the Docker rule.
- No inbound network connectivity: nothing on the host's network interfaces, the LAN or Tailscale can reach any port inside it. The owner's console (the hypervisor window) is the only way in, and files go in through that channel (a shared folder or an attached disk image), not over a network port.
- No production credentials inside: no 1Password, no `SUPABASE_*` variables, no `supabase login`, and none of the `rel`, `q` and `w` helpers. It needs only the Supabase CLI 3.5.0, `psql`, `jq`, `git` and `diff`.
- Outbound access only for setup (cloning the repo, pulling Docker images). Do that first, run `supabase start` once so the images are pulled, then cut the network if the hypervisor allows it.

Check the isolation before any backup file enters it. For a VM or sandbox: from the host, and from another machine on the LAN or Tailscale, a connection to the environment's address on 54322, 54323 and 54331 must fail (for example `nc -vz -w 3 <address> 54322`). If the environment has no network address at all, the owner says so. Write the result in `$BK/notes.txt`. If a check passes, or you can't run it, the environment is not isolated: stop. For containers, use the checks below.

Accepted alternative: plain Docker containers. The release rehearsal ran this way, in place of a VM. It is accepted when every check below passes. The containers run on the host's Docker daemon, so this is the one exception to the Docker rule above. Isolation comes from the network and the port settings:

- A Postgres 17 container (the server version from step 2b), and the auth and storage containers from CLI 3.5.0's default images (the rehearsal used gotrue v2.199.0 and storage-api v1.103.0). The auth and storage containers create their tables in the database before the restore, because the data dump loads into them.
- Pull the images while the network is still open. Then create the network with `docker network create --internal <name>` and attach every container to it. `--internal` gives the containers no route out.
- No container publishes a port: no `-p`, `-P` or `--publish`. Reach the database only with `docker exec`.
- Before any backup file goes in, run these checks and write the output in `$BK/notes.txt`. A failed check means stop.
  - `docker port <container>` prints nothing, for every container.
  - `docker inspect -f '{{json .HostConfig.PortBindings}}' <container>` prints `{}`, for every container.
  - The host's listening ports are the same before the containers start and after they run: save `lsof -nP -iTCP -sTCP:LISTEN` before and after, then `diff` the two. No dev stack ports, nothing new.
- The `nc` check above has no address to test, so the notes say that instead.

Versions. Use only CLI 3.5.0's default images. A stack whose `supabase/.temp` pins older versions (for example gotrue v2.186.0 and storage-api v1.37.7) can't take the data dump: tables and columns are missing. `supabase/.temp` is gitignored, so a fresh clone of the release commit has none; don't copy one in.

The CLI commands in 4b (`supabase start`, `db reset`, `db dump`, `migration`, `ql`) need the CLI's own stack, which publishes ports. In the container variant, run the same SQL through `docker exec -i <database container> psql -U postgres` in their place, take the dumps with `pg_dump` run inside that container, and write the exact commands used in `$BK/notes.txt`. The checks and exit codes stay the same.

Then copy in only what the rehearsal needs from `$BK`: `roles.sql`, `schema.sql`, `data.sql`, `step2a-counts.txt` and `restore-counts.txt`. Not `storage/`, not `notes.txt`, nothing else. Files go in through the console channel (VM) or `docker cp` (containers), never through a network port. The container alternative is the one that ran in the release rehearsal; the VM procedure is for the owner and operator to carry out.

A hosted scratch project is not an alternative: it would copy member data to another service and can bill. Use one only with the owner's explicit authorization.

### 4b. Compare the schema and restore the backup (inside the environment)

Run everything in this section inside the rehearsal environment, in its own clone at the repo root. `R` is the folder holding the five files. The environment has no access to production, so the checks compare with the numbers saved in steps 2a and 3d.

```sh
umask 077
set -o pipefail
R=$HOME/backup-copy                                       # the five files from $BK
ql() { supabase db query --read-only -o table -f /dev/stdin; }     # read-only SQL on this environment's own database
supabase start

# 1. Schema: a database at baseline + two, dumped and compared with prod's schema dump.
supabase db reset --version 20260516000001 --no-seed
supabase db dump -f "$R/schema-expected.sql"
diff -u -I restrict "$R/schema-expected.sql" "$R/schema.sql" | tee "$R/schema.diff"; echo "exit: $?"     # 0 identical, 1 differences, 2 trouble
```

A few comment lines (versions, platform defaults) are noise. Anything about tables, columns, constraints, indexes, policies, functions, views, triggers or grants is drift. Explain each difference and make sure the release handles it. If it does not, stop and fix the migration first (a new file).

```sh
# 2. Restore (Supabase's logical restore) into an empty database, then recreate what the dumps omit:
#    the Auth trigger and the two Storage policies. The Realtime publication is already in schema.sql.
mkdir ../migrations-held && mv supabase/migrations/*.sql ../migrations-held/
supabase db reset --no-seed                                         # no migrations: managed schemas only
LOCAL='postgresql://postgres:postgres@127.0.0.1:54322/postgres'     # this environment's default login, not a secret
# roles.sql line 13 (ALTER ROLE "supabase_admin") fails as postgres ("reserved role"): restore a copy with that line commented out.
sed 's/^ALTER ROLE "supabase_admin"/-- &/' "$R/roles.sql" > "$R/roles-restore.sql"
psql --single-transaction --variable ON_ERROR_STOP=1 \
  --file "$R/roles-restore.sql" --file "$R/schema.sql" \
  --command 'SET session_replication_role = replica' --file "$R/data.sql" \
  --dbname "$LOCAL"; echo "restore exit: $?"
# Baseline lines 471-473 and 478-484: the Auth trigger and the Storage policies. Line 486 (the Realtime publication) is already in schema.sql, and running it again fails.
sed -n '471,473p;478,484p' ../migrations-held/20260515000000_remote_baseline.sql \
  | psql --single-transaction --variable ON_ERROR_STOP=1 --dbname "$LOCAL"; echo "baseline exit: $?"
```

Both exits must be 0. For ownership errors on `supabase_admin` or `cli_login_postgres`, see the troubleshooting section of https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore. Any other failure means the backup is not restorable: stop, and fix it or take the backup again.

```sh
# 3. The restore must reproduce the numbers saved in step 3d (both are the bare table; the CLI prints its target line on stderr).
CHECK="select (select count(*) from auth.users) as auth_users, (select count(*) from public.users) as profiles, (select count(*) from public.polls) as polls, (select count(*) from public.club_sessions) as sessions, (select count(*) from storage.objects where bucket_id = 'headshots') as headshot_rows"
diff <(ql <<< "$CHECK") "$R/restore-counts.txt"; echo "counts exit: $?"     # 0 identical

# 4. Run the release on the restored data.
mv ../migrations-held/*.sql supabase/migrations/
supabase migration repair --status applied 20260515000000 20260516000000 20260516000001
supabase migration up; echo "up exit: $?"
```

Then run the two statements of step 10 against this environment's database (copy them from this runbook in the clone, with `ql <<'SQL'` instead of `q <<'SQL'`). Every `expect` must hold, and the columns that name a step 2 count must equal `step2a-counts.txt`. That rehearses the data step on the real rows. It cannot show hosted-only behavior (pg_cron privileges, who owns `supabase_realtime`, storage policy changes as `postgres`). Step 2b checked what it can, and step 9 is the first hosted run, so be ready to fix forward.

When done, take out only `schema.diff` and a one-line verdict, through the console channel (VM) or `docker cp` (containers), and add them to `$BK/notes.txt`. Then delete the environment. For a VM: the virtual machine, its virtual disk, its snapshots, and any shared folder or disk image used to copy the files in. For containers: `docker rm -f` each container, `docker network rm` the network, `docker volume rm` any volume that held the data, and delete the clone with the copied files. Check the host afterwards: no stray containers (`docker ps -a`), no leftover volumes (`docker volume ls`), no copy of the backup files outside `$BK`, and a clean `git status`.

### 4c. First changes to production

Only after 4a and 4b passed, and with the project still `ACTIVE_HEALTHY`.

1. Owner: Authentication > Sign In / Providers, switch **off** "Allow new users to sign up". Write down the old value in `$BK/notes.txt`. Step 13 turns it back on. Until the legacy schema is gone, any account can rewrite polls, votes and sessions. With sign-ups off only existing members can sign in, and their SMS login still works. Switching off is the recommendation. The owner may instead keep sign-ups on through the release, accepting that risk. That is an explicit owner choice: record it in `$BK/notes.txt` with the date and the accepted risk, and skip this switch.
2. Operator: run the "Legacy lockdown SQL" (below). `echo $?` must be 0 and the last statement must print `f`. It doesn't affect the legacy site.
3. Add what you changed, and when, to `$BK/notes.txt`. Sign-ups stay off for the rest of the release, unless item 1 was an owner choice to keep them on.

## Step 5: Auth settings (Owner)

Do these after 4c and before the push. Menu names move around in the dashboard; search the Authentication section for the setting name.

| Setting | Where | Value | Call |
|---|---|---|---|
| Site URL | Authentication > URL Configuration | `https://www.movieclub.club` | Do it. |
| Redirect URLs | same page | `https://www.movieclub.club/**`, `https://movieclub.club/**`, `https://moveclub-git-design-system-multiclub-tyler-douglas-projects.vercel.app/**` | Do it. Exact hosts only. Never `https://*.vercel.app/**`, and not `*-tyler-douglas-projects.vercel.app` either: another project could be named to match, and confirmation links would then go to its site. SMS and password sign-in need no entry; confirmation emails do. |
| Phone sign-in | Authentication > Sign In / Providers > Phone | On, with a working SMS provider | Do it. Send a test code to a member's phone and check an existing member lands on their existing profile. |
| SMS countries | the SMS provider (for Twilio Verify: Geo Permissions and Fraud Guard) | US and Canada (+1) only | Your call. The app only offers +1, but the Auth API accepts any number, which is SMS pumping. Skip it only if a member has a non-+1 number. |
| SMS rate limit | Authentication > Rate Limits | Well under the default of 30 per hour | Your call. Low enough to cap the cost of abuse, high enough for a ballot night's logins. |
| CAPTCHA | Authentication > Attack Protection | **Leave off for this release.** | Blocked by code. With CAPTCHA on, Auth rejects every sign-up and login that lacks a `captchaToken`, and the frontend sends none. Turn it on together with a frontend change that sends a Turnstile token. |
| Minimum password length | Sign In / Providers > Email | 8 or more (the local config uses 6) | Do it. Existing passwords still work. |
| Leaked-password protection | Sign In / Providers > Email | On | Your call. Pro plan and above only. |
| Confirm email | Sign In / Providers > Email | On | Your call. Only with custom SMTP (Authentication > Emails > SMTP Settings): the built-in sender allows 2 emails per hour for the whole project, so almost nobody could sign up. Check that the "Confirm signup" template uses `{{ .ConfirmationURL }}`, and that step 2b showed no unconfirmed email accounts. |
| Allow new users to sign up | Sign In / Providers | Off, unless the owner chose to keep it on in 4c (recorded in notes). Step 13 decides. | Your call, later. |
| Cron | Database > Extensions | `pg_cron` enabled, if step 2b showed `available, not installed` | Do it. Then the push doesn't depend on `create extension` privileges. |
| Legacy API keys | Project Settings > API Keys | Leave enabled | Do it. The Edge Functions read the injected `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY`; Supabase retires legacy keys in early 2027, so plan that migration separately. |

## Step 6: Deploy the Edge Functions and set the TMDB secret

The legacy site doesn't use either function, so they go out before the push. Both check the caller's token themselves (`verify_jwt = false` in `supabase/config.toml` is deliberate).

```sh
rel supabase functions deploy tmdb letterboxd-sync --remote=$REF --use-api --no-verify-jwt --yes
```

`--use-api` bundles on Supabase's side, so it needs no Docker. Don't set `SUPABASE_URL` or the keys yourself: Supabase injects them.

The TMDB token comes from `supabase/functions/.env.mini`, which holds a reference and no value. `op inject` resolves it into a pipe, so the value never touches a command line, a file or the screen. Use the line for your machine:

```sh
rel bash -c 'supabase secrets set --remote=$REF --env-file <(op inject -i supabase/functions/.env.mini) --yes'        # laptop
rel bash -c 'supabase secrets set --remote=$REF --env-file <(op-mini inject -i supabase/functions/.env.mini) --yes'   # Mac Mini
```

TMDB accepts the long API Read Access Token or the 32-character v3 API key: the function sends a token shaped like a JWT as a Bearer header and anything else as `api_key`.

Check:

```sh
rel supabase functions list                         # tmdb and letterboxd-sync, both ACTIVE (Dashboard > Edge Functions: Verify JWT is off for both)
rel supabase secrets list                           # TMDB_READ_TOKEN is listed (digest only)
curl -s -o /dev/null -w '%{http_code}\n' -X POST https://pfzjqlnqszkkvaqonyge.supabase.co/functions/v1/tmdb
curl -s -o /dev/null -w '%{http_code}\n' -X POST https://pfzjqlnqszkkvaqonyge.supabase.co/functions/v1/letterboxd-sync
```

Both calls must print `401`: no token, no work. An authenticated call is part of step 11.

## Step 7: Record the existing migrations and dry-run

Prod has no migration history. Without a record, `db push` would try to apply the baseline and the two earlier migrations again. These commands change only the history table, so they can run before the window.

```sh
rel supabase migration list --remote=$REF       # local files on the left; Remote is empty (or has some of the three)
rel supabase migration repair --remote=$REF --status applied 20260515000000 20260516000000 20260516000001 --yes
rel supabase migration list --remote=$REF       # three versions with a Remote value, seven with only a Local value
rel supabase db push --remote=$REF --dry-run --skip-vault 2>&1 | tee "$BK/dry-run.txt"; echo "exit: $?"
```

Repair only the versions that step 2b showed missing. The dry run must list exactly these seven files and nothing else:

```
20261128000000  20261128000001  20261128000002  20261128000003
20261128000004  20261128000005  20261211000000
```

Every command above must exit 0. Stop if the dry run lists any of the three repaired versions, another file, or fewer than seven. The dry run lists files; it doesn't run their SQL. The restore rehearsal (step 4b) is what runs the SQL on the real data. `--skip-vault` keeps `config.toml` out of the push. Give `$BK/dry-run.txt` to the owner: nothing is applied until they sign it off in step 8.

## Step 8: Go or no-go and announce

The owner says go. All of these are true:

- [ ] Step 2 had no open stop, and the decisions are recorded. Any fix it asked for was made after 4b and is in `$BK/notes.txt`.
- [ ] The rehearsal environment was isolated (4a), the backup restored in it, its counts matched `restore-counts.txt`, and the environment has been deleted (4b). If any of that failed or was skipped, stop.
- [ ] 4c is done (sign-ups off, or the owner's recorded choice to keep them on; lockdown run), the Auth settings are done (step 5), and both functions answer `401` without a token (step 6).
- [ ] The project is not paused: `supabase projects list -o json | jq -r '.[] | select(.ref == "pfzjqlnqszkkvaqonyge") | .status'` prints `ACTIVE_HEALTHY` right now (run it on the laptop: the Mini's token has no Projects permission). A paused project can't take the push.
- [ ] The final commit is on `origin/design-system-multiclub` (`git status -sb` is clean and up to date), its Vercel preview is Ready and the preview is of that commit, and `supabase test db` passed on it.
- [ ] A pull request from `design-system-multiclub` to `main` is open: `gh pr create --base main --head design-system-multiclub --title "Multi-club release"`.
- [ ] The dry run listed exactly the seven (step 7), and the owner has read `$BK/dry-run.txt` and signs it off. Write "dry run approved" and the time in `$BK/notes.txt`. Nobody applies schema migrations without that sign-off.
- [ ] Members know when voting pauses (from the backup) and when the site is back. Pick a time away from a ballot's closing time; the club meets Fridays at 20:00 New York.
- [ ] You have an uninterrupted hour, this runbook open at "If something goes wrong", an owner reachable for dashboard actions, and an existing admin account that can receive SMS for the smoke test.

## Step 9: Push (the window starts)

Don't run this without the owner's go and the dry-run sign-off from step 8. If the project is paused or the backup did not restore, stop: nothing is pushed. From here the legacy site is broken until step 12.

```sh
rel supabase db query --remote=$REF --read-only "select current_user" 2>&1 | grep 'Target:'   # must show (pfzjqlnqszkkvaqonyge)
rel supabase db push --remote=$REF --skip-vault --yes 2>&1 | tee "$BK/push.log"; echo "exit: $?"
```

The exit must be 0 (`pipefail` makes the pipe report a failed `db push`). Anything else: stop, and see "If something goes wrong". CLI 3.5 doesn't print the data step's NOTICE messages, so a clean exit doesn't show the data came out right. Go straight to step 10.

## Step 10: Verify the database

```sh
rel supabase migration list --remote=$REF        # all ten versions have a Local and a Remote value
```

Compare `result` with `expect`, row by row. A row whose `expect` names a step 2 column must equal that column. Run these two statements:

```sh
q <<'SQL'
select 'realtime tables' as check, string_agg(tablename, ', ' order by tablename) as result, 'notifications, poll_votes, polls' as expect
  from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public'
union all select 'cron jobs', string_agg(jobname || ' [' || schedule || '] active=' || active::text, '; ' order by jobname), 'close-due-ballots [* * * * *] active=true; purge-cron-history [30 4 * * *] active=true' from cron.job
union all select 'storage policies', string_agg(policyname, ', ' order by policyname), 'headshots_delete_own_folder, headshots_insert_own_folder, headshots_select_clubmates, headshots_select_own_folder, headshots_update_own_folder' from pg_policies where schemaname = 'storage' and tablename = 'objects'
union all select 'headshots bucket', public::text || ', ' || coalesce(file_size_limit::text, 'no limit') || ', ' || coalesce(allowed_mime_types::text, 'any type'), 'false, 5242880, {image/jpeg,image/png,image/webp}' from storage.buckets where id = 'headshots'
union all select 'public tables without RLS', count(*)::text, '0' from pg_tables where schemaname = 'public' and not rowsecurity
union all select 'anon grants on public tables', count(*)::text, '0' from information_schema.role_table_grants where grantee = 'anon' and table_schema = 'public'
union all select 'legacy finalize_poll_close', coalesce(to_regprocedure('public.finalize_poll_close(uuid,text)')::text, 'gone'), 'gone'
union all select 'public views', string_agg(relname || ' ' || coalesce(reloptions::text, 'NO security_invoker'), ', ' order by relname), 'session_attendance {security_invoker=true}, vote_counts_by_option {security_invoker=true}' from pg_class where relnamespace = 'public'::regnamespace and relkind = 'v'
union all select 'definer functions without search_path', count(*)::text, '0' from pg_proc p where p.pronamespace in ('public'::regnamespace, 'private'::regnamespace) and p.prosecdef and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%')
order by 1
SQL

q <<'SQL'
select 'clubs' as check, count(*)::text as result, 'THE Movie Club, plus any test club' as expect from public.clubs
union all select 'members (active / all)', count(*) filter (where active) || ' / ' || count(*), 'all = legacy_users' from public.club_members
union all select 'users without a membership', count(*)::text, '0' from public.users u where not exists (select 1 from public.club_members m where m.user_id = u.id)
union all select 'active admins', count(*)::text, 'at least 1' from public.club_members where role = 'admin' and active
union all select 'polls without a nominator', count(*)::text, 'missing_nominator_after' from public.polls where nominator_id is null
union all select 'open polls (most in one club)', coalesce(max(n), 0)::text, 'at most 1' from (select count(*) as n from public.polls where closed_at is null group by club_id) t
union all select 'duplicate sessions set aside', count(*)::text, 'duplicate_sessions_removed' from private.migrated_duplicate_sessions
union all select 'decided polls without a winning option', count(*)::text, 'decided_no_matching_option' from public.polls p where p.closed_at is not null and p.winning_option_id is null and exists (select 1 from public.club_sessions s where s.poll_id = p.id and s.winning_movie_id is not null)
union all select 'Letterboxd names not parsed', count(*)::text, 'unparseable_letterboxd' from public.users where nullif(btrim(letterboxd_name), '') is not null and letterboxd_username is null
union all select 'sessions without a reel number', count(*)::text, '0' from public.club_sessions where reel_number is null
union all select 'invite code lengths', string_agg(l || ' chars x ' || n, ', ' order by l), '8 chars until you regenerate the code' from (select char_length(invite_code) as l, count(*) as n from public.clubs group by 1) c
union all select 'constraints left NOT VALID', coalesce(string_agg(conrelid::regclass::text || ' ' || conname, ', '), 'none'), 'none' from pg_constraint where connamespace = 'public'::regnamespace and not convalidated
order by 1
SQL
```

If `constraints left NOT VALID` lists anything, a legacy row breaks that length check. The check still guards new writes. Shorten the rows by hand (names and club titles to 60 characters, poll questions to 200), then run `alter table public.<table> validate constraint <name>;` through `w`.

Then run the security advisor, and about two minutes after the push check that the cron job ran:

```sh
rel supabase issues --remote=$REF --type security
q <<'SQL'
select j.jobname, d.status, d.start_time, left(d.return_message, 60) as message
from cron.job_run_details d join cron.job j on j.jobid = d.jobid
order by d.start_time desc limit 4
SQL
```

The advisor should list only warnings that signed-in users can run the public `SECURITY DEFINER` functions. Those are the club RPCs, and each one checks membership or admin rights itself. Anything about `anon`, tables without RLS, security-definer views or a mutable `search_path` is a stop. `close-due-ballots` must show `succeeded`.

## Step 11: Smoke test the preview

Open the stable preview alias while signed in to Vercel (previews are protected; don't switch that off). The preview talks to the **production** project, so everything you do there is real: write only in a disposable club, never in a legacy ballot. Sessions don't carry between the preview host and the production host.

Read-only, as an existing member or admin:

- Log in by SMS (with sign-ups off, existing numbers still work). You land on your existing profile, in THE Movie Club, with the migrated members, rotation order and past nights.
- The browser console shows no Content Security Policy violations (the release adds security headers in `vercel.json`): TMDB images, fonts and Supabase requests all load.
- Before the club's next ballot, the Ballot screen names the nominator the rotation should pick. If the data step left polls without a nominator, the rotation continues after the last ballot that has one.

Don't press "Match past films with TMDB" here. It sends every unmatched film to TMDB (step 14); it is not a check.

Writes, in a disposable club ("Start a club"): send a ballot (searching for a film calls the `tmdb` function, so this checks step 6 with a real token), vote from a second tab and watch the tally move without a reload (Realtime), close the ballot and see the winner, set a profile photo, replace it and clear it, and import a Letterboxd photo (calls `letterboxd-sync`). Then, signed in as a member who is not in that club, confirm they cannot open the photo's address. Remove the test club afterwards, in the SQL editor:

```sql
delete from public.clubs where id = '<test club id>';
```

It cascades to the club's members, ballots, sessions and notifications. If it is refused, leave the club in place and rename it in the Admin page.

Any failure: decide within minutes whether it is a quick fix (fix, push the branch, wait for the new preview) or a restore. See "If something goes wrong".

## Step 12: Merge `main` and verify production

```sh
git fetch origin
git log --oneline origin/design-system-multiclub..origin/main    # must print nothing: main has no commit the branch lacks
gh pr merge <pr number> --merge
```

If `main` moved, rebuild the preview and test again (step 11). With nothing new on `main`, the merge commit has the same files as the preview you tested. Vercel builds `main` and deploys it to production.

Wait for the production deployment to be Ready (Vercel dashboard, Deployments). Then check, on the canonical domain:

```sh
curl -sI https://www.movieclub.club/ | grep -i "^HTTP\|x-frame-options\|content-security-policy\|x-content-type-options\|referrer-policy"
curl -s -o /dev/null -w '%{http_code}\n' https://www.movieclub.club/club      # 200: deep links work (SPA rewrite)
curl -sI https://movieclub.club/ | grep -i "^HTTP\|^location"                 # 308 to https://www.movieclub.club
rel supabase issues --remote=$REF --type health                                    # no elevated error rates
```

In the browser: log in, open a deep link and refresh it, check one ballot page. The window is over. The legacy site is gone, so a revert of this merge doesn't bring it back.

## Step 13: Reopen sign-ups and share the invite link (Owner)

Do this only after steps 11 and 12 pass.

1. **Sign-ups.** Decide, then set Authentication > Sign In / Providers > "Allow new users to sign up". If the owner kept sign-ups on through the release, the switch is already on: note that in `$BK/notes.txt` and confirm the choice below.
   - On: needed for "Start a club" and for new members who join by link. Without CAPTCHA anyone can request SMS codes through the Auth API, for any number. Keep the SMS rate limit low and the +1 restriction from step 5, and watch the SMS bill. Turn CAPTCHA on once the frontend sends the token.
   - Off: the club stays closed. Add each new member in the dashboard (Authentication > Users), and they join with the link.
2. **Invite link.** The Admin page shows the club's link. To read the code from the database, look up THE Movie Club's id and print only that club's code, once, to the screen (not through `q`, which saves output):

   ```sh
   q <<< "select id, name, created_at from public.clubs where name = 'THE Movie Club' order by created_at limit 1"
   rel supabase db query --remote=$REF --read-only -o table "select invite_code from public.clubs where id = '<club id>'"
   ```

   The link is `https://www.movieclub.club/join/<code>`. The migrated club still has the 8-character code the data step generated. New and regenerated codes have 12 characters: press Regenerate on the Admin page first, then share the new link. Don't publish it until sign-up, confirmation emails and the checks in step 11 work.
3. **Inactive members (your call).** Members the old app marked inactive can rejoin with the link: the old app recorded no removals, so they have no `removed_at`. Only removals made from now on are blocked. To block them too (they then appear under Removed members on the Admin page, and an admin can add them back):

   ```sh
   q <<< "select count(*) from public.club_members where club_id = '<club id>' and not active and removed_at is null"
   w <<< "update public.club_members set removed_at = now() where club_id = '<club id>' and not active and removed_at is null"
   ```

4. **The club's night.** THE Movie Club starts on the default schedule: Fridays at 20:00 New York, 48 hours of voting, no location. Set the real values in the Admin page.
5. **Email confirmations on?** Sign up a test account on the production host, check the link in the email lands on `https://www.movieclub.club`, then delete the account.

## Step 14: Follow-ups

- **TMDB matching (optional).** The legacy films are already backfilled: on 2026-12-14 all 53 got TMDB metadata, 52 with a TMDB id (The White Lotus, a TV episode, borrows its season's art and has no TMDB id). So Admin > Match past films with TMDB only matters for future films that don't match. It sends every unmatched film to TMDB in one request. It skips what it can't match and creates no links for options the data step didn't link, so it does not guarantee a full backfill. Note the matched and unmatched totals and spot-check a few films. If the backlog is large and the request times out, run it again.
- **Cleanup.** Take the stable-alias entry out of the redirect list if you no longer test previews. Delete the Supabase token from the 1Password item, and the backups (`$BK` and the copy on the second machine), when you no longer need them.
- **Later.** Drop `private.migrated_users_legacy` and `private.migrated_duplicate_sessions` once the data is verified (their comments say so). Plan CAPTCHA (frontend token plus the dashboard switch) and the move off legacy API keys. Pin the Node version under Vercel Settings > Build and Deployment.
- **Don't let it pause again.** See step 0, item 4.

## Data-step results

The data step in `20261128000000` and the length checks in `20261211000000` can print NOTICE messages. CLI 3.5 doesn't show them, so don't wait for them. Step 2 predicts each result from counts, and step 10 confirms the state it leaves. The message texts are for reference (a run through `psql` shows them).

| Message | Step 2 predicts it when | Step 10 row | If it isn't what you expect |
|---|---|---|---|
| `set Tyler as the nominator of the "Final Marcy movie club" poll` | `target_missing_nominator` above 0 and `tylers` is 1 | polls without a nominator = `missing_nominator_after` | If the number is higher, the update didn't happen: set the nominator by hand (below). |
| `% users are named Tyler; set the nominator of the "Final Marcy movie club" poll by hand` (`%` is the number of Tylers) | `target_missing_nominator` above 0 and `tylers` is not 1 | the poll still has no nominator | Set it by hand (below). |
| `% polls have no nominator_id; check current_nominator before the first ballot` | `missing_nominator_after` above 0 | polls without a nominator | Informational. Check the next nominator in the app before the first ballot. |
| `removed % duplicate club_sessions rows (same poll_id)` | `duplicate_sessions_removed` above 0 | duplicate sessions set aside | Informational. The rows are in `private.migrated_duplicate_sessions`. |
| `closed % extra open polls (one open ballot per club)` | `extra_open_closed` above 0 | open polls (most in one club) is at most 1 | Informational. The newest open poll stayed open. |
| `% decided polls match no option text; winning_option_id left NULL` | `decided_no_matching_option` above 0 | decided polls without a winning option | Not a tie. Those polls show no winner until their option is linked by hand. Inspect them separately. |
| `no active admin in users.admin; promote one with update public.club_members set role = 'admin' ...` | `legacy_users` above 0 and `active_admins` is 0 | active admins is 0 | Promote a verified member (below) before the smoke test. |
| `% letterboxd_name values could not be parsed into a username` | `unparseable_letterboxd` above 0 | Letterboxd names not parsed | Those members enter their username on their profile. |
| `release_hardening: existing public.users rows break users_display_name_check; ...` | `long_display_names` above 0 | constraints left NOT VALID | Shorten the names, then validate the constraint (step 10). |
| `release_hardening: existing public.club_members rows break club_members_club_title_check; ...` | `long_club_titles` above 0 | constraints left NOT VALID | Same, for club titles. |
| `release_hardening: existing public.polls rows break polls_question_check; ...` | `long_poll_questions` above 0 | constraints left NOT VALID | Same, for poll questions. |
| `constraint "..." of relation "..." does not exist, skipping` (about eleven) | always | none | Harmless. It is `drop constraint if exists` before the checks are created. |

**Set the nominator by hand.** Never with a question-only `update`. Find the one poll and the one member, check them privately, then repair that poll by its id. `<poll id>` and `<user id>` come from the first two statements.

```sh
q <<'SQL'
select id, created_at, question from public.polls
where question = 'Final Marcy movie club' and nominator_id is null
  and date '2025-08-21' in ((created_at at time zone 'UTC')::date, (created_at at time zone 'America/New_York')::date)
SQL
q <<< "select id, display_name, created_at from public.users where display_name = 'Tyler'"
w <<< "update public.polls set nominator_id = '<user id>' where id = '<poll id>' and question = 'Final Marcy movie club' and nominator_id is null"
```

**Promote an admin.** Look up the club id and its active members with `q`, confirm the person, then:

```sh
q <<< "select m.user_id, u.display_name from public.club_members m join public.users u on u.id = m.user_id where m.club_id = '<club id>' and m.active order by u.display_name"
w <<< "update public.club_members set role = 'admin' where club_id = '<club id>' and user_id = '<verified user id>' and active"
```

## Legacy lockdown SQL

Run it only on the legacy schema: in step 4c (before the push), or on a restored backup (below). After the release the first statement fails, because `finalize_poll_close` no longer exists. The old frontend never calls `finalize_poll_close` and never reads as `anon` (every data route requires a login, and it reads `get_all_attendance` and `get_vote_summary` as a signed-in user), so none of this affects it.

```sh
w <<'SQL'
begin;
revoke all on function public.finalize_poll_close(uuid, text) from public, anon, authenticated;
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on all tables in schema public from anon;      -- includes the vote_counts_by_option view (not security_invoker)
revoke all on all sequences in schema public from anon;
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated;
alter default privileges for role postgres revoke execute on functions from public;
commit;
SQL
# check: expect f
q <<< "select has_function_privilege('anon', 'public.finalize_poll_close(uuid,text)', 'EXECUTE')"
```

It can't narrow the `*_authenticated_all` and `users_authenticated_select` policies: the old app writes polls, options, votes and sessions directly. While the legacy frontend is live, keep "Allow new users to sign up" off, so that only existing members hold a signed-in session.

## If something goes wrong

| Situation | What to do |
|---|---|
| `create extension pg_cron` is refused during the push | Enable Cron in the dashboard (Database > Extensions), then run step 9 again. |
| A migration fails during the push | Each file runs in its own transaction: the failing file rolls back, earlier files stay applied, later ones wait. Don't rerun `repair` and don't drop objects by hand. Run `rel supabase migration list --remote=$REF`, read the error, and compare the step 10 statements with what the failing file does. Fix the file (a file that is already applied is never edited: add a new migration), commit, dry-run again, push again. If `20261128000000` itself fails, nothing changed and the legacy site still works. |
| A check in step 10 or 11 fails | The legacy site is already broken, so reverting the frontend doesn't help. Prefer fixing forward: fix, push the branch, wait for the new preview, test, merge. Restore only if the fix will take long (below). |
| The new frontend is broken after the merge | Fix forward on `main`. A Vercel rollback or a `git revert` brings back the old frontend, which can't read the migrated schema, so use either only together with a database restore. |
| The data step gave wrong results | Compare step 10 with step 2. `private.migrated_users_legacy` and `private.migrated_duplicate_sessions` hold what the data step removed. Check the rows privately and correct them by hand with `w`. |
| You stop before the push | The legacy site keeps running. Keep sign-ups off until the owner decides otherwise (the old value is in `$BK/notes.txt`). Undo the history repair: `rel supabase migration repair --remote=$REF --status reverted 20260515000000 20260516000000 20260516000001 --yes`. The functions and the secret can stay. |

**Full rollback.** Decide quickly: every hour adds writes that a restore loses.

1. Restore into a new project, not over production. The owner creates it (a new, possibly billable resource) and authorizes it. Use the `psql` restore commands of step 4b, aimed at the new project's Session pooler string (Connect panel) instead of `$LOCAL`, and set its password with `read -rs PGPASSWORD; export PGPASSWORD` rather than inside the string. Leave the Storage object rows out of the data: the file upload recreates them and fails with 409 on existing rows. Filter them with `awk '/^COPY "storage"."objects" /{skip=1} !skip{print} skip&&/^\\\.$/{skip=0}' "$BK/data.sql" > "$BK/data-restore.sql"` and restore that file. Then, from the laptop (Storage never runs on the Mini), upload both folders: `supabase storage cp -r "$BK/storage/headshots" ss:/// --remote=<new ref> --experimental --yes`, and the same for `assets`. The dumps don't carry Auth settings, SMS, redirect URLs, Realtime or extensions: set them again from `$BK/notes.txt`. A dashboard backup (paid plans) can restore in place or to a new project; use the restore path you noted in step 3c.
2. In the restored project run the "Legacy lockdown SQL", and keep sign-ups off while the legacy frontend is live.
3. Point Vercel at the restored project: set `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` in the Production environment, and rebuild the last good production commit. Vite bakes these values into the build, so redeploying an old build would keep the old project's URL. Roll the frontend and the database back together.
4. Members sign in again: sessions don't carry to a new project.

Restoring over production overwrites everything written since the backup, and the logical dumps don't restore Storage files, Auth settings or Edge Functions. Do it only with the owner's explicit approval. This runbook doesn't rehearse it.

## Running from the Mac Mini

The Mini is a ship machine: it can run every command in this runbook. Dashboard steps (0, the sign-up switch in 4c, 5 and 13) stay with the owner. Secrets come only from 1Password, vault `Mac-Mini`, item `MovieClub Env Secrets`, through `op-mini` (it calls `op` with a read-only service account). `op-mini run` puts the values in the command's environment and masks them in its output. Nothing resolved is written to disk, and you never export `OP_SERVICE_ACCOUNT_TOKEN`. A tool being installed on the Mini does not mean the Mini has its credential: the prerequisite checks below test each login.

### One-time setup (Owner)

Fields in the item. The names are the environment variable names.

| Field | Used for | Status |
|---|---|---|
| `SUPABASE_ACCESS_TOKEN` | Supabase CLI login for every command | **Add it.** |
| `SUPABASE_DB_PASSWORD` | database login for dump, push and repair | Already in the item. |
| `TMDB_READ_TOKEN` | the Edge Function secret (step 6), through `supabase/functions/.env.mini` | Already in the item. |
| `VERCEL_TOKEN` | optional: Vercel CLI checks | Add it only if you want them. |

Create the access token in the Supabase dashboard (Account > Access Tokens). The CLI takes only user-level tokens: project and organization tokens are rejected. If the dashboard offers scopes, grant exactly these and nothing else:

- Database: read and write
- Migrations: read and write
- Edge Functions: read and write
- Edge function secrets: read and write
- Advisors: read

Do not grant Project settings, API keys or API key secrets. With those left out, a leaked Mini token can run migrations, functions, secrets and SQL, but it cannot change project settings or read the project's API keys. That is why the Mini is never linked: linking the repo needs those permissions, so every command names the project with `--remote=$REF` instead. The same missing permissions mean the Mini can't run `supabase projects list` (it needs the Projects permission). Storage is the other exception: its API uses the project's secret API key, which this token can't read, so the Storage steps (3b and any storage copy) run from the laptop, which logs in with `supabase login`. Delete the token after the release if the Mini won't ship regularly.

`supabase/.env.release.mini` holds only the references to the first two fields. Check the item's shape without printing a value (labels, types and lengths only):

```sh
op-mini item get "MovieClub Env Secrets" --vault Mac-Mini --format json | jq -r '.fields[] | select(.label != null and .label != "") | [.label, .type, ((.value // "") | tostring | length)] | @tsv'
```

### Prerequisites on the Mini

Check these before the window. Each check proves a credential, not just a tool: a tool on PATH does not mean the Mini has its login.

| Need | Check | If it fails |
|---|---|---|
| Repo current, on the release branch | `cd ~/dev/movieclub && git pull --ff-only && git status -sb` | Pull; the Mini's local database needs `supabase migration up` after new migrations arrive. |
| Docker running | `docker info > /dev/null` | Start the Docker runtime (OrbStack). `db dump` runs pg_dump in a container. Step 4 never uses the Mini's dev stack. A container rehearsal (4a) may use this Docker, if its checks pass. |
| Isolated rehearsal environment | The checks of step 4a | Not available: stop at step 4. Never use the Mini's dev stack for the restore. |
| `psql` and `pg_dump` (libpq) | `psql --version` | `brew install libpq`, then put `/opt/homebrew/opt/libpq/bin` on PATH in `~/.zshenv` (ssh commands read it). libpq is keg-only. |
| `jq` | `jq --version` | Install it. |
| Supabase token | `op-mini run --env-file=supabase/.env.release.mini -- supabase functions list --remote=$REF` | A reference that can't be resolved means the owner has not added `SUPABASE_ACCESS_TOKEN` to the item yet. A permission error means the token has the wrong scopes (see above). Installing the CLI does not give the Mini this credential. |
| GitHub login, for the merge | `gh auth status` | `gh auth login`. Having `gh` installed is not a login. The Mini has its own; nothing is copied from the laptop. |
| Vercel CLI (optional) | `op-mini run --env-file=supabase/.env.release.mini --env-file=<(printf 'VERCEL_TOKEN=op://Mac-Mini/MovieClub Env Secrets/VERCEL_TOKEN\n') -- vercel whoami` | The CLI can be installed without the `VERCEL_TOKEN` field, and then it can't sign in. Optional. |
| Supabase CLI 3.5.0 | `supabase --version` | Install that version. |

The Mini's libpq is newer than the server (psql 19, Postgres 17). That is fine for `psql`. Take backups with `supabase db dump`, which runs a container matched to the server, not with the host's `pg_dump`.

### Run it

```sh
ssh agent@mac-mini                  # then: zsh -l
cd ~/dev/movieclub
export REF=pfzjqlnqszkkvaqonyge     # the Mini is not linked: every remote command takes --remote=$REF
```

Nothing is linked on the Mini, so nothing is written to `supabase/.temp/`. Then follow the runbook from step 1, with the Mini line for `rel`:

```sh
rel() { op-mini run --env-file=supabase/.env.release.mini -- "$@"; }
```

Every `rel supabase …` in the runbook is then `op-mini run --env-file=supabase/.env.release.mini -- supabase …`. Each ssh command is a new shell, so either work in one session (tmux) or start every command string with the setup lines of step 1.

Without a terminal (`ssh` with a command, an agent) the CLI can't ask for confirmation. The commands that change the project already carry `--yes`; add it to nothing else.

### The commands as they run on the Mini

The shapes that are more than a plain prefix are SQL on stdin, output piped to `tee`, and `<(...)` inside `bash -c`. `$BK` is the backup folder from step 1. Keep `set -o pipefail` on (step 1), and read `echo $?` after each command that changes the project.

```sh
# Read-only SQL (step 2, 10): the statement comes from stdin
op-mini run --env-file=supabase/.env.release.mini -- supabase db query --remote=$REF --read-only -o table -f /dev/stdin <<'SQL'
select 1
SQL

# Backup (step 3)
op-mini run --env-file=supabase/.env.release.mini -- supabase db dump --remote=$REF --role-only -f "$BK/roles.sql"
op-mini run --env-file=supabase/.env.release.mini -- supabase db dump --remote=$REF -f "$BK/schema.sql"
op-mini run --env-file=supabase/.env.release.mini -- supabase db dump --remote=$REF --data-only --use-copy -x "storage.buckets_vectors" -x "storage.vector_indexes" -f "$BK/data.sql"
# Storage (step 3b) runs from the laptop, not from the Mini (see the token scopes above).

# Functions and the TMDB secret (step 6). The process substitution must sit inside the bash -c.
op-mini run --env-file=supabase/.env.release.mini -- supabase functions deploy tmdb letterboxd-sync --remote=$REF --use-api --no-verify-jwt --yes
op-mini run --env-file=supabase/.env.release.mini -- bash -c 'supabase secrets set --remote=$REF --env-file <(op-mini inject -i supabase/functions/.env.mini) --yes'

# History, dry run, push (steps 7 and 9)
op-mini run --env-file=supabase/.env.release.mini -- supabase migration repair --remote=$REF --status applied 20260515000000 20260516000000 20260516000001 --yes
op-mini run --env-file=supabase/.env.release.mini -- supabase db push --remote=$REF --dry-run --skip-vault
op-mini run --env-file=supabase/.env.release.mini -- supabase db push --remote=$REF --skip-vault --yes 2>&1 | tee "$BK/push.log"; echo "exit: $?"

# SQL writes (lockdown, manual fixes): the statement comes from stdin. Untested with the scoped token (see `w` in step 1).
op-mini run --env-file=supabase/.env.release.mini -- supabase db query --remote=$REF --yes -f /dev/stdin <<'SQL'
select 1
SQL

# Checks (steps 1, 6, 10 and 12). `projects list` is laptop-only (it needs the Projects permission).
op-mini run --env-file=supabase/.env.release.mini -- supabase functions list --remote=$REF
op-mini run --env-file=supabase/.env.release.mini -- supabase secrets list --remote=$REF
op-mini run --env-file=supabase/.env.release.mini -- supabase migration list --remote=$REF
op-mini run --env-file=supabase/.env.release.mini -- supabase issues --remote=$REF --type security
```

### Vercel from the Mini (optional)

Add the `VERCEL_TOKEN` field first. A second `--env-file` supplies it, so the release file stays free of an optional field:

```sh
op-mini run --env-file=supabase/.env.release.mini --env-file=<(printf 'VERCEL_TOKEN=op://Mac-Mini/MovieClub Env Secrets/VERCEL_TOKEN\n') \
  -- vercel ls moveclub --scope tyler-douglas-projects --environment production --limit 3
```

The Git integration deploys `main`; don't run `vercel --prod` as a substitute for the merge.

## Local tests

`supabase test db` runs against the local stack, not prod. The last run was 336 tests in 9 files. The `supabase/tests/` folder has 9 `.sql` files: seven pgTAP test files (including `release_hardening.test.sql`), `legacy_check.sql` (a manual check, not pgTAP) and `legacy_fixture.sql` (fixture data, not pgTAP). Check the count on your run.
