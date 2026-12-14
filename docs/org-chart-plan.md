# Org chart plan

How to replace the hand-made org chart picture (`supabase_assets/movieclub_orgchart.png`, and the club-scoped copy the stopgap serves from `assets/clubs/<club_id>/org-chart.png`) with a chart the app draws from members' titles and positions. This is a plan: nothing in it has been run, and no migration, deploy or upload was done while writing it. Docs only.

Owner = Tyler, or anyone with the Supabase and Vercel dashboards. Operator = whoever runs code and CLI commands (laptop, or an agent on the Mac Mini with `rel`, `q` and `pg` from `docs/production-push.md` step 1). Claims I could not check from the repo or from a local measurement are marked [INFERENCE], and each has a check in the tasks.

## The plan in one table

| Area | Do | Why |
|---|---|---|
| What the chart is | The active members of one club, as a forest: each member has one "reports to" person or none. The title stays the free-text `club_title`. | The app has titles and a rotation, but no hierarchy. A tree needs a parent per member. |
| Data | Two nullable columns on `club_members`: `reports_to` (same club, enforced by a composite foreign key) and `org_order` (display order; null means "not placed yet"). | One table, no new RLS. Titles keep being edited where they are today. |
| Writes | One admin RPC, `set_org_chart(club_id, nodes jsonb)`, replaces the whole chart in one transaction (like `set_rotation`). A deferred trigger refuses cycles whatever writes the column. `update_member` re-parents the reports of a removed member. | Whole-chart writes cannot hit order-dependent cycles. The trigger keeps the rule in the database. |
| Reads | Nothing new. The Club store already selects `club_members.*` for active members, and `club_members_select_member` limits it to that club's members. | Members read, only admins write (no table update grant exists). |
| Rendering | Hand-rolled Vue: nested `<ul>` lists styled with CSS connectors on large screens, and the same list as an indented outline on phones. No library. | Accessible by construction (it is a list), 0 KB added, CSP-safe, themed with the existing tokens. |
| Export | A "Share image" button draws the chart to a canvas from an off-screen copy of the desktop layout, then shares or downloads a PNG. No SVG. | Replaces what the old picture was used for (sending it to the group). |
| Where | New route `/club/chart` (name `club-chart`), linked from the Members section of `/club`. Editing lives in the Admin page. No new tab. | `NavBar.vue:96-103` has four tabs; `isActive` already keeps Club lit for `/club/*`. |
| Stopgap | Delete it after the real chart is live and filled in (task T14). | Removing it earlier leaves members with no chart. |

## What exists today

| Thing | Where | Note |
|---|---|---|
| `club_members` columns `role`, `club_title`, `rotation_position`, `active`, `removed_at`, `joined_at` | `20261128000000_multi_club.sql:89-103`, `20261211000000_release_hardening.sql:42-49` | `rotation_position` is the picking order, not a hierarchy. |
| Title editing | `ClubMemberEditor.vue:20-23`, saved by `update_member` (`release_hardening.sql:54-116`) with a 60 character limit | Admin only (`private.require_admin`). |
| Members list | `ClubHome.vue:30-49` | Shows `title, since <month year>`, links to `/stats/:userId`. Avatar ring `nominator` marks the current nominator (`:39`). |
| Admin sections | `AdminPage.vue:38-77` | "Picking order" (up/down buttons, "Save rotation") is the pattern to copy for the chart editor: no drag and drop. |
| Club store | `stores/club.ts:17-29` | `members` are active only, ordered by `rotation_position`, with signed headshot URLs. Selects `*`, so new columns arrive for free. |
| RLS | `20261128000001_rls.sql:201-203` (select for club members), `:338-342` (no update grant on `club_members`) | Writes go through security-definer RPCs only. |
| CSP | `vercel.json` | `script-src 'self'` (no inline scripts, no eval), `style-src 'self' 'unsafe-inline' https://fonts.googleapis.com`, `img-src 'self' data: blob: https://*.supabase.co …`, `connect-src 'self' https://*.supabase.co wss://*.supabase.co`. No `worker-src`, so workers fall back to `script-src 'self'`: a same-origin worker file works, a `blob:` worker does not. |
| Tokens and primitives | `tailwind.preset.js`, `src/styles/tokens.css`, `src/styles/components.css` | `mc-*` colors, `--mc-*` variables, `.mc-seg`, `.mc-chip`, `.mc-avatar`, `MovieClubAvatar.vue`. `components.css` says "Only var(--mc-*) tokens here". |
| Test setup | `supabase/tests/*.sql` (pgTAP, 9 files, 336 tests at the last run) | The repo has no JS unit-test runner. |
| The old picture | `supabase_assets/movieclub_orgchart.png` (gitignored folder), `src/assets/org_chart.png` (tracked, no reference in `src/`) | The `assets` bucket policy was dropped in the release (`release_hardening.sql:677-682`: "this app never touches the bucket"). The stopgap has to add its own. |

### The hierarchy to enter

The only record of who reports to whom is the picture. Titles only, as drawn (14 people, five levels, widest row six):

| Reports to | Title |
|---|---|
| (top) | Movie Tzar |
| Movie Tzar | First Lady Tzar; Vice Tzar |
| Vice Tzar | Director of Entertainment; Executive Director |
| Director of Entertainment | Worst Taste Champion |
| Executive Director | Creative Director; Lead Sound Designer; Supporting Cast; Hair and Makeup Lead; Lead Costume Designer |
| Creative Director | Assistant Screenwriter |
| Supporting Cast | Extra Number 3 |

The CSV next to the picture (`supabase_assets/movieclub_orgchart.csv`) disagrees: it has everyone reporting to the Movie Tzar, and calls one title "Artistic Director" where the picture says "Creative Director". Tyler confirms which is current (D7). Do not copy the CSV into the repo: it holds email addresses, phone numbers and long-lived signed headshot links from the old project.

## What an org chart means here

The chart is the set of active members of one club. Each has at most one "reports to" person in the same club. A member with no one above them is a top-level member. The chart can have several of those (D1). Everything shown comes from `club_members` and `users`: name, headshot, `club_title`, `joined_at`. Positions are people's titles, not seats: a title does not outlive its member.

### Options for the data

| Option | What | Verdict |
|---|---|---|
| A. Columns on `club_members` | `reports_to uuid`, `org_order integer` | Chosen. One row per member, so removing or rejoining a member is already handled by `update_member`. No new table, grants or policies. |
| B. `club_positions` table | Positions with `title`, `parent_id`, `sort_order`, and `club_members.position_id` | Rejected. It supports vacant seats and two people in one seat, which a friend club does not need. It moves `club_title` out of the place the admin edits it today, and needs its own RLS, tests and a data move. |
| C. Edge table `club_member_reports(club_id, user_id pk, reports_to)` | One row per placed member | Rejected. Same as A with a second table and a second set of policies. The "placed" flag is the only thing it does better, and `org_order is null` does that. |
| D. Encode the parent in the title text | "Vice Tzar (under Movie Tzar)" | Rejected. Not queryable, breaks on renames. |

### Schema (migration `supabase/migrations/20261215000000_org_chart.sql`)

Name and number the file after the last applied migration; the repo's convention is that each step checks for or replaces what it creates, so the file can be run again.

| Piece | Definition |
|---|---|
| `club_members.reports_to uuid` | Nullable. `foreign key (club_id, reports_to) references public.club_members (club_id, user_id) on delete set null (reports_to)`. Same club by construction. The column list in `on delete set null (…)` needs Postgres 15 or later: local is 17 (`supabase/config.toml:36`); production [INFERENCE: 17] is checked in T1. It needs a unique key on `(club_id, user_id)`, and the primary key is exactly that. |
| `club_members.org_order integer` | Nullable, `check (org_order > 0)`. Position in the saved list; siblings are shown in this order. Null means the member is not in the chart yet (a new joiner, or someone added back). |
| `check (reports_to is null or reports_to <> user_id)` | No self-reporting. |
| Cycle guard | A constraint trigger `club_members_org_no_cycle`, `after insert or update of reports_to`, `deferrable initially deferred`, for each row. It walks up from the row with a recursive CTE (`union`, not `union all`, so it ends even on bad data) and raises `23514` if it meets the row again. Deferred, so a single statement or transaction that rearranges several members is judged on its final state. It is a backstop: the RPC checks first, but `service_role`, migrations and any future RPC write the column too. |
| Comments | `comment on column` for both, like `rotation_position` at `multi_club.sql:105`. |

### RPCs

| Function | Behavior |
|---|---|
| `public.set_org_chart(club_id uuid, nodes jsonb) returns setof public.club_members` | `security definer`, `set search_path = public`, `private.require_admin`, locks the club row `for update` (the same three lines as `set_rotation`, `club_rpcs.sql:625-635`). `nodes` is an array of `{"user_id", "reports_to"}` in display order. Rules, each with its own message: it is an array; no null or duplicate `user_id`; every active member is listed once and nobody else is; `reports_to` is null or a listed member; no member reports to themselves; every listed member can be reached from a top-level member (this is the cycle check: a loop can never be reached from the top). It sets `reports_to` and `org_order` (the array index) for the listed members, and nulls both for everyone else in the club. |
| `public.update_member` (replaced, same signature) | Body from `release_hardening.sql:54-116` plus: when it deactivates a member who is active, it first gives that member's reports to the member's own `reports_to` (they move up one level, keeping their `org_order`), then nulls the member's `reports_to` and `org_order`. Adding someone back leaves them unplaced. A title or role change does not touch the chart. |
| Grants | `revoke … from public, anon`, `grant execute … to authenticated` for `set_org_chart`, matching the block at `club_rpcs.sql:1124`. The release set the default privileges for new objects to none (`release_hardening.sql:34-36`), so there is no table grant to add: the new columns are covered by the existing table-level `select` and there is still no `update` grant. |

### RLS

| Who | Can | Because |
|---|---|---|
| An active member of the club | Read `reports_to`, `org_order`, `club_title` of every member row of that club | `club_members_select_member` (`rls.sql:201-203`) already checks `is_club_member(club_id)` for the whole row. No new policy. |
| A member of another club, a signed-in account with no club, `anon` | Read nothing | Same policy; `anon` has no grant. |
| A club admin | Change the chart through `set_org_chart` and `update_member` only | There is no `update` grant on `club_members`, so a direct `update` from the browser fails with `permission denied`. |
| A non-admin member | Nothing | `private.require_admin` raises `42501`. |

Regenerate the types after the migration: `supabase gen types typescript --local > src/database/supabaseTypes.ts` (the first change to that file is the two columns and the RPC).

## Admin editing

New section "Org chart" on the Admin page, right column, between "Picking order" and "Members" (`AdminPage.vue:58-59`), as a component `src/components/club/OrgChartEditor.vue`. It copies the Picking order pattern: draft state, up and down buttons, one save button, `act()` for busy and toast handling, a `role="status"` line that announces moves.

| Piece | Behavior |
|---|---|
| List | The draft chart as an indented outline, depth by indentation and a text prefix for screen readers ("Level 2"). Each row has the name, the title (read only here: "Titles are edited under Members"), a "Reports to" `<select>`, and up/down buttons that move the member among their siblings. |
| Reports to select | Options: "Nobody (top level)" and every other active member except the member and their own team, so the UI cannot offer a cycle. The RPC checks again. |
| Move up/down | Same `mc-icon-btn` buttons and focus handling as `AdminPage.vue:218-231`. Moving changes `org_order` among siblings only. |
| Not placed yet | Members with a null `org_order` are listed first, each with a "Reports to" select. Saving needs all of them placed, because the RPC lists every active member. Selecting "Nobody (top level)" is placing them at the top. |
| Save | "Save org chart" is disabled until the draft differs from the saved chart. It calls `set_org_chart` with the draft, then `club.refresh()` and a toast, like `saveRotation` (`AdminPage.vue:243-251`). Errors show as toasts with the RPC's message. |
| Preview | Under the list, the same `ClubOrgChart` component the members see, fed with the draft. Admins see what saving will show. |
| Prompt | When some active members are not placed, the Club chart page shows admins a banner linking to `/admin#admin-org-chart`. The Admin page section header shows "2 members aren't in the chart yet". |

Titles keep their editor (`ClubMemberEditor.vue`). The admin does not need to know which of two fields to use: title = what they are called, "Reports to" = where they sit.

## Rendering

### Requirements

| Need | Detail |
|---|---|
| Size | 14 people today, five levels, widest row six. Plan for up to about 60. |
| CSP | No inline script, no eval, no `blob:` worker. Inline styles and CSSOM styles are allowed (`style-src 'unsafe-inline'`). |
| Phones | 360 to 430 px wide. A six-wide row of cards cannot fit; pinch-zoom on a diagram is not a reading experience. |
| Screen readers | The structure must be available as a list or tree, with names and titles as text. An image or an SVG with no real structure fails. |
| Headshots | Signed Supabase URLs, 1 hour lifetime (`useSignedUrls.ts`); `MovieClubAvatar` already handles a missing or broken image with initials. |
| Theme | Tokens only: `--mc-border-strong` for lines, `--mc-surface` for cards, no hard-coded colors outside the token files. |
| Export | A picture that can be sent to a group chat. |

### Options compared

Sizes are minified, gzip -9, bundled with the repo's own esbuild (the one under `node_modules`), measured 2026-12-14 in a scratch folder outside the repo; `vue` was left external. The app's entry chunk is 90 KB gzipped for comparison (`dist/assets/index-*.js`).

| Option | Size | CSP | Phone layout | Screen readers | Headshots and theme | Export | Fit |
|---|---|---|---|---|---|---|---|
| Hand-rolled Vue, nested `ul` and CSS connectors | 0 KB library, about 2 KB of Vue and CSS | Nothing to break | One DOM, restyled as an outline under `lg` | Native nested lists, links and buttons | `MovieClubAvatar` and tokens as they are | Canvas drawn from measured DOM boxes (below) | Best |
| `d3-hierarchy` (layout only) with Vue-rendered SVG or absolutely placed cards | 3.0 KB | No eval | Same problem as any wide diagram: needs a scroll or zoom container | Needs a separate list anyway | Fine | Layout numbers make export easy | Good fallback if the DOM approach cannot lay out a case (more than 60 people, zoom needed) |
| `d3-org-chart` | 39.7 KB (adds d3 selection, zoom, shape, flextree) | No eval or `new Function` in the bundle. Cards are HTML strings put in `foreignObject` through `.html()`, so every name and title must be escaped by us (stored XSS if missed). | Pan and zoom by pointer; wide row on a phone | SVG with no tree semantics | Cards are strings, not our `MovieClubAvatar`; theming by hand | `exportImg` and `exportSvg` exist; they work through `foreignObject` and a canvas, so cross-origin headshots can taint it [INFERENCE: not run] | The old picture looks like this library's output [INFERENCE], and Tyler says it isn't good |
| `vue3-org-chart` 0.2.5 | 9.6 KB (includes `panzoom`) | No eval in the bundle | Pan and zoom | Not designed for it [INFERENCE: not run] | Theming through its own CSS [INFERENCE: not run] | None | Young (version 0.x), small project [INFERENCE]; not worth the dependency |
| `@dagrejs/dagre` | 17.3 KB | No eval | Same as any diagram | You build the list | You draw it | You build it | General graph layout where we have a tree |
| `elkjs` | 2.1 KB API, plus a 1.6 MB worker file (473 KB gzipped) or a 1.6 MB bundled build | The worker must be a same-origin file, not a `blob:` | Same | Same | Same | Same | Far too heavy. License is EPL-2.0 or GPL-3.0-or-later. |
| Mermaid | 5.6 MB single bundle (1.6 MB gzipped; lazy per diagram it is smaller, still large) | One `eval(` match in the minified bundle that I did not trace | SVG, wide | SVG | Its own theme variables | Its own | Diagram language for docs, wrong tool |

### Recommendation: hand-rolled nested lists

One component, `src/components/club/ClubOrgChart.vue`, takes plain view-model data (same rule as `FilmVM` and `MemberVM` in `features-plan.md`: props are not Supabase rows) built by a pure function `buildOrgTree` in `src/components/club/orgTree.ts`.

| Topic | Design |
|---|---|
| Tree data | `buildOrgTree(members)` groups active members by `reports_to`, sorts siblings by `org_order` then `user_id`, and returns `{roots, unplaced}` where a node is `{id, name, title, headshotUrl, since, children}`. Placed means `org_order !== null`. Nothing is recomputed per frame; it is a `computed` over `club.members`. |
| DOM | `<section aria-labelledby>` holding `<ul role="list">` with `<li>` per member and a nested `<ul role="list">` for their reports. `role="list"` is explicit because Safari with VoiceOver drops list semantics when `list-style: none` is set, which Tailwind's reset does. Each card is one `<a>` to `member-stats` (existing route `/stats/:userId`), whose text is the name and the title. The avatar sits in an `aria-hidden` wrapper so the name is not read twice (`MovieClubAvatar` sets its own `aria-label`). |
| Collapse | A node with reports gets a `<button aria-expanded aria-controls>` labelled "Collapse Vice Tzar's team, 5 people". Everything starts open. State is in memory, not stored. |
| Large screens (`lg` and up, 1024 px: where `NavBar.vue` switches from tab bar to top bar) | Each `ul` is a flex row, each `li` a column with its card above its team. Connectors are `::before` and `::after` borders of `li` (the usual "tree from nested lists" technique): a vertical stub, a horizontal bar that stops at the first and last child. Cards are about 160 px wide; names and titles wrap (`break-words`), because a title can be 60 characters. The tree sits in a `role="region"` with `tabindex="0"` and `overflow-x: auto`, so a tree wider than the page scrolls and can be scrolled with the keyboard. |
| Phones and tablets (under `lg`) | The same DOM becomes an outline: each nested `ul` is indented 20 px with a 1 px `--mc-border-strong` rail on the left, cards are full-width rows at least 44 px high, the avatar is 36 px. No horizontal scroll at 360 px. |
| Headshots | `MovieClubAvatar` at 48 px (large) or 36 px (outline). Signed URLs come from the store; a failed image falls back to initials as elsewhere. |
| Theme | Classes in `src/styles/components.css` under `/* Org chart */`: `.mc-org`, `.mc-org__card`, `.mc-org__toggle`. Only `var(--mc-*)`. The focus ring is `var(--mc-focus-ring)` on `.mc-org__card:focus-visible`, as `.mc-btn` does. A card is `--mc-surface` with a `--mc-border` edge; the title is `--mc-text-muted`. The contrast of muted text on the surface color is checked in T6 (the tokens file quotes 7.3:1 on the page background, not on the surface) [INFERENCE]. Gold is not used to mark the top: in this design system gold means one person at a time (nominator). |
| Empty and partial states | No one placed: "No org chart yet" and, for admins, a link to Admin. Some unplaced: a "Not placed yet" list under the tree, as plain chips, visible to everyone. A member with no title shows "Member". |
| Export | Below. |
| Cost | About 150 lines of Vue and 40 lines of CSS. Nothing is added to `package.json`. |

#### Export as an image

`useOrgChartExport.ts` builds a PNG with the canvas API from layout the browser has already computed.

1. Mount a second `ClubOrgChart` with `layout="tree"` in a hidden, off-screen container (fixed width, `position: absolute; left: -9999px`), so a phone exports the wide layout and not the outline.
2. Wait for `document.fonts.load()` on Cormorant and Libre Franklin (they come from Google Fonts: `index.html:11`, `font-src` already allows `fonts.gstatic.com`). Canvas text uses loaded document fonts; an SVG drawn into an `<img>` would not.
3. Read each card's `getBoundingClientRect()` and draw: background from `getComputedStyle(document.documentElement).getPropertyValue('--mc-bg')`, connectors, rounded cards, name and title text, and headshots. Colors come from the CSS variables, never from literals.
4. Headshots: `fetch()` the signed URL (`connect-src` allows `*.supabase.co`), `createImageBitmap(blob)`, `drawImage`. Drawing an `<img>` straight from the Supabase URL would taint the canvas and `toBlob` would fail [INFERENCE: the storage CORS header is checked in T9]. Missing images draw initials.
5. Scale 2, capped so the longer side is at most 4096 px (phone browsers limit canvas area). A header line reads the club name and "Org chart, <month year>".
6. `canvas.toBlob('image/png')`, then `navigator.canShare({files})` and `navigator.share()` where supported (phones), else a download through an `<a download>` on an object URL (`img-src` already allows `blob:`).

No SVG export: it would need fonts and headshots inlined as data URLs, and a group chat takes a PNG (D6).

## Fun touches (optional)

Each is separate, small and can be dropped (D9). None change the data model.

| Touch | What | Cost |
|---|---|---|
| Title ideas | `<datalist>` on the title input in `ClubMemberEditor.vue:22` with film-crew and club-style titles: Movie Tzar, Vice Tzar, Head of Snacks, Best Boy, Gaffer, Key Grip, Script Supervisor, Craft Services, Worst Taste Champion. It only suggests; any text up to 60 characters still saves. CSP-safe, works with keyboards and screen readers. | 10 lines |
| Nominator marker | Show the `nominator` ring on the avatar of whoever picks next, as the Club page does (`ClubHome.vue:39`). The logic is `nominatingId` at `ClubHome.vue:131`, which needs the `current_nominator` RPC result, so it first moves into a small composable both pages use. | One composable, one prop |
| Credits view | A `.mc-seg` toggle on the chart page, "Chart" and "Credits". Credits is the same list drawn as end credits: centered, `font-display`, the title, then the name, one level per block. It reuses the outline DOM; only a class changes. No animation. | One class, one toggle |
| Poster export | The exported PNG is framed like a one-sheet: club name in `font-display`, "Reel N" label from the club's session count, month and year. It is a heading drawn on the canvas in step 5 above. | 15 lines in the export |
| Since | Each card shows "since March 2025" from `joined_at`, as the Club page does. | Free |

Not included: promotions announced as notifications. `notifications.kind` is a checked list, so a new kind means a migration and a notifications screen change. It is a separate feature.

## Decisions for Tyler

| # | Decision | Options | Recommendation |
|---|---|---|---|
| D1 | One head or several top-level people | Require exactly one top-level member, or allow several | Allow several. A new club starts flat, and a founder who leaves does not leave the chart invalid. Tyler's club will have one. |
| D2 | Who sees the chart | Every active member, or admins only | Every active member. It already follows from the existing read policy. |
| D3 | Who edits | Admins only, or any member for themselves | Admins only. The same people edit titles today. |
| D4 | Removed members | Disappear, or stay grayed | Disappear. Their reports move up one level. Adding them back leaves them unplaced for an admin to place. |
| D5 | Rendering | Hand-rolled, or a library | Hand-rolled (above). |
| D6 | Image export in the first release, SVG | PNG now, PNG later, SVG | PNG in the first release, no SVG. |
| D7 | The hierarchy to enter | The picture's, or the CSV's flat list, or new | The picture's, with "Creative Director" or "Artistic Director" settled. Enter it in the Admin page after release (T13). |
| D8 | Where the chart lives | `/club/chart` linked from Club, a Club page section, a new tab | `/club/chart`. The Club members column is a third of the width, too narrow for a tree, and a fifth tab crowds the phone bar. |
| D9 | Fun touches | Any of the five above | Title ideas, since and the credits view. Nominator marker if you want it on the chart. |
| D10 | When the stopgap goes | With this release, or after the data is entered | After the chart is filled in and checked on production (T14). |
| D11 | The files in `supabase_assets/` | Keep, or move out of the project folder | Move the CSV out. It holds contact details and signed links valid until 2070. Keep the headshots as your own backup if you want. |

## Tests

| What | How | Pass when |
|---|---|---|
| Database | New `supabase/tests/org_chart.test.sql` (pgTAP, self-contained fixtures, rolls back; header as in `release_hardening.test.sql:1-20`). Run `supabase test db`. | Every case below passes, and the existing nine files still pass. |
| Frontend | The repo has no unit-test runner and this plan does not add one. `npx vue-tsc -p tsconfig.app.json --noEmit` and `npm run build`, then the manual checks. | Both exit 0, and every manual check passes. |
| Tree builder | `buildOrgTree` is pure and has no test runner to live in. It is covered by the dev gallery sample (three levels, two top-level people, one unplaced member, a 60-character title) and by the manual checks. | The gallery sample renders the same tree as the sample's data. |

Cases for `org_chart.test.sql`. Fixtures: one club with admin `a1` and members `m1` to `m5`, a second club with admin `b1` and member `x1`, one outsider `o1` with no club.

1. Columns `reports_to` and `org_order` exist with the types above (`has_column`, `col_type_is`); the composite foreign key exists (`fk_ok`).
2. As `postgres`, `update … set reports_to = <x1>` for an `m1` row of the first club fails with `23503` (other club). A self-reference fails with `23514`.
3. As `postgres`, make `m1 → m2` and `m2 → m1` in one transaction, then `set constraints club_members_org_no_cycle immediate`: raises `23514`. A longer loop (`m1 → m2 → m3 → m1`) raises too. Swapping two members' parents in one statement is accepted (the deferred check sees the final state).
4. As `authenticated` `a1`, `set_org_chart` with a valid tree (`a1 → m1, m2`; `m1 → m3`; `m2 → m4, m5`) returns six rows; `reports_to` and `org_order` match; a second call with the siblings of `a1` swapped changes only `org_order`.
5. Two top-level members are accepted.
6. `set_org_chart` refuses, with the RPC's message and no change to any row: a cycle; a self-report; a missing active member; a duplicate; a `user_id` that is in another club; an inactive member in the list; a `reports_to` outside the list; a payload that is an object and not an array; a null `user_id`.
7. As `authenticated` `m1` (non-admin): `set_org_chart` raises `42501`. As `a1` on the second club's id: raises `42501`. As `o1`: raises `42501`. `has_function_privilege('anon', 'set_org_chart(uuid, jsonb)', 'execute')` is false.
8. As `authenticated` `m1`, `update public.club_members set reports_to = null` raises `42501` (`permission denied`). `m1` selects the first club's rows with both columns; `x1` and `o1` see zero rows of it.
9. `update_member(…, active => false)` on `m1` (reports to `a1`, has `m3`): `m3.reports_to` becomes `a1`, `m3.org_order` stays, `m1.reports_to` and `m1.org_order` are null. Removing a top-level member with reports turns those reports into top-level members. Adding `m1` back gives `org_order` null.
10. `update_member` for a title or role change leaves `reports_to` and `org_order` alone, and the last-admin rule and the 60-character rule still hold (the existing cases in `release_hardening.test.sql` keep covering both).
11. Deleting a user (as `postgres`) nulls `reports_to` of their reports, and does not delete or fail.

Manual checks on a preview (T12), on `/club/chart`, `/admin` and `/club`:

| # | Check |
|---|---|
| M1 | Widths 360, 390, 768, 1024 and 1280. No horizontal page scroll under `lg`. At 1024 a six-wide row scrolls inside its region. |
| M2 | Keyboard only: tab order follows the tree top to bottom, collapse buttons work with Enter and Space, the scroll region scrolls with arrow keys, focus ring visible on every card. |
| M3 | VoiceOver in Safari (macOS and iOS): "list, 2 items" is announced for each level, each card reads "name, title" once, collapse buttons read their state. |
| M4 | Browser zoom 200 percent and text spacing: no clipped titles. A 60-character title and a 40-character name wrap. |
| M5 | A member with no headshot, a broken headshot URL, no title. |
| M6 | Production build (`npm run build && npm run preview`): the console shows no CSP violation on the chart page, the export, or the Admin editor. The Vite dev server is more permissive and does not prove this. |
| M7 | Export on desktop Chrome, desktop Safari, iOS Safari, Android Chrome: the PNG has headshots, fonts and lines, not tinted or blank; share sheet on phones, download on desktop. Firefox desktop has no file share and must download. |
| M8 | Admin editor: the "Reports to" menu never lists the member or their team; "Save org chart" stays disabled until the draft changes; a failed save keeps the draft and shows the message; two admins saving in turn do not corrupt the tree. |
| M9 | After removing a test member in a disposable club, their reports are one level up and the chart still renders. |
| M10 | `supabase db reset` with the updated seed shows a chart in "THE Movie Club" and a flat, unplaced "Sunday Matinee". |

## Rollout

The migration only adds nullable columns, a trigger, one function and a changed function body, so the old frontend keeps working with it (`select *` just returns two more columns, and `update_member` keeps its signature). That order matters: a Vercel preview talks to the production project (`docs/signup-plan.md:223`), so the preview checks need the migration already on production.

| Phase | Tasks | Effect on members |
|---|---|---|
| 0. Preconditions | T1 | None |
| 1. Build and test locally | T2 to T10 | None |
| 2. Migration to production | T11 | None. The chart columns exist and are empty. The stopgap link still works. |
| 3. Preview and merge | T12 | The `/club/chart` page exists. It shows "No org chart yet". The stopgap link is still there. |
| 4. Fill in the chart | T13 | Tyler enters the hierarchy in Admin. Members see the chart at `/club/chart`. |
| 5. Remove the stopgap | T14 | The picture link goes away. |

## Rollback

| Problem | Undo | Time |
|---|---|---|
| The chart page or Admin editor is faulty | Vercel > Deployments > roll back, or fix forward. The database change is additive, so the previous frontend runs on it. The stopgap is still there until phase 5. | Minutes |
| `set_org_chart` or the trigger misbehaves | Fix forward in a new migration (`create or replace`, or `alter table … disable trigger club_members_org_no_cycle` as a last resort while fixing). Never edit an applied file. | Minutes |
| `update_member` re-parenting is wrong | New migration restoring the previous body (`release_hardening.sql:54-116`). | Minutes |
| The feature is abandoned | New migration: drop the trigger, function, check constraints, foreign key, then the two columns; restore the previous `update_member`. Keep the stopgap. | Minutes |
| Bad data entered | Re-save the chart in Admin. Nothing else references it. | Seconds |

## Removing the stopgap

The stopgap worker had not landed when this plan was written, so these names are [INFERENCE] and T14 starts by reading what actually shipped.

| Remove | How | Note |
|---|---|---|
| The link or component that shows the picture | Delete it and the `club_id` lookup it uses. `/club/chart` replaces it. | Check `ClubHome.vue` and `AdminPage.vue`. |
| The storage policy for `clubs/<club_id>/org-chart.png` in the `assets` bucket | A new migration `drop policy if exists …`, written after reading the migration the stopgap added. | Never edit an applied migration. |
| The uploaded files | Delete them through the Storage API (`rel supabase storage rm ss:///assets/clubs --remote -r --experimental`). A SQL delete on `storage.objects` is blocked, and removing only the row would leave the file (`profile_photos.sql:12-14`). | Back them up first with `storage cp` (runbook step 3b). |
| The empty `assets` bucket | Optional: leave it, or delete it in the dashboard. | The release says the app does not use it. |
| `src/assets/org_chart.png` | Delete the file. No `src/` file references it (checked with a search for `org_chart`). | 72 KB less in the repo. |
| `supabase_assets/movieclub_orgchart*.{png,csv}` | Move out of the project folder (D11). The folder is gitignored (`.gitignore:34`), so nothing to commit. | Contact details and long-lived signed links are in the CSV. |
| Docs | Update `docs/features-plan.md` (route table gets `/club/chart`, data model gets the two columns) and the test count in `docs/production-push.md:857`. | |

## Tasks

Do them in the rollout phases above. "Done when" is the acceptance test.

| # | Task | Who | Where | Done when |
|---|---|---|---|---|
| T1 | Check the preconditions. | Owner, Operator | `q <<< "show server_version_num"` on production (read-only); the migration list; Tyler's answer to D1 to D11 | Production is Postgres 15 or later (else T2 uses a trigger in place of `on delete set null (reports_to)`). The stopgap's bucket, path and policy are written down. D7 is settled in writing. |
| T2 | Migration `20261215000000_org_chart.sql`: columns, foreign key, checks, cycle trigger, `set_org_chart`, replaced `update_member`, grants. | Operator | `supabase/migrations/` | `supabase db reset` applies it with no error and again as a no-op. `supabase db lint` shows nothing new. |
| T3 | pgTAP file with the cases above. | Operator | `supabase/tests/org_chart.test.sql` | `supabase test db` passes with the new file and the nine old ones. |
| T4 | Regenerate types. | Operator | `src/database/supabaseTypes.ts` | `club_members` has `org_order` and `reports_to`, and `Functions` has `set_org_chart`. `npx vue-tsc -p tsconfig.app.json --noEmit` exits 0. |
| T5 | Tree builder and chart component, CSS. | Operator | `src/components/club/orgTree.ts`, `ClubOrgChart.vue`, `src/styles/components.css` (`/* Org chart */`) | In the dev gallery (`src/views/dev/Gallery.vue`, new "Org chart" section with the sample from "Tests") both layouts render, and `grep -nE '#[0-9a-fA-F]{3,6}|rgba?\(' ` finds no hard-coded color in the new CSS. |
| T6 | Chart page, route, link. | Operator | `src/views/ClubChart.vue`, `src/router/index.ts` (`{path: '/club/chart', name: 'club-chart', component: …, meta: club}` before the 404 route), link in the Members section of `ClubHome.vue:30-32`, update `docs/features-plan.md` route table | `/club/chart` renders for a member; Club stays lit in `NavBar`. Muted text on the card color passes 4.5:1 (computed from the token values). |
| T7 | Admin editor. | Operator | `src/components/club/OrgChartEditor.vue`, new section in `AdminPage.vue` (anchor `admin-org-chart`), banner on the chart page for admins | M8 passes locally against the seed. |
| T8 | Export. | Operator | `src/composables/useOrgChartExport.ts`, a "Share image" button on the chart page | A PNG from Chrome on desktop has the headshots, fonts and lines. |
| T9 | Seed and optional touches. | Operator | `supabase/seed.sql` (a three-level chart for "THE Movie Club", some members unplaced, "Sunday Matinee" flat); the touches from D9 | `supabase db reset` shows the chart. `supabase test db` still passes (seed is not part of the tests). The storage CORS check for step 4 of the export (`curl -sI` on a signed local headshot URL shows an `access-control-allow-origin` header) is written down. |
| T10 | Local gate. | Operator | | `npx vue-tsc -p tsconfig.app.json --noEmit` and `npm run build` exit 0. `supabase test db` passes. M1 to M6, M9 and M10 pass on the local build. |
| T11 | Push the migration to production. | Owner, Operator | Runbook "Step 7" and "Step 9" commands: `rel supabase db push --remote --dry-run --skip-vault`, then the push | A `club_members` data dump is saved first. The dry run lists exactly the one new migration. Push exits 0. `rel supabase issues --remote --type security` shows nothing new. `select count(*) from club_members where org_order is not null` is 0 and the current site still works. |
| T12 | Preview checks, merge. | Owner, Operator | Branch `org-chart`, pull request to `main` | M1 to M8 pass on the preview. Merge, wait for the production deploy, open `/club/chart` on `https://www.movieclub.club`: "No org chart yet". |
| T13 | Enter the hierarchy. | Owner (Tyler) | `/admin`, section "Org chart" | The page at `/club/chart` matches the table in "The hierarchy to enter" for every active member, and members not on the picture are placed or listed under "Not placed yet". Titles that changed are fixed under Members. A PNG shared from production goes to the group chat. |
| T14 | Remove the stopgap. | Operator, Owner | Table "Removing the stopgap" | Link gone. Policy dropped by a new migration (dry run first). Uploaded files deleted and backed up. `src/assets/org_chart.png` deleted. `docs/production-push.md:857` and `docs/features-plan.md` updated. A final search for `org-chart` and `org_chart` under `src/`, `supabase/` and `docs/` finds only this plan, the new files and the migration. |

Stop and ask if: production is older than Postgres 15; the dry run lists more than the one migration; the headshot storage does not answer with a CORS header that allows the app's origin and the export has to fall back to drawing initials only; an existing pgTAP file fails after T2 (for example one that asserts the column list of `club_members`); or a member asks not to appear on the chart.
