-- Release hardening from the pre-release security review (finding numbers in
-- brackets).
--
-- [1]  A member an admin removes stays out. update_member sets
--      club_members.removed_at, join_club refuses the invite code while it is
--      set, and an admin adding the member back (update_member with
--      active = true) clears it. Legacy inactive memberships have no removed_at
--      and can still rejoin with the code.
-- [7]  Reviews and watchlists are shared only while both people are active
--      members of a common club, member_stats' latest review included.
-- [8]  New and regenerated invite codes have 12 characters (60 random bits).
--      Existing 8-character codes keep working.
-- [9]  Length and format limits on user-editable text. Clients can no longer
--      choose the id or created_at of reviews and sleep_log rows, and the
--      server stamps rsvps.updated_at on insert as well as on update.
-- [12] Tables, sequences and functions created in public from now on get no
--      grants for anon or authenticated; each migration grants explicitly.
-- [13] The legacy assets bucket (the old app's org chart) is no longer readable
--      by every signed-in user.
-- Realtime publishes notifications, polls and poll_votes (each added if missing).
--
-- Safe to run again: every step checks for, or replaces, what it creates.

-- Give up on a table lock after 10 s instead of queueing behind a long-running
-- query (which would also block every query that queues behind this migration).
set lock_timeout = '10s';

-- ---------------------------------------------------------------------------
-- [12] Future objects in public: nothing for anon or authenticated
-- ---------------------------------------------------------------------------

-- 20261128000001 removed only anon. Existing objects keep their grants, and
-- service_role still gets new objects by default.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated;

-- ---------------------------------------------------------------------------
-- [1] Removed members stay out
-- ---------------------------------------------------------------------------

alter table public.club_members add column if not exists removed_at timestamptz;

comment on column public.club_members.removed_at is
	'When an admin removed the member (update_member with active = false). join_club refuses the invite code while it is set; an admin adding them back clears it.';

alter table public.club_members
	drop constraint if exists club_members_removed_at_check,
	add constraint club_members_removed_at_check check (removed_at is null or not active);

-- Same as 20261128000002, plus: removing a member records removed_at, adding a
-- removed member back (active = true) clears it, and the title is limited to
-- 60 characters.
create or replace function public.update_member(
	club_id uuid,
	user_id uuid,
	role text,
	active boolean,
	club_title text
)
returns public.club_members
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_role text := lower(btrim(update_member.role));
	v_active boolean := coalesce(update_member.active, true);
	v_title text := nullif(btrim(update_member.club_title), '');
	v_member public.club_members;
begin
	perform private.require_admin(update_member.club_id);
	perform 1 from public.clubs c where c.id = update_member.club_id for update;

	if v_role is null or v_role not in ('admin', 'member') then
		raise exception 'Role must be admin or member.';
	end if;
	if char_length(v_title) > 60 then
		raise exception 'Keep the title to 60 characters.';
	end if;

	select * into v_member
	from public.club_members m
	where m.club_id = update_member.club_id and m.user_id = update_member.user_id;
	if not found then
		raise exception 'That person is not in this club.' using errcode = 'PT404';
	end if;

	if v_member.role = 'admin' and v_member.active and (v_role <> 'admin' or not v_active)
		and not exists (
			select 1 from public.club_members m
			where m.club_id = update_member.club_id
				and m.user_id <> update_member.user_id
				and m.role = 'admin'
				and m.active
		) then
		raise exception 'A club needs at least one admin.';
	end if;

	update public.club_members m
	set role = case when v_active then v_role else 'member' end,
		active = v_active,
		removed_at = case when v_active then null else coalesce(m.removed_at, now()) end,
		club_title = v_title,
		rotation_position = coalesce(
			m.rotation_position,
			(select coalesce(max(x.rotation_position), 0) + 1 from public.club_members x where x.club_id = m.club_id)
		)
	where m.club_id = update_member.club_id and m.user_id = update_member.user_id
	returning * into v_member;

	return v_member;
end;
$$;

-- Same as 20261128000002, except that a member an admin removed is refused
-- until an admin adds them back. Joining a club you are in still returns it,
-- and a legacy inactive membership (no removed_at) is reactivated as a plain
-- member.
create or replace function public.join_club(invite_code text)
returns public.clubs
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_uid uuid := auth.uid();
	v_code text := upper(regexp_replace(coalesce(join_club.invite_code, ''), '[^A-Za-z0-9]', '', 'g'));
	v_club public.clubs;
begin
	if v_uid is null then
		raise exception 'Sign in first.' using errcode = '42501';
	end if;

	select * into v_club from public.clubs c where c.invite_code = v_code for update;
	if not found then
		raise exception 'That invite code does not match a club.' using errcode = 'PT404';
	end if;

	if exists (
		select 1 from public.club_members m
		where m.club_id = v_club.id and m.user_id = v_uid and m.removed_at is not null
	) then
		raise exception 'An admin removed you from this club. Ask them to add you back.' using errcode = '42501';
	end if;

	insert into public.club_members as cm (club_id, user_id, role, rotation_position)
	values (
		v_club.id,
		v_uid,
		'member',
		(select coalesce(max(m.rotation_position), 0) + 1 from public.club_members m where m.club_id = v_club.id)
	)
	on conflict (club_id, user_id) do update
		set active = true,
			role = case when cm.active then cm.role else 'member' end,
			rotation_position = coalesce(cm.rotation_position, excluded.rotation_position)
		where not cm.active or cm.rotation_position is null;

	return v_club;
end;
$$;

-- ---------------------------------------------------------------------------
-- [8] 12-character invite codes
-- ---------------------------------------------------------------------------

-- Same alphabet as before (no 0/O, 1/I), so join_club and club_invite_preview
-- normalize and match old and new codes alike. Twelve of the fourteen fully
-- random bytes of a v4 UUID (6 and 8 carry the version/variant bits); 256 is a
-- multiple of 32, so every symbol is equally likely: 60 bits per code.
create or replace function private.generate_invite_code()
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
	foreach byte_index in array array[0, 1, 2, 3, 4, 5, 7, 9, 10, 11, 12, 13] loop
		code := code || substr(alphabet, (get_byte(random_bytes, byte_index) % 32) + 1, 1);
	end loop;
	return code;
end;
$$;

-- ---------------------------------------------------------------------------
-- [9] Limits on user-editable text
-- ---------------------------------------------------------------------------

-- The app treats a blank name as no name yet (it asks for one), exactly like
-- NULL, so blank legacy names become NULL instead of breaking the name check.
update public.users set display_name = null where display_name !~ '[^[:space:]]';

-- Each check is added NOT VALID and validated in the block below. If rows from
-- before this migration break one, that constraint stays NOT VALID (it is still
-- enforced on every insert and update) and the migration prints a NOTICE
-- instead of failing the release. Fresh databases validate all of them.
alter table public.users
	drop constraint if exists users_display_name_check,
	add constraint users_display_name_check
		check (char_length(display_name) <= 60 and display_name ~ '[^[:space:]]') not valid;

-- The Letterboxd sync stores at most 4,000 characters of review text and only
-- https://letterboxd.com/ links (supabase/functions/letterboxd-sync/feed.ts).
alter table public.reviews
	drop constraint if exists reviews_body_check,
	add constraint reviews_body_check check (char_length(body) <= 10000) not valid,
	drop constraint if exists reviews_source_check,
	add constraint reviews_source_check check (source in ('letterboxd')) not valid,
	drop constraint if exists reviews_source_url_check,
	add constraint reviews_source_url_check
		check (char_length(source_url) <= 500 and source_url ~ '^https://letterboxd\.com/[^[:space:]]*$') not valid;

alter table public.watchlist_items
	drop constraint if exists watchlist_items_source_check,
	add constraint watchlist_items_source_check check (source in ('letterboxd_csv')) not valid;

-- send_ballot writes the question itself and limits the note to 500 characters.
alter table public.polls
	drop constraint if exists polls_question_check,
	add constraint polls_question_check check (char_length(question) <= 200) not valid,
	drop constraint if exists polls_note_check,
	add constraint polls_note_check check (char_length(note) <= 500) not valid;

-- The same 120 characters validate_club_settings allows for the club location.
alter table public.clubs
	drop constraint if exists clubs_default_location_check,
	add constraint clubs_default_location_check check (char_length(default_location) <= 120) not valid;

alter table public.club_sessions
	drop constraint if exists club_sessions_location_check,
	add constraint club_sessions_location_check check (char_length(location) <= 120) not valid;

alter table public.club_members
	drop constraint if exists club_members_club_title_check,
	add constraint club_members_club_title_check check (char_length(club_title) <= 60) not valid;

do $$
declare
	r record;
begin
	for r in
		select n.nspname, t.relname, c.conname
		from pg_catalog.pg_constraint c
		join pg_catalog.pg_class t on t.oid = c.conrelid
		join pg_catalog.pg_namespace n on n.oid = t.relnamespace
		where n.nspname = 'public'
			and not c.convalidated
			and c.conname in (
				'users_display_name_check',
				'reviews_body_check',
				'reviews_source_check',
				'reviews_source_url_check',
				'watchlist_items_source_check',
				'polls_question_check',
				'polls_note_check',
				'clubs_default_location_check',
				'club_sessions_location_check',
				'club_members_club_title_check'
			)
		order by t.relname, c.conname
	loop
		begin
			execute format('alter table %I.%I validate constraint %I', r.nspname, r.relname, r.conname);
		exception when check_violation then
			raise notice 'release_hardening: existing %.% rows break %; it stays NOT VALID (new writes are still checked). Fix those rows, then run: alter table %.% validate constraint %;',
				r.nspname, r.relname, r.conname, r.nspname, r.relname, r.conname;
		end;
	end loop;
end;
$$;

-- Sign-ups: the name from the sign-up form, trimmed and cut to the 60
-- characters users_display_name_check allows (an insert failing here would
-- fail the whole sign-up with a generic error). A blank name is stored as NULL.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
	insert into public.users (id, display_name)
	values (
		new.id,
		nullif(btrim(left(
			regexp_replace(coalesce(new.raw_user_meta_data ->> 'display_name', ''), '^[[:space:]]+|[[:space:]]+$', '', 'g'),
			60
		)), '')
	);
	return new;
end;
$$;

-- Same as 20261128000002, plus the 120-character location limit that
-- validate_club_settings applies to the club's default location.
create or replace function public.send_ballot(
	club_id uuid,
	movie_ids uuid[],
	note text default null,
	closes_at timestamptz default null,
	screening_at timestamptz default null,
	location text default null,
	nominator_id uuid default null
)
returns public.polls
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_uid uuid := auth.uid();
	v_club public.clubs;
	v_is_admin boolean;
	v_current uuid;
	v_nominator uuid;
	v_note text := nullif(btrim(send_ballot.note), '');
	v_count integer := coalesce(cardinality(send_ballot.movie_ids), 0);
	v_closes timestamptz;
	v_screening timestamptz;
	v_location text;
	v_last public.polls;
	v_poll public.polls;
	v_payload jsonb;
begin
	perform private.require_member(send_ballot.club_id);
	select * into v_club from public.clubs c where c.id = send_ballot.club_id for update;
	v_is_admin := public.is_club_admin(v_club.id);
	v_current := private.next_nominator(v_club.id);
	v_nominator := coalesce(send_ballot.nominator_id, case when v_is_admin then v_current end, v_uid);

	if v_nominator <> v_uid and not v_is_admin then
		raise exception 'Only a club admin can send a ballot for someone else.' using errcode = '42501';
	end if;
	if not v_is_admin and v_uid is distinct from v_current then
		raise exception 'It is not your turn to nominate.' using errcode = '42501';
	end if;
	if not exists (
		select 1 from public.club_members m
		where m.club_id = v_club.id and m.user_id = v_nominator and m.active
	) then
		raise exception 'The nominator has to be an active member of this club.';
	end if;

	if exists (select 1 from public.polls p where p.club_id = v_club.id and p.closed_at is null) then
		raise exception 'This club already has an open ballot.';
	end if;
	select * into v_last
	from public.polls p
	where p.club_id = v_club.id
	order by p.created_at desc nulls last, p.id desc
	limit 1;
	if found
		and v_last.winning_option_id is null
		and not exists (
			select 1 from public.club_sessions s where s.poll_id = v_last.id and s.winning_movie_id is not null
		)
		and coalesce(cardinality(private.top_options(v_last.id)), 0) > 1 then
		raise exception 'Break the tie on the last ballot first.';
	end if;

	if v_count < 1 or v_count > 4 or array_position(send_ballot.movie_ids, null) is not null then
		raise exception 'Pick between one and four films.';
	end if;
	if (select count(distinct t.id) from unnest(send_ballot.movie_ids) as t(id)) <> v_count then
		raise exception 'Each film can only be on the ballot once.';
	end if;
	if (select count(*) from public.movies mv where mv.id = any (send_ballot.movie_ids)) <> v_count then
		raise exception 'One of those films could not be found.';
	end if;
	if char_length(v_note) > 500 then
		raise exception 'Keep the note to 500 characters.';
	end if;

	v_closes := coalesce(send_ballot.closes_at, now() + make_interval(hours => v_club.voting_hours));
	if v_closes <= now() then
		raise exception 'Voting has to close in the future.';
	end if;
	v_screening := coalesce(
		send_ballot.screening_at,
		private.default_screening_at(v_club.id, v_closes)
	);
	if v_screening is not null and v_screening < v_closes then
		raise exception 'The screening has to be after voting closes.';
	end if;
	v_location := coalesce(nullif(btrim(send_ballot.location), ''), v_club.default_location);
	if char_length(v_location) > 120 then
		raise exception 'Keep the location to 120 characters.';
	end if;

	insert into public.polls (club_id, question, note, closes_at, nominator_id, active)
	values (
		v_club.id,
		'What are we watching'
			|| coalesce(' ' || to_char(v_screening at time zone v_club.timezone, 'FMDay'), '')
			|| '?',
		v_note,
		v_closes,
		v_nominator,
		true
	)
	returning * into v_poll;

	insert into public.poll_options (poll_id, text, movie_id, position)
	select v_poll.id, mv.title, mv.id, (t.ord - 1)::integer
	from unnest(send_ballot.movie_ids) with ordinality as t(id, ord)
	join public.movies mv on mv.id = t.id;

	insert into public.club_sessions (club_id, date, season_id, poll_id, screening_at, location)
	values (
		v_club.id,
		(coalesce(v_screening, v_closes) at time zone v_club.timezone)::date,
		(
			select s.id from public.seasons s
			where s.club_id = v_club.id and s.end_date is null
			order by s.start_date desc nulls last, s.id
			limit 1
		),
		v_poll.id,
		v_screening,
		v_location
	);

	v_payload := private.ballot_payload(v_poll.id) || jsonb_build_object('film_count', v_count);
	perform private.notify(
		array(
			select m.user_id from public.club_members m
			where m.club_id = v_club.id and m.active and m.user_id <> v_nominator and m.user_id <> v_uid
		),
		v_club.id,
		'ballot_open',
		v_payload
	);
	if v_nominator <> v_uid then
		perform private.notify(
			array[v_nominator],
			v_club.id,
			'ballot_open',
			v_payload || jsonb_build_object(
				'sent_by_name',
				coalesce((select nullif(btrim(u.display_name), '') from public.users u where u.id = v_uid), 'An admin')
			)
		);
	end if;

	return v_poll;
end;
$$;

-- ---------------------------------------------------------------------------
-- [9] Server-owned ids and timestamps
-- ---------------------------------------------------------------------------

-- Column lists instead of whole-table grants, matching what the app writes
-- (the Letterboxd sync inserts and updates reviews through the member's own
-- client; the sleep log sheet inserts session_id, user_id and logged_by).
-- Revoking the table privilege also drops earlier column grants, so this can
-- run again.
revoke insert, update on public.reviews from authenticated;
grant insert (user_id, movie_id, rating, body, watched_on, source, source_url) on public.reviews to authenticated;
grant update (movie_id, rating, body, watched_on) on public.reviews to authenticated;

revoke insert on public.sleep_log from authenticated;
grant insert (session_id, user_id, logged_by) on public.sleep_log to authenticated;

-- The RSVP upsert sends updated_at, so it keeps its column grant; the server
-- overwrites the value on insert as it already did on update.
create or replace trigger rsvps_set_updated_at
before insert or update on public.rsvps
for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------
-- [7] Reviews and watchlists: active clubmates only
-- ---------------------------------------------------------------------------

-- Like shares_club_with, but the other person has to be an active member too.
-- Profiles keep the wider rule, so names and photos stay on old ballots.
create or replace function public.shares_active_club_with(user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
	select shares_active_club_with.user_id = auth.uid()
		or exists (
			select 1
			from public.club_members me
			join public.club_members them on them.club_id = me.club_id
			where me.user_id = auth.uid()
				and me.active
				and them.user_id = shares_active_club_with.user_id
				and them.active
		);
$$;

revoke all on function public.shares_active_club_with(uuid) from public, anon, authenticated;
grant execute on function public.shares_active_club_with(uuid) to authenticated, service_role;

alter policy reviews_select_self_or_clubmate on public.reviews
	using (public.shares_active_club_with(user_id));

alter policy watchlist_items_select_self_or_clubmate on public.watchlist_items
	using (public.shares_active_club_with(user_id));

-- Same as 20261128000004, except that latest_review is null for someone who is
-- no longer an active member of the club, as under the reviews policy.
create or replace function public.member_stats(club_id uuid, user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
	v_club_id alias for $1;
	v_user_id alias for $2;
	v_club_name text;
	v_joined_at timestamptz;
	v_active boolean;
	v_result jsonb;
begin
	perform private.require_member(v_club_id);

	-- A caller who belongs to two clubs must not be able to ask for someone
	-- from the other club. Former members remain visible to their clubmates,
	-- just as they are under the profile policy; their reviews do not.
	select c.name, cm.joined_at, cm.active
	into v_club_name, v_joined_at, v_active
	from public.club_members cm
	join public.clubs c on c.id = cm.club_id
	where cm.club_id = v_club_id and cm.user_id = v_user_id;

	if not found then
		raise exception 'That person is not a member of this club.' using errcode = '42501';
	end if;

	with attendance as materialized (
		select a.session_id, a.reel_number, a.attended,
			m.id as movie_id, m.title, m.runtime_minutes, m.backdrop_path,
			m.dominant_color, m.tone
		from public.session_attendance a
		join public.club_sessions s on s.id = a.session_id
		left join public.movies m on m.id = s.winning_movie_id
		where a.club_id = v_club_id and a.user_id = v_user_id
	),
	totals as (
		select count(*)::integer as total,
			count(*) filter (where attended)::integer as nights,
			count(*) filter (where not attended)::integer as missed
		from attendance
	),
	streak as (
		select attended,
			count(*) filter (where not attended) over (order by reel_number desc) as misses
		from attendance
	),
	recent as (
		select * from attendance order by reel_number desc limit 8
	),
	poll_totals as (
		select count(*)::integer as total,
			count(*) filter (where p.winning_option_id is not null)::integer as won
		from public.polls p
		where p.club_id = v_club_id and p.nominator_id = v_user_id
	),
	directors as (
		select btrim(m.director) as director, count(*)::integer as count
		from public.polls p
		join public.poll_options o on o.poll_id = p.id
		join public.movies m on m.id = o.movie_id
		where p.club_id = v_club_id and p.nominator_id = v_user_id
			and nullif(btrim(m.director), '') is not null
		group by btrim(m.director)
		having count(*) >= 2
	)
	select jsonb_build_object(
		'nights', t.nights,
		'missed', t.missed,
		'attendance_pct', case when t.total = 0 then 0 else round(100.0 * t.nights / t.total)::integer end,
		-- A streak only counts when it reaches the club's latest past reel,
		-- even if a member joined after that reel or its attendance is unknown.
		'current_streak', case when
			(select max(a.reel_number) from attendance a) = (
				select max(s.reel_number) from public.club_sessions s
				where s.club_id = v_club_id and case
					when s.screening_at is not null then s.screening_at <= now()
					else s.date <= current_date
				end
			)
			then (select count(*)::integer from streak where attended and misses = 0)
			else 0 end,
		'picks_won', p.won,
		'picks_total', p.total,
		'last_nights', (
			select coalesce(jsonb_agg(jsonb_build_object(
				'session_id', r.session_id,
				'reel_number', r.reel_number,
				'attended', r.attended,
				'film', case when r.movie_id is null then null else jsonb_build_object(
					'id', r.movie_id, 'title', r.title, 'backdrop_path', r.backdrop_path, 'tone', r.tone,
					'dominant_color', r.dominant_color
				) end
			) order by r.reel_number), '[]'::jsonb)
			from recent r
		),
		'longest_sit', (
			select jsonb_build_object('title', a.title, 'runtime_minutes', a.runtime_minutes)
			from attendance a
			where a.attended and a.runtime_minutes is not null
			order by a.runtime_minutes desc, a.reel_number desc
			limit 1
		),
		'top_nominated_director', (
			select jsonb_build_object('director', d.director, 'count', d.count)
			from directors d order by d.count desc, d.director limit 1
		),
		'fell_asleep', (
			select coalesce(jsonb_agg(jsonb_build_object(
				'id', l.id, 'session_id', l.session_id, 'logged_by', l.logged_by,
				'created_at', l.created_at, 'reel_number', s.reel_number,
				'film', case when m.id is null then null else jsonb_build_object(
					'id', m.id, 'title', m.title, 'backdrop_path', m.backdrop_path, 'tone', m.tone, 'dominant_color', m.dominant_color
				) end
			) order by s.reel_number desc, l.created_at desc), '[]'::jsonb)
			from public.sleep_log l
			join public.club_sessions s on s.id = l.session_id
			left join public.movies m on m.id = s.winning_movie_id
			where s.club_id = v_club_id and l.user_id = v_user_id
		),
		'color_script', (
			select coalesce(jsonb_agg(jsonb_build_object(
				'title', a.title, 'dominant_color', a.dominant_color, 'tone', a.tone
			) order by a.reel_number), '[]'::jsonb)
			from attendance a where a.attended and a.movie_id is not null
		),
		'latest_review', case when v_active then (
			select jsonb_build_object(
				'body', r.body, 'rating', r.rating,
				'movie', jsonb_build_object('id', m.id, 'title', m.title, 'backdrop_path', m.backdrop_path, 'tone', m.tone, 'dominant_color', m.dominant_color),
				'reel_number', (
					select s.reel_number from public.club_sessions s
					where s.club_id = v_club_id and s.winning_movie_id = r.movie_id
						and case when s.screening_at is not null then s.screening_at <= now() else s.date <= current_date end
					order by s.reel_number desc limit 1
				),
				'source_url', r.source_url, 'watched_on', r.watched_on
			)
			from public.reviews r
			join public.movies m on m.id = r.movie_id
			where r.user_id = v_user_id
			order by r.watched_on desc nulls last, r.created_at desc, r.id desc
			limit 1
		) end,
		'joined_at', v_joined_at,
		'club_name', v_club_name
	)
	into v_result
	from totals t cross join poll_totals p;

	return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- [13] The legacy assets bucket
-- ---------------------------------------------------------------------------

-- Only the old app read it (its org chart); this app never touches the bucket.
-- With the policy gone, nobody but the service role can read its files.
drop policy if exists "Authenticated users can view assets 1bqp9qb_0" on storage.objects;

-- ---------------------------------------------------------------------------
-- Realtime
-- ---------------------------------------------------------------------------

-- 20261128000003 adds notifications and polls; poll_votes came from the
-- baseline, which production only marks as applied. Add whichever is missing.
do $$
declare
	t text;
begin
	foreach t in array array['notifications', 'polls', 'poll_votes'] loop
		if not exists (
			select 1 from pg_catalog.pg_publication_tables
			where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
		) then
			execute format('alter publication supabase_realtime add table public.%I', t);
		end if;
	end loop;
end;
$$;
