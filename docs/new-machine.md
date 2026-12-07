# New machine setup

Set up a working copy of the movieclub repo for local development. For the production release, see `docs/production-push.md`.

Secret values (passwords, tokens, keys) are not in the repo. Keep them in your password manager and paste them into the env files below. Do not print or commit them.

## 1. Install tools

| Tool | Install |
|---|---|
| Node.js (LTS) | nodejs.org or your version manager |
| Docker Desktop | docker.com. Start it before `supabase start`. |
| Supabase CLI | `brew install supabase/tap/supabase` (macOS) |

## 2. Clone the repo

```sh
git clone git@github.com:tddouglas/movieclub.git
cd movieclub
git checkout design-system-multiclub
npm install
```

## 3. Create the env files

Three files, all gitignored. Values come from your password manager, except the local publishable key, which comes from `supabase start` (step 5).

| File | Keys |
|---|---|
| `.env` | `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_DB_PASSWORD`, `TMDB_READ_TOKEN` |
| `.env.development.local` | `VITE_SUPABASE_URL=http://127.0.0.1:54331`, `VITE_SUPABASE_PUBLISHABLE_KEY` (local key from step 5) |
| `supabase/functions/.env` | `TMDB_READ_TOKEN` |

Rules:

- `TMDB_READ_TOKEN` is server-side only. Never prefix it with `VITE_`.
- `SUPABASE_DB_PASSWORD` stays out of the frontend.

## 4. Link the Supabase project

```sh
supabase login
supabase link --project-ref pfzjqlnqszkkvaqonyge
```

`link` is read-only for the remote database. Do not run `db push` from a new machine.

## 5. Start the local stack

```sh
supabase start
supabase db reset
```

`supabase start` prints the local keys. Copy the publishable key into `.env.development.local` (step 3). The local API runs on port 54331 (`api.port` in `supabase/config.toml`).

`supabase db reset` rebuilds the local database from `supabase/migrations/` and loads the seed data.

## 6. Run the app

Three terminals, from the repo root:

| Terminal | Command | Purpose |
|---|---|---|
| 1 | `supabase functions serve --env-file supabase/functions/.env` | Edge Functions (`tmdb`, `letterboxd-sync`) |
| 2 | `npm run dev` | Vite dev server. Open the URL it prints. |
| 3 | `supabase test db` | Optional. Runs the pgTAP tests. |

In development, the login page has a "Log in as…" list of the seed accounts. Pick one to log in; no SMS or password is needed. Production login is unchanged.

Expected test result: 287 tests in 8 files, per the last run. Check the count on your run.

## 7. Design handoff

The design handoff is not in the repo. Copy it from `~/Downloads/movieclub/design-handoff/` to a private location. Do not commit it. Its `assets/stills/` folder is unlicensed; never ship it or commit it.

## 8. Agent config (optional)

To carry over the personal agent setup, copy `~/.omp/agent/AGENTS.md` and the `~/.omp/agent/rules/` folder.

## Mac Mini (1Password service account)

The Mac Mini gets its secrets from 1Password, vault `Mac-Mini`, item `MovieClub Env Secrets`. The Mini never signs in to 1Password. It uses the `op-mini` wrapper, which calls `op` with a read-only service account token: it can read secrets but not change them.

`supabase/functions/.env.mini` holds only references. Local Supabase keys still come from `supabase start` into `.env.development.local`, as in step 5. From the repo root:

```sh
supabase start
npm run functions:mini
npm run dev
```

`npm run functions:mini` serves the Edge Functions with `TMDB_READ_TOKEN` resolved by `op-mini inject` through a pipe, never written to disk.

To add a secret, add the field to the item in 1Password and a reference line to `supabase/functions/.env.mini`.

`SUPABASE_DB_PASSWORD` is in the item for `supabase db push` and `supabase link`. The CLI reads it from the environment, so pass it inline:

```sh
SUPABASE_DB_PASSWORD="$(op-mini read 'op://Mac-Mini/MovieClub Env Secrets/SUPABASE_DB_PASSWORD')" supabase db push
```
