-- Default screening for a new ballot. Run with `supabase test db`.
-- Self-contained: builds its own users, clubs and films and rolls back.
--
-- send_ballot and ballot_defaults default the screening to the first club night
-- after voting closes AND after the club's latest scheduled screening. The next
-- nominator hears "your turn" the moment a winner is decided, so a ballot is
-- normally sent while the previous reel is still ahead; it must not be put on
-- that reel's night. An explicit screening_at is stored as given.
--
-- Club S (Fridays 20:00 New York): s1 (admin, first in rotation) and s2.
-- p1 has Club P (Fridays too; its sessions are inserted directly) and Club N
-- (no club night).

begin;
create extension if not exists pgtap with schema extensions;

select plan(11);

-- Fixtures (as postgres) -------------------------------------------------------

insert into auth.users (id, email, raw_user_meta_data) values
	('00000000-0000-4000-8000-000000000001', 's1@schedule.test', '{"display_name": "S1"}'),
	('00000000-0000-4000-8000-000000000002', 's2@schedule.test', '{"display_name": "S2"}'),
	('00000000-0000-4000-8000-000000000003', 'p1@schedule.test', '{"display_name": "P1"}');

insert into public.movies (id, title) values
	('00000000-0000-4000-8000-0000000000f1', 'Schedule One'),
	('00000000-0000-4000-8000-0000000000f2', 'Schedule Two'),
	('00000000-0000-4000-8000-0000000000f3', 'Schedule Three'),
	('00000000-0000-4000-8000-0000000000f4', 'Schedule Four');

set local role authenticated;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
do $$
begin
	perform set_config('t.club_s', (public.create_club('Club S', 'America/New_York', 5::smallint, '20:00'::time, 'Room S')).id::text, true);
	perform set_config('t.code_s', (select invite_code from public.clubs where id = current_setting('t.club_s')::uuid), true);
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_s')); end; $$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
do $$
begin
	perform set_config('t.club_p', (public.create_club('Club P', 'America/New_York', 5::smallint, '20:00'::time, 'Room P')).id::text, true);
	perform set_config('t.club_n', (public.create_club('Club N')).id::text, true);
end;
$$;

-- Club S: the first ballot has nothing before it ----------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
select ok(
	(select d.screening_at > d.closes_at
		and d.screening_at <= d.closes_at + interval '8 days'
		and to_char(d.screening_at at time zone 'America/New_York', 'D HH24:MI') = '6 20:00'
		from public.ballot_defaults(current_setting('t.club_s')::uuid) d),
	'with nothing scheduled, the default is the first club night after voting closes'
);

do $$
begin
	perform set_config('t.poll1', (public.send_ballot(
		club_id => current_setting('t.club_s')::uuid,
		movie_ids => array['00000000-0000-4000-8000-0000000000f1', '00000000-0000-4000-8000-0000000000f2']::uuid[]
	)).id::text, true);
	perform set_config('t.opt1', (select id from public.poll_options where poll_id = current_setting('t.poll1')::uuid and position = 0)::text, true);
	perform set_config('t.sess1', (select id from public.club_sessions where poll_id = current_setting('t.poll1')::uuid)::text, true);
end;
$$;

-- The normal flow: the winner is decided, the next nominator is told at once.
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
do $$ begin perform public.cast_vote(current_setting('t.poll1')::uuid, current_setting('t.opt1')::uuid); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
do $$ begin perform public.close_ballot(current_setting('t.poll1')::uuid); end; $$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
select is(
	(select count(*)::integer from public.notifications where kind = 'your_turn'),
	1,
	'the next nominator is told it is their turn while the first reel is still ahead'
);

-- What the Nominate screen previews, and what send_ballot then uses.
do $$
begin
	perform set_config('t.preview', (select d.screening_at::text from public.ballot_defaults(current_setting('t.club_s')::uuid) d), true);
end;
$$;
select is(
	(select d.screening_at at time zone 'America/New_York' from public.ballot_defaults(current_setting('t.club_s')::uuid) d),
	(select s.screening_at at time zone 'America/New_York' + interval '7 days'
		from public.club_sessions s where s.id = current_setting('t.sess1')::uuid),
	'ballot_defaults previews the club night after the previous reel'
);

do $$
begin
	perform set_config('t.poll2', (public.send_ballot(
		club_id => current_setting('t.club_s')::uuid,
		movie_ids => array['00000000-0000-4000-8000-0000000000f3']::uuid[]
	)).id::text, true);
	perform set_config('t.sess2', (select id from public.club_sessions where poll_id = current_setting('t.poll2')::uuid)::text, true);
end;
$$;
select is(
	(select s.screening_at at time zone 'America/New_York' from public.club_sessions s where s.id = current_setting('t.sess2')::uuid),
	(select s.screening_at at time zone 'America/New_York' + interval '7 days'
		from public.club_sessions s where s.id = current_setting('t.sess1')::uuid),
	'a ballot sent while the previous reel is ahead is scheduled the club night after it'
);
select is(
	(select s2.date - s1.date from public.club_sessions s1, public.club_sessions s2
		where s1.id = current_setting('t.sess1')::uuid and s2.id = current_setting('t.sess2')::uuid),
	7,
	'a week later, on its own date'
);
select is(
	(select s.screening_at::text from public.club_sessions s where s.id = current_setting('t.sess2')::uuid),
	current_setting('t.preview'),
	'send_ballot uses what ballot_defaults previewed'
);

-- An explicit screening_at is not moved, even onto an existing reel's night.
do $$ begin perform public.close_ballot(current_setting('t.poll2')::uuid); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
do $$
declare
	v_explicit constant timestamptz := (select s.screening_at from public.club_sessions s where s.id = current_setting('t.sess1')::uuid);
	v_poll public.polls;
begin
	v_poll := public.send_ballot(
		club_id => current_setting('t.club_s')::uuid,
		movie_ids => array['00000000-0000-4000-8000-0000000000f4']::uuid[],
		screening_at => v_explicit
	);
	perform set_config('t.sess3', (select s.id from public.club_sessions s where s.poll_id = v_poll.id)::text, true);
end;
$$;
select is(
	(select s.screening_at from public.club_sessions s where s.id = current_setting('t.sess3')::uuid),
	(select s.screening_at from public.club_sessions s where s.id = current_setting('t.sess1')::uuid),
	'an explicit screening_at is stored as given'
);

-- Club P: earlier and later sessions ------------------------------------------------

reset role;
insert into public.club_sessions (club_id, date, screening_at) values
	(current_setting('t.club_p')::uuid, current_date - 30, now() - interval '30 days');

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
select ok(
	(select d.screening_at > d.closes_at
		and d.screening_at <= d.closes_at + interval '8 days'
		and to_char(d.screening_at at time zone 'America/New_York', 'D HH24:MI') = '6 20:00'
		from public.ballot_defaults(current_setting('t.club_p')::uuid) d),
	'a screening that already happened does not move the default'
);

reset role;
insert into public.club_sessions (club_id, date, screening_at) values
	(current_setting('t.club_p')::uuid, (now() + interval '20 days')::date, now() + interval '20 days');

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
select ok(
	(select d.screening_at > l.latest
		and d.screening_at <= l.latest + interval '8 days'
		and to_char(d.screening_at at time zone 'America/New_York', 'D HH24:MI') = '6 20:00'
		from public.ballot_defaults(current_setting('t.club_p')::uuid) d,
			(select max(s.screening_at) as latest from public.club_sessions s where s.club_id = current_setting('t.club_p')::uuid) l),
	'the default goes after the latest scheduled screening, however far ahead'
);

do $$
begin
	perform set_config('t.preview_p', (select d.screening_at::text from public.ballot_defaults(current_setting('t.club_p')::uuid) d), true);
	perform public.send_ballot(
		club_id => current_setting('t.club_p')::uuid,
		movie_ids => array['00000000-0000-4000-8000-0000000000f1']::uuid[]
	);
end;
$$;
select is(
	(select s.screening_at::text from public.club_sessions s join public.polls p on p.id = s.poll_id
		where p.club_id = current_setting('t.club_p')::uuid),
	current_setting('t.preview_p'),
	'send_ballot uses it too'
);

-- Club N: without a club night there is nothing to default to --------------------------

reset role;
insert into public.club_sessions (club_id, date, screening_at) values
	(current_setting('t.club_n')::uuid, (now() + interval '10 days')::date, now() + interval '10 days');

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
select is(
	(select d.screening_at from public.ballot_defaults(current_setting('t.club_n')::uuid) d),
	null::timestamptz,
	'a club without a club night has no default screening, whatever is scheduled'
);

reset role;
select * from finish();
rollback;
