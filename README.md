# Movie Club

![Movieclub Website Banner](src/assets/github/movie_club_banner.png)


## Table of Contents

1. [Project Overview](#project-overview)
2. [Features](#features)
3. [Local Development](#local-development)
4. [Usage](#usage)
5. [Deployment](#deployment)
6. [Contributing](#contributing)
7. [License](#license)
8. [Contact](#contact)

---

## Project Overview

**Movie Club** is a community-driven platform where users can discover, discuss, and rate movies. It aims to
bring together film enthusiasts of all levels, allowing them to set up groups to facilitate in-person film viewings, 
discussion, and reviews. 

![Screenshot of the Movieclub Website Home Page](src/assets/github/club_screenshots.png)

---

## Features
- **Multi-Club Setup**  
  Start a club during onboarding or join one with an invite link. Belong to several clubs and switch between them from the club switcher.

- **Live Ballots**  
  Nominators send a ballot with a deadline. Members pick a film, lock in their vote, and can change it until the ballot closes. Counts stay hidden until then.

- **Winner Reveal & Tie-Break**  
  The result screen reveals the winner when the ballot closes. A tie stays open until the nominator or a club admin breaks it.

- **Nomination Rotation**  
  Each club gets a random nomination rotation. Admins can reorder or reshuffle it, and members are notified when it is their turn. An admin can send the ballot for whoever's turn it is; it goes out as that member's picks.

- **Film Search & Watchlist**  
  Nominators search TMDB for 1 to 4 films, add a note for the club, and pick from their Letterboxd watchlist.

- **Schedule & RSVP**  
  See the next screening, RSVP as going, maybe, or can't make it, and export the screening to your calendar as an .ics file.

- **Member Stats & Nap Log**  
  Stats and trivia for every member, plus a log of who fell asleep at each screening. Any member can log a nap, and the logger or the person who fell asleep can delete it.

- **Letterboxd Sync**  
  Import public Letterboxd reviews by username, and upload a watchlist CSV export to bring in your watchlist.

- **Profile Photos**  
  Upload a photo (cropped square) or use your Letterboxd avatar by pasting its image address. Photos are visible only to people who share a club with you.

- **Watch History**  
  Each screening keeps its winner, attendance, and RSVPs on record, and member stats roll them up.

- **In-App Notifications**  
  A bell and unread feed cover ballots opening and closing, winners, tie-breaks, and your turn in the rotation.

- **Club Admin**  
  Admins manage club settings, invite links, members, roles, and rotation from one page.

- **Public Landing Page**  
  A landing page introduces Movie Club. Logged-in users go straight to their club.

- **Toast Messages**  
  Confirmations and errors appear as short toasts.

- **Responsive UI**  
  Mobile first design enables easy use by anyone on a couch, in the theater, or on the go.

- **User Authentication**  
  Users log in with email, and only club members can see a club's ballots, schedule, and stats.

---

## Local Development

1. **Clone and Install**
   ```bash
   git clone https://github.com/YourUserName/Movieclub-Website.git
   cd Movieclub-Website
   npm install
   ```

2. **Start the Local Supabase Stack**
   ```bash
   supabase start
   ```
   Docker Desktop must be running. The local API listens on `http://127.0.0.1:54331`, set by `api.port` in `supabase/config.toml`. The CLI default of 54321 is avoided because macOS's iPhone USB service can claim it. The database is on 54322.

3. **Configure the Frontend**
   Create `.env.development.local` in the project root:
   ```bash
   VITE_SUPABASE_URL=http://127.0.0.1:54331
   VITE_SUPABASE_PUBLISHABLE_KEY=<publishable key from supabase status>
   ```

4. **Add the TMDB Key for Edge Functions**
   Create `supabase/functions/.env`:
   ```bash
   TMDB_READ_TOKEN=<your TMDB v3 API key>
   ```
   In a second terminal, serve the `tmdb` and `letterboxd-sync` functions and leave it running:
   ```bash
   supabase functions serve --env-file supabase/functions/.env
   ```

5. **Start the Frontend**
   ```bash
   npm run dev
   ```
   Vite serves the app at `http://localhost:5173`.

6. **Load the Seed Data**
   ```bash
   supabase db reset
   ```
   This rebuilds the local database from the migrations and loads `supabase/seed.sql`. Every seed login is `<name>@local.test` with the password `movieclub`. In local development the login page hides SMS and shows a one-click "Log in as…" list of these accounts; production keeps email and SMS login.
   - `tyler`: admin of THE Movie Club and the nominator of the open ballot
   - `maya`: admin of Sunday Matinee
   - `sam`: next in the THE Movie Club rotation
   - `jules`, `ana`, `ben`, `cleo`, `dev`, `eli`, `fran`, `gus`: members
   - `newbie`: no club, for testing onboarding

7. **Run the Tests**
   ```bash
   supabase test db
   ```
   This runs the pgTAP tests in `supabase/tests/`.

   `supabase/tests/legacy_check.sql` checks the legacy data migration and is not a pgTAP test. It needs a specific sequence of commands against the migrated legacy fixture, so follow the procedure in its header comment. Without the fixture, `supabase test db` reports it as skipped.

The `.env.development.local` and `supabase/functions/.env` files are gitignored. Do not commit them.

Setup on a new machine is in [docs/new-machine.md](docs/new-machine.md), and the production push checklist is in [docs/production-push.md](docs/production-push.md).

---

## Usage

1. Sign Up / Login
   - Register a new account via the /signup route.
   - Log in through the /login route using your credentials.
   - With no club yet, onboarding asks you to start a club or join one. Invite links look like `/join/:code`.

2. Switch Clubs
   - Use the club switcher to move between your clubs. Your choice is remembered in this browser.

3. Nominate Films
   - When it is your turn in the rotation, pick 1 to 4 films from TMDB search or your watchlist.
   - Add a note for the club, set the closing time, screening time, and location, then send the ballot.

4. Vote
   - Pick a film and tap "Lock in my vote". Until the ballot closes, you can change your vote.
   - Counts and individual votes stay hidden until the ballot closes. Ballots close at their deadline, or early when the nominator or an admin closes them.

5. Results and Tie-Breaks
   - When a ballot closes, the result screen reveals the winner.
   - If the top films tie, the nominator or a club admin breaks the tie from the result screen. Members are notified.

6. Schedule and RSVP
   - RSVP on the Schedule page and add the screening to your calendar with the .ics export.

7. Stats, Profile, and Letterboxd
   - Member stats, trivia, and the nap log live under Stats.
   - On your Profile, upload a photo or use your Letterboxd avatar, set your Letterboxd username to sync reviews, or upload a watchlist.csv export to import your watchlist.

8. Admin
   - Club admins manage settings, invite links, members, roles, and rotation from the admin page.

---

## Deployment

The frontend deploys to Vercel. In the Vercel project settings, set `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` to the production project.

The backend is deployed with the Supabase CLI. Link the production project once with `supabase link --project-ref <project-ref>`, then run:
```bash
supabase db push
supabase functions deploy tmdb letterboxd-sync
supabase secrets set TMDB_READ_TOKEN=<your TMDB v3 API key>
```

`supabase db push` applies the migrations in `supabase/migrations/`. Never push the seed: do not add `--include-seed`, because `supabase/seed.sql` is for local development only.

### Images

Film images come from TMDB at runtime. Never ship the design handoff stills (`assets/stills/`). Films without a TMDB image fall back to a typographic card.

This product uses the TMDB API but is not endorsed or certified by TMDB.

---

## Contributing

Contributions are welcome! To contribute:

1. Fork the repository.

2. Create a feature branch:
   ```bash
   git checkout -b feature/my-new-feature

3. Commit your changes:
   ```bash
   git commit -m "Add new feature"
   
4. Push the branch:
   ```bash
   git push origin feature/my-new-feature
   
5. Open a pull request describing your changes.

Please ensure that your contributions include tests and adhere to the project's coding standards.

---

## License

This project is licensed under the MIT License.
```
Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the “Software”), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

---

## Contact

- Project Maintainer: Tyler
- Website: movieclub.com

For questions, issues, or suggestions, please open an issue in the repository or reach out directly.
<!-- PLACEHOLDER for additional images or badges, such as build status or test coverage badges. Example: ![Build Status Badge](path/to/build_status_badge.png) -->

