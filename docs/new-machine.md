# New machine setup

Set up a working copy of the movieclub repo for local development. For the production release, see `docs/production-push.md`.

Secret values (passwords, tokens, keys) are not in the repo. Keep them in your password manager and paste them into the env files below. Do not print or commit them.

Local development needs no production credentials: the app talks to the local Supabase stack, and the only secret it uses is the TMDB token for the Edge Functions.

## 1. Install tools

| Tool | Install |
|---|---|
| Node.js (LTS) | nodejs.org or your version manager. The repo pins no version; Vite 6 needs Node 18, 20 or 22+. |
| Docker | Docker Desktop (docker.com) or another Docker-compatible runtime such as OrbStack. Start it before `supabase start`. |
| Supabase CLI | `brew install supabase/tap/supabase` (macOS). The repo's `supabase/config.toml` uses the CLI 3 section names (`[local_smtp]`), so use CLI 3 or newer. |

## 2. Clone the repo

```sh
git clone git@github.com:tddouglas/movieclub.git   # or https://github.com/tddouglas/movieclub.git
cd movieclub
git checkout design-system-multiclub   # until it is merged into main
npm install
```

The SSH URL needs a GitHub SSH key on the machine. Without one, use the HTTPS URL (the Mac Mini does).

## 3. Start the local stack

```sh
supabase start
```

The first start on a fresh Docker volume applies `supabase/migrations/` and the seed data (`supabase/seed.sql`). If the seed accounts are missing, or to get a clean seeded database at any time, run `supabase db reset`. The local API runs on port 54331 (`api.port` in `supabase/config.toml`), the database on 54322, Studio on 54323 and the email inbox (Mailpit) on 54324.

`supabase start` prints the local keys. To print them again later, run `supabase status` (or `supabase status -o env`).

## 4. Create the env files

Local development needs two gitignored files:

| File | Keys |
|---|---|
| `.env.development.local` | `VITE_SUPABASE_URL=http://127.0.0.1:54331`, `VITE_SUPABASE_PUBLISHABLE_KEY` (local key from step 3) |
| `supabase/functions/.env` | `TMDB_READ_TOKEN` (from your password manager). On the Mac Mini, skip this file; see the Mac Mini section. |

Write the first file without copying the key by hand:

```sh
printf 'VITE_SUPABASE_URL=http://127.0.0.1:54331\nVITE_SUPABASE_PUBLISHABLE_KEY=%s\n' \
  "$(supabase status -o env | sed -n 's/^PUBLISHABLE_KEY="\(.*\)"$/\1/p')" > .env.development.local
```

Optional: `.env` with `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` for the production project. Only `npm run build` and `npm run preview` read it; production itself gets these two values from the Vercel project settings. `npm run dev` reads `.env` too, but `.env.development.local` overrides it. If that file is missing, `npm run dev` would talk to production, so check it exists. Do not put `SUPABASE_DB_PASSWORD` or `TMDB_READ_TOKEN` in `.env`: nothing in the repo reads them from there. The Edge Functions read `TMDB_READ_TOKEN` from the `--env-file` below (locally) or from `supabase secrets` (production).

Rules:

- `TMDB_READ_TOKEN` is server-side only. Never prefix it with `VITE_`.
- `SUPABASE_DB_PASSWORD` stays out of the frontend and out of the repo. It is only needed for `supabase link` and `supabase db push` (step 7).

## 5. Run the app

Separate terminals, from the repo root:

| Terminal | Command | Purpose |
|---|---|---|
| 1 | `supabase functions serve --env-file supabase/functions/.env` | Edge Functions (`tmdb`, `letterboxd-sync`). On the Mac Mini: `npm run functions:mini`. |
| 2 | `npm run dev` | Vite dev server. Open the URL it prints (port 5173). |

In development, the login page has a "Log in as…" list of the seed accounts (`<name>@local.test`). Pick one to log in; no SMS or password is needed. Production login is unchanged. Emails the local auth sends (invites, magic links) show up in Mailpit at http://127.0.0.1:54324.

## 6. Verify the setup

Run these from the repo root. Each takes seconds to a minute.

| Check | Command | Expected |
|---|---|---|
| Types | `npx vue-tsc -p tsconfig.app.json --noEmit` | Exit 0 |
| Build | `npm run build` | Exit 0. It runs `vue-tsc` then `vite build`; it does not need any env file. |
| Database tests | `supabase test db` | `Files=8`, `Tests=287`, `Result: PASS`. The 8 files are 6 pgTAP tests plus `legacy_check.sql` and `legacy_fixture.sql` (manual legacy-migration helpers, not pgTAP). The count is from the last run; check it on yours. |
| App | Open the dev URL, use "Log in as… Tyler" | The home page loads with THE Movie Club's open ballot. |

## 7. Link the Supabase project (optional)

Only needed on a machine that will ship to production (`docs/production-push.md` uses `--linked`). Local development, the tests and the Edge Functions do not need it. Skip it on the Mac Mini.

```sh
supabase login
supabase link --project-ref pfzjqlnqszkkvaqonyge
```

`link` does not change the remote database; it writes `supabase/.temp/` (gitignored). Do not run `db push` from a new machine until you have read `docs/production-push.md`.

## 8. Design handoff (optional)

The design handoff is reference material only; nothing in the app or the Edge Functions reads it. It is not in the repo. Copy it from `~/Downloads/movieclub/design-handoff/` to any private folder outside the repo (`docs/features-plan.md` and the comments in `tailwind.preset.js` and `src/styles/components.css` refer to it by that Downloads path). Do not commit it. Its `assets/stills/` folder is unlicensed; never ship it or commit it.

## 9. Agent config (optional)

To carry over the personal agent setup, copy `~/.omp/agent/AGENTS.md` and the `~/.omp/agent/rules/` folder. Do not copy the other files in `~/.omp/agent/` (databases, `mcp.json`, session data): they can hold tokens and machine-specific state. Compare the `rules/` folder on both machines; AGENTS.md can refer to rule files that are missing on the other side.

## Mac Mini (1Password service account)

The Mac Mini gets its secrets from 1Password, vault `Mac-Mini`, item `MovieClub Env Secrets`. The Mini never signs in to 1Password. It uses the `op-mini` wrapper, which calls `op` with a read-only service account token: it can read secrets but not change them.

On the Mini you need only `.env.development.local` (step 4). `supabase/functions/.env` is not used: the Edge Function secret comes from 1Password. `.env` is optional, as on any machine.

`supabase/functions/.env.mini` holds only references. Local Supabase keys still come from `supabase start` into `.env.development.local`, as in steps 3 and 4. From the repo root:

```sh
supabase start
# write .env.development.local (step 4), then, in two separate terminals:
npm run functions:mini
npm run dev
```

`npm run functions:mini` serves the Edge Functions with `TMDB_READ_TOKEN` resolved by `op-mini inject` through a pipe. You never write it to a file. While the server runs, the Supabase CLI keeps a copy in `supabase/.temp/start-secrets/` (mode 0600, gitignored) and removes it when the server stops.

To add a secret, add the field to the item in 1Password and a reference line to `supabase/functions/.env.mini`.

The Mini is not used for production pushes. `SUPABASE_DB_PASSWORD` is in the item for `supabase link` only, in case you decide to link the Mini (`link` also needs `supabase login` or `SUPABASE_ACCESS_TOKEN`). The CLI reads the password from the environment, so pass it inline and never print it:

```sh
SUPABASE_DB_PASSWORD="$(op-mini read 'op://Mac-Mini/MovieClub Env Secrets/SUPABASE_DB_PASSWORD')" supabase link --project-ref pfzjqlnqszkkvaqonyge
```
