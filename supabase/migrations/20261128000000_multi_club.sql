-- Multi-club data model.
--
-- Adds clubs and memberships, film metadata, ballot deadlines/notes/winners,
-- reel numbers, RSVPs, the sleep log, reviews, watchlists and notifications.
-- Existing single-club data becomes the club "THE Movie Club" (Fridays at 8 pm
-- Eastern, 48 hours of voting; the 2025-08-21 "Final Marcy movie club" poll
-- gets Tyler as its missing nominator), then the per-user club columns (admin,
-- active, ordering, club_title) and the legacy views/RPC are dropped (clean
-- cutover).
-- The per-user columns it drops are kept in private.migrated_users_legacy, and
-- the duplicate sessions it deletes in private.migrated_duplicate_sessions
-- (created only when there was legacy data).
--
-- Safe on an empty database: the data step only runs when legacy rows exist.

-- Give up on a table lock after 10 s instead of queueing behind a long-running
-- query (which would also block every query that queues behind this migration).
set lock_timeout = '10s';

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to service_role;

-- Random 8-character invite code from an unambiguous alphabet (no 0/O, 1/I).
-- Entropy comes from gen_random_uuid() (strong RNG); bytes 6 and 8 carry the
-- UUID version/variant bits, so only fully random bytes are used.
create function private.generate_invite_code()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
	alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
	random_bytes constant bytea := uuid_send(gen_random_uuid());
	byte_index int;
	code text := '';
begin
	foreach byte_index in array array[0, 1, 2, 3, 4, 5, 9, 10] loop
		code := code || substr(alphabet, (get_byte(random_bytes, byte_index) % 32) + 1, 1);
	end loop;
	return code;
end;
$$;

revoke all on function private.generate_invite_code() from public;
grant execute on function private.generate_invite_code() to service_role;

create function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
	new.updated_at := now();
	return new;
end;
$$;

revoke all on function private.set_updated_at() from public;

-- ---------------------------------------------------------------------------
-- Clubs and memberships
-- ---------------------------------------------------------------------------

create table public.clubs (
	id uuid primary key default gen_random_uuid(),
	name text not null,
	invite_code text not null default private.generate_invite_code(),
	timezone text not null default 'America/New_York',
	screening_weekday smallint,
	screening_time time,
	default_location text,
	voting_hours integer not null default 48,
	created_by uuid references public.users (id) on delete set null,
	created_at timestamptz not null default now(),
	constraint clubs_invite_code_key unique (invite_code),
	constraint clubs_name_check check (char_length(btrim(name)) between 1 and 80),
	constraint clubs_invite_code_check check (invite_code ~ '^[A-Z0-9]{6,16}$'),
	constraint clubs_screening_weekday_check check (screening_weekday between 0 and 6),
	constraint clubs_voting_hours_check check (voting_hours between 1 and 336)
);

comment on column public.clubs.screening_weekday is '0 = Sunday … 6 = Saturday, in the club time zone.';
comment on column public.clubs.voting_hours is 'Default time from sending a ballot to closes_at.';

create index clubs_created_by_idx on public.clubs (created_by);

create table public.club_members (
	club_id uuid not null references public.clubs (id) on delete cascade,
	user_id uuid not null references public.users (id) on delete cascade,
	role text not null default 'member',
	joined_at timestamptz not null default now(),
	active boolean not null default true,
	rotation_position integer,
	club_title text,
	primary key (club_id, user_id),
	constraint club_members_role_check check (role in ('admin', 'member')),
	constraint club_members_rotation_position_check check (rotation_position > 0),
	-- Deferrable so a single UPDATE can permute positions (shuffle/reorder).
	constraint club_members_rotation_position_key unique (club_id, rotation_position)
		deferrable initially immediate
);

comment on column public.club_members.rotation_position is 'Nominating order, 1..n. Inactive members keep a position but are skipped.';

create index club_members_user_id_idx on public.club_members (user_id);

-- ---------------------------------------------------------------------------
-- Existing tables: new columns (club_id stays nullable until the backfill)
-- ---------------------------------------------------------------------------

alter table public.users
	add column letterboxd_username text,
	add constraint users_letterboxd_username_check check (letterboxd_username ~ '^[A-Za-z0-9_]{1,40}$');

alter table public.seasons
	add column club_id uuid references public.clubs (id) on delete cascade;

alter table public.movies
	add column tmdb_id integer,
	add column runtime_minutes integer,
	add column backdrop_path text,
	add column poster_path text,
	add column overview text,
	add column dominant_color text,
	add column tone text,
	add constraint movies_tmdb_id_key unique (tmdb_id),
	add constraint movies_runtime_minutes_check check (runtime_minutes >= 0),
	add constraint movies_dominant_color_check check (dominant_color ~ '^#[0-9A-Fa-f]{6}$'),
	add constraint movies_tone_check check (tone in ('red', 'gold', 'teal', 'ink'));

comment on column public.movies.dominant_color is '#rrggbb sampled from the w300 backdrop.';
comment on column public.movies.tone is 'Nearest TypeCard tone for dominant_color.';

alter table public.polls
	add column club_id uuid references public.clubs (id) on delete cascade,
	add column closes_at timestamptz,
	add column note text,
	add column winning_option_id uuid,
	add column closing_reminder_sent_at timestamptz;

comment on column public.polls.closed_at is 'When voting closed. NULL = ballot open.';
comment on column public.polls.closes_at is 'Voting deadline; close_due_ballots() closes the ballot at this time.';
comment on column public.polls.winning_option_id is 'NULL after close = tie waiting for break_tie().';

alter table public.poll_options
	add column movie_id uuid references public.movies (id) on delete set null,
	add column position integer not null default 0;

alter table public.polls
	add constraint polls_winning_option_id_fkey foreign key (winning_option_id)
		references public.poll_options (id) on delete set null;

alter table public.club_sessions
	add column club_id uuid references public.clubs (id) on delete cascade,
	add column reel_number integer,
	add column screening_at timestamptz,
	add column location text,
	add column rsvp_reminder_sent_at timestamptz;

comment on column public.club_sessions.reel_number is '1..n per club; assigned on insert.';

-- ---------------------------------------------------------------------------
-- Legacy single-club data -> "THE Movie Club"
-- ---------------------------------------------------------------------------

do $$
declare
	v_club_id uuid;
	v_count integer;
	v_polls uuid[];
	v_tyler uuid[];
begin
	if not exists (select 1 from public.users)
		and not exists (select 1 from public.polls)
		and not exists (select 1 from public.seasons)
		and not exists (select 1 from public.club_sessions) then
		return;
	end if;

	-- Fridays at 8 pm Eastern, 48 hours of voting, no default location.
	insert into public.clubs (name, timezone, screening_weekday, screening_time, voting_hours, created_by)
	values (
		'THE Movie Club',
		'America/New_York',
		5,
		time '20:00',
		48,
		(select u.id from public.users u where u.admin order by u.created_at, u.id limit 1)
	)
	returning id into v_club_id;

	-- Every user becomes a member. Rotation keeps the legacy `ordering` order
	-- (renumbered 1..n); active users without an ordering go to the end.
	with ranked as (
		select u.id, row_number() over (order by u.ordering nulls last, u.created_at, u.id) as position
		from public.users u
		where u.ordering is not null or u.active
	)
	insert into public.club_members (club_id, user_id, role, joined_at, active, rotation_position, club_title)
	select
		v_club_id,
		u.id,
		case when u.admin then 'admin' else 'member' end,
		u.created_at,
		u.active,
		r.position,
		nullif(btrim(u.club_title), '')
	from public.users u
	left join ranked r on r.id = u.id;

	if exists (select 1 from public.users) and not exists (
		select 1 from public.club_members m where m.club_id = v_club_id and m.role = 'admin' and m.active
	) then
		raise notice 'multi_club: no active admin in users.admin; promote one with update public.club_members set role = ''admin'' ...';
	end if;

	update public.seasons set club_id = v_club_id where club_id is null;
	update public.polls set club_id = v_club_id where club_id is null;
	update public.club_sessions set club_id = v_club_id where club_id is null;

	-- A session per poll. Double-closing a poll in the old app created duplicate
	-- sessions; keep the latest (it matches polls.closed_at). Removed rows are
	-- kept in private.migrated_duplicate_sessions.
	create table private.migrated_duplicate_sessions (like public.club_sessions);
	comment on table private.migrated_duplicate_sessions is
		'club_sessions rows deleted by 20261128000000 because their poll had several sessions. Drop once the data is verified.';

	with removed as (
		delete from public.club_sessions cs
		using public.club_sessions newer
		where cs.poll_id is not null
			and newer.poll_id = cs.poll_id
			and (coalesce(newer.created_at, '-infinity'::timestamptz), newer.id)
				> (coalesce(cs.created_at, '-infinity'::timestamptz), cs.id)
		returning cs.*
	)
	insert into private.migrated_duplicate_sessions select * from removed;
	get diagnostics v_count = row_count;
	if v_count > 0 then
		raise notice 'multi_club: removed % duplicate club_sessions rows (same poll_id)', v_count;
	end if;

	update public.club_sessions cs
	set reel_number = r.reel
	from (
		select s.id, row_number() over (partition by s.club_id order by s.date, s.created_at nulls first, s.id) as reel
		from public.club_sessions s
	) r
	where r.id = cs.id;

	-- closed_at means "voting closed". Polls that are inactive or already have a
	-- session were closed by the old app (some backfilled rows lack closed_at).
	update public.polls p
	set closed_at = coalesce(
			(select max(cs.created_at) from public.club_sessions cs where cs.poll_id = p.id),
			p.created_at,
			now()
		)
	where p.closed_at is null
		and (p.active is not true or exists (select 1 from public.club_sessions cs where cs.poll_id = p.id));

	-- One open ballot per club: keep the newest open poll.
	update public.polls p
	set closed_at = now()
	where p.closed_at is null
		and exists (
			select 1 from public.polls q
			where q.club_id = p.club_id
				and q.closed_at is null
				and (coalesce(q.created_at, '-infinity'::timestamptz), q.id)
					> (coalesce(p.created_at, '-infinity'::timestamptz), p.id)
		);
	get diagnostics v_count = row_count;
	if v_count > 0 then
		raise notice 'multi_club: closed % extra open polls (one open ballot per club)', v_count;
	end if;

	update public.polls set active = (closed_at is null) where active is distinct from (closed_at is null);

	-- Option order = creation order.
	update public.poll_options po
	set position = r.position
	from (
		select o.id, row_number() over (partition by o.poll_id order by o.created_at nulls first, o.id) - 1 as position
		from public.poll_options o
	) r
	where r.id = po.id and po.position is distinct from r.position;

	-- Link each closed poll's winning option to the session's winning movie
	-- (the old close flow stored the option text as the movie title).
	with matches as (
		select distinct on (cs.poll_id) cs.poll_id, po.id as option_id, cs.winning_movie_id
		from public.club_sessions cs
		join public.movies m on m.id = cs.winning_movie_id
		join public.poll_options po
			on po.poll_id = cs.poll_id
			and lower(btrim(po.text)) = lower(btrim(m.title))
		order by cs.poll_id, po.position, po.id
	),
	linked as (
		update public.poll_options po
		set movie_id = m.winning_movie_id
		from matches m
		where po.id = m.option_id
		returning po.id
	)
	update public.polls p
	set winning_option_id = m.option_id
	from matches m
	where p.id = m.poll_id;

	select count(*) into v_count from public.polls p
	where p.closed_at is not null and p.winning_option_id is null
		and exists (select 1 from public.club_sessions s where s.poll_id = p.id and s.winning_movie_id is not null);
	if v_count > 0 then
		raise notice 'multi_club: % decided polls match no option text; winning_option_id left NULL', v_count;
	end if;

	-- The "Final Marcy movie club" ballot (2025-08-21) was opened without a
	-- nominator; Tyler ran it. Left empty, the rotation would pick up after the
	-- last ballot that has one. Acts only when that poll exists with no nominator
	-- and exactly one user is named Tyler. The date is matched in UTC or club
	-- time, whichever the dashboard showed; the question pins the row.
	select array_agg(p.id) into v_polls
	from public.polls p
	where p.question = 'Final Marcy movie club'
		and p.nominator_id is null
		and date '2025-08-21' in (
			(p.created_at at time zone 'UTC')::date,
			(p.created_at at time zone 'America/New_York')::date
		);
	if v_polls is not null then
		select array_agg(u.id) into v_tyler from public.users u where u.display_name = 'Tyler';
		if cardinality(v_tyler) = 1 then
			update public.polls p set nominator_id = v_tyler[1] where p.id = any (v_polls);
			raise notice 'multi_club: set Tyler as the nominator of the "Final Marcy movie club" poll';
		else
			raise notice 'multi_club: % users are named Tyler; set the nominator of the "Final Marcy movie club" poll by hand',
				coalesce(cardinality(v_tyler), 0);
		end if;
	end if;

	select count(*) into v_count from public.polls p where p.nominator_id is null;
	if v_count > 0 then
		raise notice 'multi_club: % polls have no nominator_id; check current_nominator before the first ballot', v_count;
	end if;

	-- letterboxd_name held profile URLs; keep just the username.
	update public.users u
	set letterboxd_username = parsed.username
	from (
		select
			x.id,
			coalesce(
				substring(btrim(x.letterboxd_name) from '(?i)letterboxd\.com/([A-Za-z0-9_]+)'),
				substring(btrim(x.letterboxd_name) from '^@?([A-Za-z0-9_]+)$')
			) as username
		from public.users x
		where nullif(btrim(x.letterboxd_name), '') is not null
	) parsed
	where parsed.id = u.id
		and parsed.username is not null
		and char_length(parsed.username) <= 40
		and lower(parsed.username) not in ('film', 'films', 'list', 'lists', 'members', 'journal', 'search', 'activity', 'settings');

	select count(*) into v_count
	from public.users u
	where nullif(btrim(u.letterboxd_name), '') is not null and u.letterboxd_username is null;
	if v_count > 0 then
		raise notice 'multi_club: % letterboxd_name values could not be parsed into a username', v_count;
	end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Constraints that need the backfill
-- ---------------------------------------------------------------------------

alter table public.seasons alter column club_id set not null;
alter table public.polls alter column club_id set not null;
alter table public.club_sessions
	alter column club_id set not null,
	alter column reel_number set not null,
	add constraint club_sessions_club_reel_key unique (club_id, reel_number),
	add constraint club_sessions_poll_id_key unique (poll_id),
	add constraint club_sessions_reel_number_check check (reel_number > 0);

create index seasons_club_id_idx on public.seasons (club_id, start_date);
create index polls_club_id_created_at_idx on public.polls (club_id, created_at desc);
create unique index polls_one_open_per_club_idx on public.polls (club_id) where closed_at is null;
create index polls_due_idx on public.polls (closes_at) where closed_at is null;
create index polls_nominator_id_idx on public.polls (nominator_id);
create index polls_winning_option_id_idx on public.polls (winning_option_id);
create index poll_options_poll_id_position_idx on public.poll_options (poll_id, position);
create unique index poll_options_poll_movie_key on public.poll_options (poll_id, movie_id);
create index poll_options_movie_id_idx on public.poll_options (movie_id);
create index poll_votes_poll_option_id_idx on public.poll_votes (poll_option_id);
create index poll_votes_user_id_idx on public.poll_votes (user_id);
create index club_sessions_club_id_date_idx on public.club_sessions (club_id, date desc);
create index club_sessions_season_id_idx on public.club_sessions (season_id);
create index club_sessions_winning_movie_id_idx on public.club_sessions (winning_movie_id);
create index club_sessions_screening_at_idx on public.club_sessions (screening_at)
	where rsvp_reminder_sent_at is null;

-- Reel numbers: next number in the club unless one is given.
create function private.assign_reel_number()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
	if new.reel_number is null then
		perform 1 from public.clubs c where c.id = new.club_id for update;
		select coalesce(max(s.reel_number), 0) + 1
		into new.reel_number
		from public.club_sessions s
		where s.club_id = new.club_id;
	end if;
	return new;
end;
$$;

revoke all on function private.assign_reel_number() from public;

create trigger club_sessions_assign_reel_number
before insert on public.club_sessions
for each row execute function private.assign_reel_number();

create trigger users_set_updated_at
before update on public.users
for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------
-- New feature tables
-- ---------------------------------------------------------------------------

create table public.rsvps (
	session_id uuid not null references public.club_sessions (id) on delete cascade,
	user_id uuid not null default auth.uid() references public.users (id) on delete cascade,
	status text not null,
	updated_at timestamptz not null default now(),
	primary key (session_id, user_id),
	constraint rsvps_status_check check (status in ('going', 'maybe', 'cant'))
);

create index rsvps_user_id_idx on public.rsvps (user_id);

create trigger rsvps_set_updated_at
before update on public.rsvps
for each row execute function private.set_updated_at();

create table public.sleep_log (
	id uuid primary key default gen_random_uuid(),
	session_id uuid not null references public.club_sessions (id) on delete cascade,
	user_id uuid not null references public.users (id) on delete cascade,
	logged_by uuid default auth.uid() references public.users (id) on delete set null,
	created_at timestamptz not null default now(),
	constraint sleep_log_session_user_key unique (session_id, user_id)
);

comment on column public.sleep_log.user_id is 'Who fell asleep.';

create index sleep_log_user_id_idx on public.sleep_log (user_id);
create index sleep_log_logged_by_idx on public.sleep_log (logged_by);

create table public.reviews (
	id uuid primary key default gen_random_uuid(),
	user_id uuid not null default auth.uid() references public.users (id) on delete cascade,
	movie_id uuid not null references public.movies (id) on delete cascade,
	rating numeric(2, 1),
	body text,
	watched_on date,
	source text not null default 'letterboxd',
	source_url text,
	created_at timestamptz not null default now(),
	-- Per member: someone else holding the same Letterboxd URL must not block an import.
	constraint reviews_user_source_url_key unique (user_id, source_url),
	constraint reviews_rating_check check (rating between 0.5 and 5)
);

create index reviews_user_id_idx on public.reviews (user_id, watched_on desc);
create index reviews_movie_id_idx on public.reviews (movie_id);

create table public.watchlist_items (
	user_id uuid not null default auth.uid() references public.users (id) on delete cascade,
	movie_id uuid not null references public.movies (id) on delete cascade,
	added_on date,
	source text not null default 'letterboxd_csv',
	primary key (user_id, movie_id)
);

create index watchlist_items_movie_id_idx on public.watchlist_items (movie_id);

create table public.notifications (
	id uuid primary key default gen_random_uuid(),
	user_id uuid not null references public.users (id) on delete cascade,
	club_id uuid references public.clubs (id) on delete cascade,
	kind text not null,
	payload jsonb not null default '{}'::jsonb,
	created_at timestamptz not null default now(),
	read_at timestamptz,
	constraint notifications_kind_check check (
		kind in ('ballot_open', 'ballot_closing', 'winner', 'tie_break', 'your_turn', 'rsvp_reminder')
	)
);

create index notifications_user_id_created_at_idx on public.notifications (user_id, created_at desc);
create index notifications_user_id_unread_idx on public.notifications (user_id) where read_at is null;
create index notifications_club_id_idx on public.notifications (club_id);

-- db push commits each migration file separately, and the baseline's default
-- privileges give anon/authenticated ALL on new tables. Keep these closed
-- until 20261128000001 adds grants and policies.
alter table public.clubs enable row level security;
alter table public.club_members enable row level security;
alter table public.rsvps enable row level security;
alter table public.sleep_log enable row level security;
alter table public.reviews enable row level security;
alter table public.watchlist_items enable row level security;
alter table public.notifications enable row level security;
revoke all on public.clubs, public.club_members, public.rsvps, public.sleep_log,
	public.reviews, public.watchlist_items, public.notifications
from anon, authenticated;

-- ---------------------------------------------------------------------------
-- Clean cutover: legacy views, RPC and per-user club columns
-- ---------------------------------------------------------------------------

drop view if exists public.get_vote_summary;
drop view if exists public.get_all_attendance;
drop view if exists public.vote_counts_by_option;
drop function if exists public.finalize_poll_close(uuid, text);

-- Keep the per-user club columns before they are dropped (ordering is renumbered
-- into club_members.rotation_position, so its original values would be lost).
create table private.migrated_users_legacy as
select id, admin, active, ordering, club_title from public.users;

comment on table private.migrated_users_legacy is
	'users.admin/active/ordering/club_title before 20261128000000 dropped them. Drop once the data is verified.';

alter table public.users
	drop column admin,
	drop column active,
	drop column ordering,
	drop column club_title;

comment on column public.users.letterboxd_name is
	'Legacy profile URL, kept for reference. Read letterboxd_username instead.';
