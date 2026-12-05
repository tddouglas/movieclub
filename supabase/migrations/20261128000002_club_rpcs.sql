-- Club, rotation, ballot and notification RPCs.
--
-- Public RPCs are security definer with explicit membership/role checks and
-- raise plain-language messages the UI can show as-is. SQLSTATE -> HTTP
-- status through PostgREST:
--   42501  not allowed (not a member / not admin / not your turn) -> 403
--   PT404  not found (invite code, member)                        -> 404
--   P0001  validation (default for raise exception)               -> 400
-- Internal helpers live in the unexposed `private` schema.

-- ---------------------------------------------------------------------------
-- Private helpers
-- ---------------------------------------------------------------------------

create function private.require_member(p_club_id uuid)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
	if auth.uid() is null then
		raise exception 'Sign in first.' using errcode = '42501';
	end if;
	if not public.is_club_member(p_club_id) then
		raise exception 'You are not a member of this club.' using errcode = '42501';
	end if;
end;
$$;

create function private.require_admin(p_club_id uuid)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
	perform private.require_member(p_club_id);
	if not public.is_club_admin(p_club_id) then
		raise exception 'Only a club admin can do that.' using errcode = '42501';
	end if;
end;
$$;

create function private.validate_club_settings(
	p_name text,
	p_timezone text,
	p_screening_weekday smallint,
	p_default_location text,
	p_voting_hours integer
)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
	if p_name is null or char_length(btrim(p_name)) = 0 then
		raise exception 'Give the club a name.';
	end if;
	if char_length(btrim(p_name)) > 80 then
		raise exception 'Keep the club name to 80 characters.';
	end if;
	if p_timezone is null or not exists (select 1 from pg_catalog.pg_timezone_names t where t.name = p_timezone) then
		raise exception 'That time zone is not recognized.';
	end if;
	if p_screening_weekday is not null and p_screening_weekday not between 0 and 6 then
		raise exception 'Screening day must be 0 (Sunday) through 6 (Saturday).';
	end if;
	if char_length(p_default_location) > 120 then
		raise exception 'Keep the location to 120 characters.';
	end if;
	if p_voting_hours is null or p_voting_hours not between 1 and 336 then
		raise exception 'Voting has to last between 1 hour and 14 days.';
	end if;
end;
$$;

-- Next screening strictly after p_after: the club weekday at the club time
-- (20:00 when unset), in the club time zone. NULL when the club has no day.
create function private.next_screening_at(
	p_timezone text,
	p_weekday smallint,
	p_time time,
	p_after timestamptz
)
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
	local_after timestamp;
	candidate timestamp;
begin
	if p_weekday is null or p_after is null then
		return null;
	end if;
	local_after := p_after at time zone p_timezone;
	candidate := (local_after::date + ((p_weekday - extract(dow from local_after)::integer + 7) % 7))
		+ coalesce(p_time, time '20:00');
	if candidate <= local_after then
		candidate := candidate + interval '7 days';
	end if;
	return candidate at time zone p_timezone;
end;
$$;

-- Default screening for a ballot that closes at p_closes: the first club night
-- after both the close and the club's latest scheduled screening. A ballot is
-- usually sent while the previous reel is still ahead (the next nominator is
-- told the moment a winner is decided); it must not land on that reel's night.
create function private.default_screening_at(p_club_id uuid, p_closes timestamptz)
returns timestamptz
language sql
stable
set search_path = ''
as $$
	select private.next_screening_at(
		c.timezone,
		c.screening_weekday,
		c.screening_time,
		greatest(p_closes, (select max(s.screening_at) from public.club_sessions s where s.club_id = c.id))
	)
	from public.clubs c
	where c.id = p_club_id;
$$;

-- Next active member in rotation after the most recent ballot's nominator;
-- the first in rotation when there is no previous nominator.
create function private.next_nominator(p_club_id uuid)
returns uuid
language sql
stable
set search_path = ''
as $$
	with last_nominator as (
		select m.rotation_position
		from public.polls p
		left join public.club_members m on m.club_id = p.club_id and m.user_id = p.nominator_id
		where p.club_id = p_club_id and p.nominator_id is not null
		order by p.created_at desc nulls last, p.id desc
		limit 1
	),
	rotation as (
		select m.user_id, m.rotation_position
		from public.club_members m
		where m.club_id = p_club_id and m.active and m.rotation_position is not null
	)
	select coalesce(
		(
			select r.user_id
			from rotation r
			join last_nominator l on r.rotation_position > l.rotation_position
			order by r.rotation_position
			limit 1
		),
		(select r.user_id from rotation r order by r.rotation_position limit 1)
	);
$$;

-- Options sharing the highest vote count, in ballot order (NULL: no options).
create function private.top_options(p_poll_id uuid)
returns uuid[]
language sql
stable
set search_path = ''
as $$
	with tally as (
		select o.id, o.position, count(v.id) as votes
		from public.poll_options o
		left join public.poll_votes v on v.poll_option_id = o.id
		where o.poll_id = p_poll_id
		group by o.id, o.position
	)
	select array_agg(t.id order by t.position, t.id)
	from tally t
	where t.votes = (select max(x.votes) from tally x);
$$;

create function private.notify(p_user_ids uuid[], p_club_id uuid, p_kind text, p_payload jsonb)
returns void
language sql
volatile
set search_path = ''
as $$
	insert into public.notifications (user_id, club_id, kind, payload)
	select distinct
		u.id,
		p_club_id,
		p_kind,
		coalesce(p_payload, '{}'::jsonb)
			|| jsonb_build_object('club_name', (select c.name from public.clubs c where c.id = p_club_id))
	from unnest(p_user_ids) as u(id)
	where u.id is not null;
$$;

-- Common payload for ballot notifications.
create function private.ballot_payload(p_poll_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
	select jsonb_build_object(
		'poll_id', p.id,
		'session_id', s.id,
		'reel_number', s.reel_number,
		'nominator_id', p.nominator_id,
		'nominator_name', u.display_name,
		'closes_at', p.closes_at,
		'screening_at', s.screening_at,
		'location', s.location
	)
	from public.polls p
	left join public.club_sessions s on s.poll_id = p.id
	left join public.users u on u.id = p.nominator_id
	where p.id = p_poll_id;
$$;

-- Records the winner, links the session's film, notifies members and the
-- next nominator. Caller holds the poll row lock.
create function private.set_winner(p_poll_id uuid, p_option_id uuid, p_tie_broken boolean)
returns void
language plpgsql
volatile
set search_path = ''
as $$
declare
	v_poll public.polls;
	v_option public.poll_options;
	v_club public.clubs;
	v_movie_id uuid;
	v_session_id uuid;
	v_next uuid;
begin
	select * into strict v_poll from public.polls p where p.id = p_poll_id;
	select * into strict v_option from public.poll_options o where o.id = p_option_id and o.poll_id = p_poll_id;
	select * into strict v_club from public.clubs c where c.id = v_poll.club_id;

	v_movie_id := v_option.movie_id;
	if v_movie_id is null then
		-- Free-text option from the old app: give the winner a catalog row.
		insert into public.movies (title) values (btrim(v_option.text)) returning id into v_movie_id;
		update public.poll_options o set movie_id = v_movie_id where o.id = v_option.id;
	end if;

	update public.polls p set winning_option_id = v_option.id where p.id = v_poll.id;

	update public.club_sessions s
	set winning_movie_id = v_movie_id
	where s.poll_id = v_poll.id
	returning s.id into v_session_id;

	if v_session_id is null then
		-- Ballots opened before sessions were created at send time.
		insert into public.club_sessions (club_id, date, season_id, poll_id, winning_movie_id, location)
		values (
			v_club.id,
			(now() at time zone v_club.timezone)::date,
			(
				select s.id from public.seasons s
				where s.club_id = v_club.id and s.end_date is null
				order by s.start_date desc nulls last, s.id
				limit 1
			),
			v_poll.id,
			v_movie_id,
			v_club.default_location
		);
	end if;

	perform private.notify(
		array(select m.user_id from public.club_members m where m.club_id = v_club.id and m.active),
		v_club.id,
		'winner',
		private.ballot_payload(v_poll.id) || jsonb_build_object(
			'option_id', v_option.id,
			'movie_id', v_movie_id,
			'movie_title', (select mv.title from public.movies mv where mv.id = v_movie_id),
			'tie_broken', p_tie_broken
		)
	);

	v_next := private.next_nominator(v_club.id);
	if v_next is not null then
		perform private.notify(
			array[v_next],
			v_club.id,
			'your_turn',
			jsonb_build_object(
				'previous_poll_id', v_poll.id,
				'previous_reel_number', (select s.reel_number from public.club_sessions s where s.poll_id = v_poll.id)
			)
		);
	end if;
end;
$$;

-- Closes voting. One top option -> winner; several -> tie for the nominator
-- or an admin to break. Closing a closed ballot returns it unchanged.
create function private.close_poll(p_poll_id uuid)
returns public.polls
language plpgsql
volatile
set search_path = ''
as $$
declare
	v_poll public.polls;
	v_top uuid[];
begin
	select * into v_poll from public.polls p where p.id = p_poll_id for update;
	if not found then
		raise exception 'That ballot does not exist.' using errcode = 'PT404';
	end if;
	if v_poll.closed_at is not null then
		return v_poll;
	end if;

	update public.polls p set closed_at = now(), active = false where p.id = p_poll_id;

	v_top := private.top_options(p_poll_id);
	if cardinality(v_top) = 1 then
		perform private.set_winner(p_poll_id, v_top[1], false);
	elsif cardinality(v_top) > 1 then
		perform private.notify(
			array(
				select m.user_id
				from public.club_members m
				where m.club_id = v_poll.club_id
					and m.active
					and (m.role = 'admin' or m.user_id = v_poll.nominator_id)
			),
			v_poll.club_id,
			'tie_break',
			private.ballot_payload(p_poll_id) || jsonb_build_object(
				'option_ids', to_jsonb(v_top),
				'votes', (select count(*) from public.poll_votes v where v.poll_option_id = v_top[1])
			)
		);
	end if;

	select * into v_poll from public.polls p where p.id = p_poll_id;
	return v_poll;
end;
$$;

revoke all on all functions in schema private from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Clubs
-- ---------------------------------------------------------------------------

create function public.create_club(
	name text,
	timezone text default 'America/New_York',
	screening_weekday smallint default null,
	screening_time time default null,
	default_location text default null
)
returns public.clubs
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_uid uuid := auth.uid();
	v_name text := btrim(create_club.name);
	v_timezone text := coalesce(nullif(btrim(create_club.timezone), ''), 'America/New_York');
	v_location text := nullif(btrim(create_club.default_location), '');
	v_club public.clubs;
begin
	if v_uid is null then
		raise exception 'Sign in first.' using errcode = '42501';
	end if;
	perform private.validate_club_settings(v_name, v_timezone, create_club.screening_weekday, v_location, 48);

	insert into public.clubs (name, timezone, screening_weekday, screening_time, default_location, created_by)
	values (v_name, v_timezone, create_club.screening_weekday, create_club.screening_time, v_location, v_uid)
	returning * into v_club;

	insert into public.club_members (club_id, user_id, role, rotation_position)
	values (v_club.id, v_uid, 'admin', 1);

	return v_club;
end;
$$;

-- Idempotent: joining a club you are in returns it; a deactivated member is
-- reactivated as a plain member, whatever role they had before (admins rotate
-- the code to keep someone out).
create function public.join_club(invite_code text)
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

-- Club name and size for the join screen. Empty when the code matches nothing.
create function public.club_invite_preview(invite_code text)
returns table (club_id uuid, name text, member_count integer, is_member boolean)
language sql
stable
security definer
set search_path = public
as $$
	select
		c.id,
		c.name,
		(select count(*)::integer from public.club_members m where m.club_id = c.id and m.active),
		exists (
			select 1 from public.club_members m
			where m.club_id = c.id and m.user_id = auth.uid() and m.active
		)
	from public.clubs c
	where auth.uid() is not null
		and c.invite_code = upper(regexp_replace(coalesce(club_invite_preview.invite_code, ''), '[^A-Za-z0-9]', '', 'g'));
$$;

create function public.regenerate_invite_code(club_id uuid)
returns text
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_code text;
	v_attempt integer := 0;
begin
	perform private.require_admin(regenerate_invite_code.club_id);
	loop
		v_attempt := v_attempt + 1;
		v_code := private.generate_invite_code();
		begin
			update public.clubs c set invite_code = v_code where c.id = regenerate_invite_code.club_id;
			return v_code;
		exception when unique_violation then
			if v_attempt >= 5 then
				raise;
			end if;
		end;
	end loop;
end;
$$;

create function public.update_club(
	club_id uuid,
	name text,
	timezone text,
	screening_weekday smallint,
	screening_time time,
	default_location text,
	voting_hours integer
)
returns public.clubs
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_name text := btrim(update_club.name);
	v_timezone text := btrim(update_club.timezone);
	v_location text := nullif(btrim(update_club.default_location), '');
	v_club public.clubs;
begin
	perform private.require_admin(update_club.club_id);
	perform private.validate_club_settings(
		v_name, v_timezone, update_club.screening_weekday, v_location, update_club.voting_hours
	);

	update public.clubs c
	set name = v_name,
		timezone = v_timezone,
		screening_weekday = update_club.screening_weekday,
		screening_time = update_club.screening_time,
		default_location = v_location,
		voting_hours = update_club.voting_hours
	where c.id = update_club.club_id
	returning * into v_club;

	return v_club;
end;
$$;

-- Admin edits a membership: role, active (false = removed from the club,
-- history kept; a removed member is stored as a plain member) and title. A club
-- always keeps one active admin.
create function public.update_member(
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
	v_member public.club_members;
begin
	perform private.require_admin(update_member.club_id);
	perform 1 from public.clubs c where c.id = update_member.club_id for update;

	if v_role is null or v_role not in ('admin', 'member') then
		raise exception 'Role must be admin or member.';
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
		club_title = nullif(btrim(update_member.club_title), ''),
		rotation_position = coalesce(
			m.rotation_position,
			(select coalesce(max(x.rotation_position), 0) + 1 from public.club_members x where x.club_id = m.club_id)
		)
	where m.club_id = update_member.club_id and m.user_id = update_member.user_id
	returning * into v_member;

	return v_member;
end;
$$;

-- ---------------------------------------------------------------------------
-- Rotation
-- ---------------------------------------------------------------------------

-- Random order for active members (1..n); inactive members keep their
-- relative order after them.
create function public.shuffle_rotation(club_id uuid)
returns setof public.club_members
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
begin
	perform private.require_admin(shuffle_rotation.club_id);
	perform 1 from public.clubs c where c.id = shuffle_rotation.club_id for update;

	update public.club_members m
	set rotation_position = o.position
	from (
		select
			x.user_id,
			row_number() over (
				order by (not x.active), case when x.active then random() end, x.rotation_position nulls last, x.joined_at, x.user_id
			) as position
		from public.club_members x
		where x.club_id = shuffle_rotation.club_id
	) o
	where m.club_id = shuffle_rotation.club_id and m.user_id = o.user_id;

	return query
		select * from public.club_members m
		where m.club_id = shuffle_rotation.club_id
		order by m.rotation_position;
end;
$$;

-- user_ids = the new order. Must list every active member once; unlisted
-- inactive members follow.
create function public.set_rotation(club_id uuid, user_ids uuid[])
returns setof public.club_members
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
begin
	perform private.require_admin(set_rotation.club_id);
	perform 1 from public.clubs c where c.id = set_rotation.club_id for update;

	if coalesce(cardinality(set_rotation.user_ids), 0) = 0
		or array_position(set_rotation.user_ids, null) is not null then
		raise exception 'List every active member in the new order.';
	end if;
	if (select count(distinct t.id) from unnest(set_rotation.user_ids) as t(id)) <> cardinality(set_rotation.user_ids) then
		raise exception 'Each member can only appear once in the rotation.';
	end if;
	if exists (
		select 1 from unnest(set_rotation.user_ids) as t(id)
		where not exists (
			select 1 from public.club_members m where m.club_id = set_rotation.club_id and m.user_id = t.id
		)
	) then
		raise exception 'Everyone in the rotation has to be a member of this club.';
	end if;
	if exists (
		select 1 from public.club_members m
		where m.club_id = set_rotation.club_id and m.active and m.user_id <> all (set_rotation.user_ids)
	) then
		raise exception 'List every active member in the new order.';
	end if;

	update public.club_members m
	set rotation_position = o.position
	from (
		select
			x.user_id,
			row_number() over (order by t.ord nulls last, x.rotation_position nulls last, x.joined_at, x.user_id) as position
		from public.club_members x
		left join unnest(set_rotation.user_ids) with ordinality as t(id, ord) on t.id = x.user_id
		where x.club_id = set_rotation.club_id
	) o
	where m.club_id = set_rotation.club_id and m.user_id = o.user_id;

	return query
		select * from public.club_members m
		where m.club_id = set_rotation.club_id
		order by m.rotation_position;
end;
$$;

create function public.current_nominator(club_id uuid)
returns uuid
language plpgsql
stable
security definer
set search_path = public
as $$
#variable_conflict use_column
begin
	perform private.require_member(current_nominator.club_id);
	return private.next_nominator(current_nominator.club_id);
end;
$$;

-- ---------------------------------------------------------------------------
-- Ballots
-- ---------------------------------------------------------------------------

-- What send_ballot would use right now when closes_at/screening_at/location
-- are left empty.
create function public.ballot_defaults(club_id uuid)
returns table (closes_at timestamptz, screening_at timestamptz, location text)
language plpgsql
stable
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_club public.clubs;
	v_closes timestamptz;
begin
	perform private.require_member(ballot_defaults.club_id);
	select * into v_club from public.clubs c where c.id = ballot_defaults.club_id;
	v_closes := now() + make_interval(hours => v_club.voting_hours);
	return query select
		v_closes,
		private.default_screening_at(v_club.id, v_closes),
		v_club.default_location;
end;
$$;

-- Opens a ballot: poll + options (position = array order) + session, then
-- notifies the active members except the sender. When an admin sent it for
-- someone else, that nominator hears too (payload sent_by_name says who sent
-- it) and the sender, who knows, does not. Empty closes_at/screening_at/
-- location come from the club defaults; the default screening is the first club
-- night after voting closes and after the club's latest scheduled screening.
-- Whose ballot it is: a member sends their own, and only on their turn. An
-- admin out of turn sends the current nominator's ballot (the caller's own
-- only when nobody is in the rotation), so the rotation carries on after that
-- member. An admin may also name any active member in nominator_id; anyone
-- else naming somebody but themselves is refused. movie_ids comes second so
-- it is the one required argument after club_id; call with named arguments.
create function public.send_ballot(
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

-- One vote per member per ballot; voting again changes it.
create function public.cast_vote(poll_id uuid, option_id uuid)
returns public.poll_votes
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_poll public.polls;
	v_vote public.poll_votes;
begin
	select * into v_poll from public.polls p where p.id = cast_vote.poll_id for share;
	if not found then
		raise exception 'You are not a member of this club.' using errcode = '42501';
	end if;
	perform private.require_member(v_poll.club_id);

	if v_poll.closed_at is not null or v_poll.closes_at <= now() then
		raise exception 'Voting is closed for this ballot.';
	end if;
	if not exists (
		select 1 from public.poll_options o where o.id = cast_vote.option_id and o.poll_id = v_poll.id
	) then
		raise exception 'That film is not on this ballot.';
	end if;

	insert into public.poll_votes as v (poll_id, poll_option_id, user_id)
	values (v_poll.id, cast_vote.option_id, auth.uid())
	on conflict on constraint unique_user_vote_per_poll do update
		set poll_option_id = excluded.poll_option_id,
			cast_at = now()
	returning * into v_vote;

	return v_vote;
end;
$$;

create function public.close_ballot(poll_id uuid)
returns public.polls
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_poll public.polls;
begin
	select * into v_poll from public.polls p where p.id = close_ballot.poll_id;
	if not found then
		raise exception 'You are not a member of this club.' using errcode = '42501';
	end if;
	perform private.require_member(v_poll.club_id);
	if v_poll.nominator_id is distinct from auth.uid() and not public.is_club_admin(v_poll.club_id) then
		raise exception 'Only the nominator or a club admin can close this ballot.' using errcode = '42501';
	end if;
	return private.close_poll(v_poll.id);
end;
$$;

-- Picks the winner of a ballot that closed in a tie. Only the club's latest
-- ballot can still be decided: send_ballot waits for a real tie, so older
-- closed ballots without a winner are abandoned polls from the old app.
create function public.break_tie(poll_id uuid, option_id uuid)
returns public.polls
language plpgsql
volatile
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
	v_poll public.polls;
begin
	select * into v_poll from public.polls p where p.id = break_tie.poll_id for update;
	if not found then
		raise exception 'You are not a member of this club.' using errcode = '42501';
	end if;
	perform private.require_member(v_poll.club_id);
	if v_poll.nominator_id is distinct from auth.uid() and not public.is_club_admin(v_poll.club_id) then
		raise exception 'Only the nominator or a club admin can break the tie.' using errcode = '42501';
	end if;

	if v_poll.closed_at is null then
		raise exception 'Close the ballot before breaking a tie.';
	end if;
	if v_poll.winning_option_id is not null then
		if v_poll.winning_option_id = break_tie.option_id then
			return v_poll;
		end if;
		raise exception 'This ballot already has a winner.';
	end if;
	if exists (
		select 1 from public.club_sessions s where s.poll_id = v_poll.id and s.winning_movie_id is not null
	) then
		raise exception 'This ballot already has a winner.';
	end if;
	if exists (
		select 1 from public.polls q
		where q.club_id = v_poll.club_id
			and (coalesce(q.created_at, '-infinity'::timestamptz), q.id)
				> (coalesce(v_poll.created_at, '-infinity'::timestamptz), v_poll.id)
	) then
		raise exception 'Only the latest ballot can still be decided.';
	end if;
	if not coalesce(break_tie.option_id = any (private.top_options(v_poll.id)), false) then
		raise exception 'Pick one of the tied films.';
	end if;

	perform private.set_winner(v_poll.id, break_tie.option_id, true);

	select * into v_poll from public.polls p where p.id = v_poll.id;
	return v_poll;
end;
$$;

-- pg_cron, every minute: closes ballots past closes_at, sends the one-time
-- "closing soon" reminder to members who have not voted (24 h before close,
-- or halfway through shorter windows) and the RSVP reminder 24 h before a
-- decided screening to members without an RSVP. Returns ballots closed.
create function public.close_due_ballots()
returns integer
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
	r record;
	v_closed integer := 0;
begin
	for r in
		update public.polls p
		set closing_reminder_sent_at = now()
		where p.closed_at is null
			and p.closing_reminder_sent_at is null
			and p.closes_at > now()
			and now() >= greatest(
				p.closes_at - interval '24 hours',
				coalesce(p.created_at, p.closes_at) + (p.closes_at - coalesce(p.created_at, p.closes_at)) / 2
			)
		returning p.id, p.club_id
	loop
		perform private.notify(
			array(
				select m.user_id from public.club_members m
				where m.club_id = r.club_id
					and m.active
					and not exists (select 1 from public.poll_votes v where v.poll_id = r.id and v.user_id = m.user_id)
			),
			r.club_id,
			'ballot_closing',
			private.ballot_payload(r.id)
		);
	end loop;

	for r in
		update public.club_sessions s
		set rsvp_reminder_sent_at = now()
		where s.rsvp_reminder_sent_at is null
			and s.winning_movie_id is not null
			and s.screening_at > now()
			and s.screening_at <= now() + interval '24 hours'
		returning s.id, s.club_id, s.reel_number, s.screening_at, s.location, s.winning_movie_id
	loop
		perform private.notify(
			array(
				select m.user_id from public.club_members m
				where m.club_id = r.club_id
					and m.active
					and not exists (select 1 from public.rsvps x where x.session_id = r.id and x.user_id = m.user_id)
			),
			r.club_id,
			'rsvp_reminder',
			jsonb_build_object(
				'session_id', r.id,
				'reel_number', r.reel_number,
				'screening_at', r.screening_at,
				'location', r.location,
				'movie_id', r.winning_movie_id,
				'movie_title', (select mv.title from public.movies mv where mv.id = r.winning_movie_id)
			)
		);
	end loop;

	for r in
		select p.id
		from public.polls p
		where p.closed_at is null and p.closes_at <= now()
		order by p.closes_at
	loop
		begin
			perform private.close_poll(r.id);
			v_closed := v_closed + 1;
		exception when others then
			raise warning 'close_due_ballots: closing % failed: %', r.id, sqlerrm;
		end;
	end loop;

	return v_closed;
end;
$$;

-- ---------------------------------------------------------------------------
-- Notifications
-- ---------------------------------------------------------------------------

-- Marks the caller's notifications read: the given ids, or all when NULL.
create function public.mark_notifications_read(ids uuid[] default null)
returns integer
language sql
volatile
security definer
set search_path = public
as $$
	with updated as (
		update public.notifications n
		set read_at = now()
		where n.user_id = auth.uid()
			and n.read_at is null
			and (mark_notifications_read.ids is null or n.id = any (mark_notifications_read.ids))
		returning 1
	)
	select count(*)::integer from updated;
$$;

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------

revoke all on function
	public.create_club(text, text, smallint, time, text),
	public.join_club(text),
	public.club_invite_preview(text),
	public.regenerate_invite_code(uuid),
	public.update_club(uuid, text, text, smallint, time, text, integer),
	public.update_member(uuid, uuid, text, boolean, text),
	public.shuffle_rotation(uuid),
	public.set_rotation(uuid, uuid[]),
	public.current_nominator(uuid),
	public.ballot_defaults(uuid),
	public.send_ballot(uuid, uuid[], text, timestamptz, timestamptz, text, uuid),
	public.cast_vote(uuid, uuid),
	public.close_ballot(uuid),
	public.break_tie(uuid, uuid),
	public.close_due_ballots(),
	public.mark_notifications_read(uuid[])
from public, anon, authenticated;

grant execute on function
	public.create_club(text, text, smallint, time, text),
	public.join_club(text),
	public.club_invite_preview(text),
	public.regenerate_invite_code(uuid),
	public.update_club(uuid, text, text, smallint, time, text, integer),
	public.update_member(uuid, uuid, text, boolean, text),
	public.shuffle_rotation(uuid),
	public.set_rotation(uuid, uuid[]),
	public.current_nominator(uuid),
	public.ballot_defaults(uuid),
	public.send_ballot(uuid, uuid[], text, timestamptz, timestamptz, text, uuid),
	public.cast_vote(uuid, uuid),
	public.close_ballot(uuid),
	public.break_tie(uuid, uuid),
	public.mark_notifications_read(uuid[])
to authenticated;

grant execute on all functions in schema public to service_role;
