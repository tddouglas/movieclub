-- Regression tests for the pre-push schema review. Run with `supabase test db`.
-- Self-contained: builds its own users, clubs and films and rolls back.
--
--   B1  a removed admin stays out of the club    S1  RSVPs only until the screening
--   S2  headshots for clubmates only              S4  objects created later are closed to anon
--   N1  audit table for the dropped user columns  N2  break_tie only on the latest ballot
--   N3  reviews unique per member and URL         N5  pg_cron history is purged
-- and the paths the first suite left open: the legacy close (no nominator, no
-- deadline), send_ballot guards, ties from close_due_ballots, the last-admin
-- rule, notifications, sleep_log and own-row writes.
--
-- u1 is admin of clubs R, L and T, u2-u4 are members, u5 is in no club and u6 is
-- the only member of Club Q. Club R: B1 and S1. Club L: the old app's poll.
-- Club T: ties and nominators.

begin;
create extension if not exists pgtap with schema extensions;

select plan(59);

-- Fixtures (as postgres) -------------------------------------------------------

insert into auth.users (id, email, raw_user_meta_data) values
	('00000000-0000-4000-9000-000000000001', 'u1@regress.test', '{"display_name": "U1"}'),
	('00000000-0000-4000-9000-000000000002', 'u2@regress.test', '{"display_name": "U2"}'),
	('00000000-0000-4000-9000-000000000003', 'u3@regress.test', '{"display_name": "U3"}'),
	('00000000-0000-4000-9000-000000000004', 'u4@regress.test', '{"display_name": "U4"}'),
	('00000000-0000-4000-9000-000000000005', 'u5@regress.test', '{"display_name": "U5"}'),
	('00000000-0000-4000-9000-000000000006', 'u6@regress.test', '{"display_name": "U6"}');

insert into public.movies (id, title) values
	('00000000-0000-4000-9000-0000000000f1', 'Regress One'),
	('00000000-0000-4000-9000-0000000000f2', 'Regress Two'),
	('00000000-0000-4000-9000-0000000000f3', 'Regress Three');

set local role authenticated;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000006", "role": "authenticated"}';
do $$ begin perform public.create_club('Club Q'); end; $$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000001", "role": "authenticated"}';
do $$
begin
	perform set_config('t.club_r', (public.create_club('Club R', 'America/New_York', 5::smallint, '20:00'::time, 'Room R')).id::text, true);
	perform set_config('t.code_r', (select invite_code from public.clubs where id = current_setting('t.club_r')::uuid), true);
	perform set_config('t.club_t', (public.create_club('Club T', 'America/New_York', 5::smallint, '20:00'::time, 'Room T')).id::text, true);
	perform set_config('t.code_t', (select invite_code from public.clubs where id = current_setting('t.club_t')::uuid), true);
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000002", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_r')); perform public.join_club(current_setting('t.code_t')); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000003", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_r')); perform public.join_club(current_setting('t.code_t')); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000004", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_r')); perform public.join_club(current_setting('t.code_t')); end; $$;

-- B1: a removed admin stays out; a legacy inactive admin rejoins as a member -------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000001", "role": "authenticated"}';
do $$
begin
	perform public.update_member(current_setting('t.club_r')::uuid, '00000000-0000-4000-9000-000000000004', 'admin', true, null);
	-- What the Remove button sends: the member's current role with active = false.
	perform public.update_member(current_setting('t.club_r')::uuid, '00000000-0000-4000-9000-000000000004', 'admin', false, null);
end;
$$;
select is(
	(select row(role, active)::text from public.club_members
		where club_id = current_setting('t.club_r')::uuid and user_id = '00000000-0000-4000-9000-000000000004'),
	'(member,f)',
	'update_member stores a removed admin as a plain member'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000004", "role": "authenticated"}';
select is(public.is_club_member(current_setting('t.club_r')::uuid), false, 'the removed admin is out of the club');
select throws_ok(
	$$ select public.join_club(current_setting('t.code_r')) $$,
	'42501', 'An admin removed you from this club. Ask them to add you back.',
	'a removed admin cannot rejoin with the invite code'
);
select throws_ok(
	$$ select public.update_member(current_setting('t.club_r')::uuid, '00000000-0000-4000-9000-000000000001', 'member', false, null) $$,
	'42501', 'You are not a member of this club.',
	'and cannot remove the admin who removed them'
);

-- The data step keeps legacy admin = true, active = false users in this state.
-- The old app never recorded a removal, so they have no removed_at.
reset role;
update public.club_members set role = 'admin', active = false, removed_at = null
	where club_id = current_setting('t.club_r')::uuid and user_id = '00000000-0000-4000-9000-000000000004';

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000004", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_r')); end; $$;
select is(
	(select role from public.club_members
		where club_id = current_setting('t.club_r')::uuid and user_id = '00000000-0000-4000-9000-000000000004'),
	'member',
	'join_club resets a stored admin role when it reactivates a legacy membership'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000001", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_r')); end; $$;
select is(
	public.is_club_admin(current_setting('t.club_r')::uuid),
	true,
	'an active admin who enters the code again stays an admin'
);

-- S1: RSVPs only until the screening ---------------------------------------------

reset role;
update public.club_members set joined_at = now() - interval '1 year' where club_id = current_setting('t.club_r')::uuid;
insert into public.polls (id, club_id, question, closed_at, active, created_at) values
	('00000000-0000-4000-9000-0000000000c1', current_setting('t.club_r')::uuid, 'Old?',
		now() - interval '100 days', false, now() - interval '102 days');
insert into public.poll_options (id, poll_id, text, movie_id, position) values
	('00000000-0000-4000-9000-0000000000d1', '00000000-0000-4000-9000-0000000000c1', 'Regress One',
		'00000000-0000-4000-9000-0000000000f1', 0);
update public.polls set winning_option_id = '00000000-0000-4000-9000-0000000000d1'
	where id = '00000000-0000-4000-9000-0000000000c1';
insert into public.poll_votes (poll_id, poll_option_id, user_id) values
	('00000000-0000-4000-9000-0000000000c1', '00000000-0000-4000-9000-0000000000d1', '00000000-0000-4000-9000-000000000001'),
	('00000000-0000-4000-9000-0000000000c1', '00000000-0000-4000-9000-0000000000d1', '00000000-0000-4000-9000-000000000002');
insert into public.club_sessions (id, club_id, date, poll_id, winning_movie_id) values
	('00000000-0000-4000-9000-0000000000e1', current_setting('t.club_r')::uuid, current_date - 99,
		'00000000-0000-4000-9000-0000000000c1', '00000000-0000-4000-9000-0000000000f1');

select is(
	(select count(*)::integer from public.session_attendance
		where session_id = '00000000-0000-4000-9000-0000000000e1' and attended and source = 'vote'),
	2,
	'a night from the old app counts the members who voted'
);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000003", "role": "authenticated"}';
select throws_ok(
	$$ insert into public.rsvps (session_id, status) values ('00000000-0000-4000-9000-0000000000e1', 'cant') $$,
	'42501', null,
	'an RSVP to a past session is rejected'
);
reset role;
select is(
	(select count(*)::integer from public.session_attendance
		where session_id = '00000000-0000-4000-9000-0000000000e1' and attended and source = 'vote'),
	2,
	'and the night''s attendance is unchanged'
);

-- A ballot for a screening that is still ahead.
set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000001", "role": "authenticated"}';
do $$
begin
	perform set_config('t.poll_r', (public.send_ballot(
		club_id => current_setting('t.club_r')::uuid,
		movie_ids => array['00000000-0000-4000-9000-0000000000f2', '00000000-0000-4000-9000-0000000000f3']::uuid[]
	)).id::text, true);
	perform set_config('t.s_r', (select id from public.club_sessions where poll_id = current_setting('t.poll_r')::uuid)::text, true);
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000003", "role": "authenticated"}';
select lives_ok(
	$$ insert into public.rsvps (session_id, status) values (current_setting('t.s_r')::uuid, 'going') $$,
	'members can still RSVP to a screening that is ahead'
);

reset role;
update public.club_sessions set date = current_date - 1, screening_at = now() - interval '1 day'
	where id = current_setting('t.s_r')::uuid;

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000003", "role": "authenticated"}';
with u as (update public.rsvps set status = 'cant' where session_id = current_setting('t.s_r')::uuid returning 1)
select is((select count(*)::integer from u), 0, 'an RSVP cannot be changed once the screening has happened');
with d as (delete from public.rsvps where session_id = current_setting('t.s_r')::uuid returning 1)
select is((select count(*)::integer from d), 0, 'or withdrawn');
select throws_ok(
	$$ insert into public.rsvps (session_id, status) values (current_setting('t.s_r')::uuid, 'cant')
		on conflict (session_id, user_id) do update set status = excluded.status $$,
	'42501', null,
	'not even through the upsert the app uses'
);
reset role;
select is(
	(select status from public.rsvps
		where session_id = current_setting('t.s_r')::uuid and user_id = '00000000-0000-4000-9000-000000000003'),
	'going',
	'the RSVP made while the screening was ahead is untouched'
);

-- S4: objects created after the migrations are closed to anon ----------------------

create function public.zz_regress_fn() returns integer language sql as 'select 1';
create table public.zz_regress_tbl (id integer);
create sequence public.zz_regress_seq;
select ok(
	not has_function_privilege('anon', 'public.zz_regress_fn()', 'execute'),
	'anon cannot execute a function created after the migrations'
);
select ok(
	not has_table_privilege('anon', 'public.zz_regress_tbl', 'select'),
	'anon cannot read a table created after the migrations'
);
select ok(
	not has_sequence_privilege('anon', 'public.zz_regress_seq', 'usage'),
	'anon cannot use a sequence created after the migrations'
);

-- S2: nobody repoints headshot_url; headshots are for clubmates --------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000002", "role": "authenticated"}';
select throws_ok(
	$$ update public.users set headshot_url = '/storage/v1/object/authenticated/headshots/regress-u3.jpg'
		where id = '00000000-0000-4000-9000-000000000002' $$,
	'42501', null,
	'users cannot repoint their headshot_url'
);

reset role;
update public.users set headshot_url = '/storage/v1/object/authenticated/headshots/regress-u2.jpg'
	where id = '00000000-0000-4000-9000-000000000002';
insert into storage.objects (bucket_id, name) values
	('headshots', 'regress-u2.jpg'),
	('headshots', 'u2.jpg'),
	('assets', 'regress-chart.png');

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000003", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = 'regress-u2.jpg'),
	1,
	'a clubmate can read a member''s headshot'
);
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = 'u2.jpg'),
	0,
	'a file no profile points at stays hidden, even if its name ends the same way'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000002", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = 'regress-u2.jpg'),
	1,
	'members can read their own headshot'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000006", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = 'regress-u2.jpg'),
	0,
	'a member of another club cannot read it'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000005", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = 'regress-u2.jpg'),
	0,
	'someone who is in no club cannot read it'
);
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'assets' and name = 'regress-chart.png'),
	0,
	'the legacy assets bucket is closed to signed-in users'
);

-- N3 and own-row writes: reviews are unique per member and URL ----------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000003", "role": "authenticated"}';
select lives_ok(
	$$ insert into public.reviews (movie_id, body, source_url)
		values ('00000000-0000-4000-9000-0000000000f1', 'squatting', 'https://letterboxd.com/u2/film/regress-one/') $$,
	'a member saves a review under someone else''s Letterboxd URL'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000002", "role": "authenticated"}';
select lives_ok(
	$$ insert into public.reviews (movie_id, body, source_url)
		values ('00000000-0000-4000-9000-0000000000f1', 'mine', 'https://letterboxd.com/u2/film/regress-one/') $$,
	'which does not stop the URL''s owner from saving their own review'
);
select throws_ok(
	$$ insert into public.reviews (movie_id, body, source_url)
		values ('00000000-0000-4000-9000-0000000000f1', 'again', 'https://letterboxd.com/u2/film/regress-one/') $$,
	'23505', null,
	'but a member has one review per URL'
);
select throws_ok(
	$$ insert into public.reviews (user_id, movie_id, body)
		values ('00000000-0000-4000-9000-000000000003', '00000000-0000-4000-9000-0000000000f2', 'forged') $$,
	'42501', null,
	'a member cannot write a review as someone else'
);
select throws_ok(
	$$ update public.reviews set user_id = '00000000-0000-4000-9000-000000000003'
		where user_id = '00000000-0000-4000-9000-000000000002' $$,
	'42501', null,
	'or hand their review to someone else'
);
select throws_ok(
	$$ insert into public.watchlist_items (user_id, movie_id)
		values ('00000000-0000-4000-9000-000000000003', '00000000-0000-4000-9000-0000000000f2') $$,
	'42501', null,
	'or fill someone else''s watchlist'
);

-- The old app's poll: free-text options, no session, no nominator, no deadline ----------

reset role;
insert into public.clubs (id, name, invite_code, created_by) values
	('00000000-0000-4000-9000-0000000000a1', 'Club L', 'REGRESSL', '00000000-0000-4000-9000-000000000001');
insert into public.club_members (club_id, user_id, role, joined_at, rotation_position) values
	('00000000-0000-4000-9000-0000000000a1', '00000000-0000-4000-9000-000000000001', 'admin', now() - interval '1 year', 1),
	('00000000-0000-4000-9000-0000000000a1', '00000000-0000-4000-9000-000000000002', 'member', now() - interval '1 year', 2),
	('00000000-0000-4000-9000-0000000000a1', '00000000-0000-4000-9000-000000000003', 'member', now() - interval '1 year', 3);
insert into public.club_sessions (club_id, date, reel_number) values
	('00000000-0000-4000-9000-0000000000a1', current_date - 20, 1),
	('00000000-0000-4000-9000-0000000000a1', current_date - 10, 2);
insert into public.polls (id, club_id, question, active, created_at) values
	('00000000-0000-4000-9000-0000000000c2', '00000000-0000-4000-9000-0000000000a1', 'Week 9?', true, now() - interval '3 days');
insert into public.poll_options (id, poll_id, text, position) values
	('00000000-0000-4000-9000-0000000000d2', '00000000-0000-4000-9000-0000000000c2', '  Stalker ', 0),
	('00000000-0000-4000-9000-0000000000d3', '00000000-0000-4000-9000-0000000000c2', 'Solaris', 1);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000002", "role": "authenticated"}';
select lives_ok(
	$$ select public.cast_vote('00000000-0000-4000-9000-0000000000c2', '00000000-0000-4000-9000-0000000000d2') $$,
	'cast_vote works on a ballot with no closes_at'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000003", "role": "authenticated"}';
do $$ begin perform public.cast_vote('00000000-0000-4000-9000-0000000000c2', '00000000-0000-4000-9000-0000000000d2'); end; $$;
select throws_ok(
	$$ select public.close_ballot('00000000-0000-4000-9000-0000000000c2') $$,
	'42501', 'Only the nominator or a club admin can close this ballot.',
	'a member cannot close a ballot that has no nominator'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000001", "role": "authenticated"}';
do $$ begin perform public.close_ballot('00000000-0000-4000-9000-0000000000c2'); end; $$;
reset role;
select ok(
	(select closed_at is not null and not active and winning_option_id = '00000000-0000-4000-9000-0000000000d2'
		from public.polls where id = '00000000-0000-4000-9000-0000000000c2'),
	'an admin closes it and the voted option wins'
);
select is(
	(select m.title from public.poll_options o join public.movies m on m.id = o.movie_id
		where o.id = '00000000-0000-4000-9000-0000000000d2'),
	'Stalker',
	'the free-text winner gets a catalog film and the option is linked to it'
);
select ok(
	(select s.reel_number = 3
		and s.winning_movie_id = o.movie_id
		and s.date = (now() at time zone 'America/New_York')::date
		from public.club_sessions s
		join public.poll_options o on o.id = '00000000-0000-4000-9000-0000000000d2'
		where s.poll_id = '00000000-0000-4000-9000-0000000000c2'),
	'a session is created for it at the next reel'
);
select is(
	(select user_id from public.notifications
		where kind = 'your_turn' and payload ->> 'previous_poll_id' = '00000000-0000-4000-9000-0000000000c2'),
	'00000000-0000-4000-9000-000000000001'::uuid,
	'the first member in rotation is told it is their turn'
);
select is(
	(select count(*)::integer from public.notifications
		where kind = 'winner' and payload ->> 'poll_id' = '00000000-0000-4000-9000-0000000000c2'),
	3,
	'every member hears about the winner'
);

-- Club T: a tie from close_due_ballots blocks the next ballot -------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000001", "role": "authenticated"}';
do $$
begin
	perform set_config('t.poll_t1', (public.send_ballot(
		club_id => current_setting('t.club_t')::uuid,
		movie_ids => array['00000000-0000-4000-9000-0000000000f1', '00000000-0000-4000-9000-0000000000f2']::uuid[]
	)).id::text, true);
	perform set_config('t.t1o1', (select id from public.poll_options where poll_id = current_setting('t.poll_t1')::uuid and position = 0)::text, true);
	perform set_config('t.t1o2', (select id from public.poll_options where poll_id = current_setting('t.poll_t1')::uuid and position = 1)::text, true);
	perform set_config('t.s_t1', (select id from public.club_sessions where poll_id = current_setting('t.poll_t1')::uuid)::text, true);
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000002", "role": "authenticated"}';
do $$ begin perform public.cast_vote(current_setting('t.poll_t1')::uuid, current_setting('t.t1o1')::uuid); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000003", "role": "authenticated"}';
do $$ begin perform public.cast_vote(current_setting('t.poll_t1')::uuid, current_setting('t.t1o2')::uuid); end; $$;

reset role;
update public.polls set created_at = now() - interval '3 days', closes_at = now() - interval '1 minute'
	where id = current_setting('t.poll_t1')::uuid;
select ok(public.close_due_ballots() >= 1, 'close_due_ballots closes the due ballot');
select ok(
	(select closed_at is not null and winning_option_id is null and not active
		from public.polls where id = current_setting('t.poll_t1')::uuid),
	'a 1-1 tie closes it without a winner'
);
select is(
	array(select user_id from public.notifications
		where kind = 'tie_break' and payload ->> 'poll_id' = current_setting('t.poll_t1')),
	array['00000000-0000-4000-9000-000000000001']::uuid[],
	'the nominator is asked to break the tie'
);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000001", "role": "authenticated"}';
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_t')::uuid,
		movie_ids => array['00000000-0000-4000-9000-0000000000f3']::uuid[]) $$,
	'P0001', 'Break the tie on the last ballot first.',
	'send_ballot is blocked until the tie is broken'
);

-- N2: an abandoned ballot from the old app cannot be "decided" later
reset role;
insert into public.polls (id, club_id, question, closed_at, active, created_at) values
	('00000000-0000-4000-9000-0000000000c4', current_setting('t.club_t')::uuid, 'Abandoned',
		now() - interval '59 days', false, now() - interval '60 days');
insert into public.poll_options (id, poll_id, text, position) values
	('00000000-0000-4000-9000-0000000000d4', '00000000-0000-4000-9000-0000000000c4', 'asdf', 0),
	('00000000-0000-4000-9000-0000000000d5', '00000000-0000-4000-9000-0000000000c4', 'qwer', 1);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000001", "role": "authenticated"}';
select throws_ok(
	$$ select public.break_tie('00000000-0000-4000-9000-0000000000c4', '00000000-0000-4000-9000-0000000000d4') $$,
	'P0001', 'Only the latest ballot can still be decided.',
	'break_tie refuses an older closed ballot with no winner'
);
select is(
	(select count(*)::integer from public.club_sessions where poll_id = '00000000-0000-4000-9000-0000000000c4'),
	0,
	'and no session is invented for it'
);
select is(
	(public.break_tie(current_setting('t.poll_t1')::uuid, current_setting('t.t1o1')::uuid)).winning_option_id,
	current_setting('t.t1o1')::uuid,
	'while the latest ballot''s tie can still be broken'
);

-- send_ballot: nominators ----------------------------------------------------------

do $$
begin
	perform set_config('t.poll_t2', (public.send_ballot(
		club_id => current_setting('t.club_t')::uuid,
		movie_ids => array['00000000-0000-4000-9000-0000000000f3']::uuid[],
		nominator_id => '00000000-0000-4000-9000-000000000003'
	)).id::text, true);
end;
$$;
select is(
	(select nominator_id from public.polls where id = current_setting('t.poll_t2')::uuid),
	'00000000-0000-4000-9000-000000000003'::uuid,
	'an admin can send a ballot on behalf of another member'
);
reset role;
select is(
	array(select user_id from public.notifications
		where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll_t2') order by user_id),
	array['00000000-0000-4000-9000-000000000002', '00000000-0000-4000-9000-000000000003', '00000000-0000-4000-9000-000000000004']::uuid[],
	'everyone but the sending admin hears about it, the nominator included'
);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000002", "role": "authenticated"}';
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_t')::uuid,
		movie_ids => array['00000000-0000-4000-9000-0000000000f1']::uuid[],
		nominator_id => '00000000-0000-4000-9000-000000000003') $$,
	'42501', 'Only a club admin can send a ballot for someone else.',
	'a member cannot pass a nominator_id for someone else'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000001", "role": "authenticated"}';
do $$ begin perform public.update_member(current_setting('t.club_t')::uuid, '00000000-0000-4000-9000-000000000004', 'member', false, null); end; $$;
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_t')::uuid,
		movie_ids => array['00000000-0000-4000-9000-0000000000f1']::uuid[],
		nominator_id => '00000000-0000-4000-9000-000000000004') $$,
	'P0001', 'The nominator has to be an active member of this club.',
	'a removed member cannot be the nominator'
);
select throws_ok(
	$$ select public.update_member(current_setting('t.club_t')::uuid, '00000000-0000-4000-9000-000000000001', 'admin', false, null) $$,
	'P0001', 'A club needs at least one admin.',
	'the last admin cannot be deactivated'
);

-- Notifications and the sleep log -----------------------------------------------------

reset role;
do $$
begin
	perform set_config('t.u2_notes', (select array_agg(id)::text from public.notifications
		where user_id = '00000000-0000-4000-9000-000000000002'), true);
end;
$$;
select ok(cardinality(current_setting('t.u2_notes')::uuid[]) >= 2, 'u2 has notifications to protect');

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000003", "role": "authenticated"}';
select is(
	public.mark_notifications_read(current_setting('t.u2_notes')::uuid[]),
	0,
	'mark_notifications_read ignores notifications that belong to someone else'
);
reset role;
select is(
	(select count(*)::integer from public.notifications
		where id = any (current_setting('t.u2_notes')::uuid[]) and read_at is not null),
	0,
	'and leaves them unread'
);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-000000000002", "role": "authenticated"}';
select lives_ok(
	$$ insert into public.sleep_log (session_id, user_id)
		values (current_setting('t.s_t1')::uuid, '00000000-0000-4000-9000-000000000003') $$,
	'a member can log a clubmate falling asleep'
);
select throws_ok(
	$$ insert into public.sleep_log (session_id, user_id)
		values (current_setting('t.s_t1')::uuid, '00000000-0000-4000-9000-000000000006') $$,
	'42501', null,
	'but not someone from another club'
);

-- Infrastructure ------------------------------------------------------------------

reset role;
select ok(
	exists (select 1 from pg_publication_tables
		where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'polls'),
	'polls are published to realtime'
);
select ok(
	exists (select 1 from pg_publication_tables
		where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'poll_votes'),
	'poll_votes are published to realtime'
);
select ok(
	exists (select 1 from cron.job
		where jobname = 'purge-cron-history' and schedule = '30 4 * * *' and command like 'delete from cron.job_run_details%'),
	'pg_cron purges its run history daily'
);
select has_table('private', 'migrated_users_legacy', 'the dropped user columns are kept for audit');
select ok(
	not has_table_privilege('anon', 'private.migrated_users_legacy', 'select')
		and not has_table_privilege('authenticated', 'private.migrated_users_legacy', 'select'),
	'and only the owner can read them'
);

select * from finish();
rollback;
