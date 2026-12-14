-- RLS and RPC behaviour for the multi-club model. Run with `supabase test db`.
-- Self-contained: builds its own users, clubs and films and rolls back.
--
-- Club A: a1 (admin), a2, a3. Club B: b1 (admin), b2. n1 belongs to no club.

begin;
create extension if not exists pgtap with schema extensions;

select plan(131);

-- Fixtures (as postgres) -------------------------------------------------------

insert into auth.users (id, email, raw_user_meta_data) values
	('00000000-0000-4000-b000-0000000000a1', 'a1@pgtap.test', '{"display_name": "A1"}'),
	('00000000-0000-4000-b000-0000000000a2', 'a2@pgtap.test', '{"display_name": "A2"}'),
	('00000000-0000-4000-b000-0000000000a3', 'a3@pgtap.test', '{"display_name": "A3"}'),
	('00000000-0000-4000-b000-0000000000b1', 'b1@pgtap.test', '{"display_name": "B1"}'),
	('00000000-0000-4000-b000-0000000000b2', 'b2@pgtap.test', '{"display_name": "B2"}'),
	('00000000-0000-4000-b000-0000000000c1', 'n1@pgtap.test', '{"display_name": "N1"}');

insert into public.movies (id, title) values
	('00000000-0000-4000-b000-0000000000f1', 'Film One'),
	('00000000-0000-4000-b000-0000000000f2', 'Film Two'),
	('00000000-0000-4000-b000-0000000000f3', 'Film Three'),
	('00000000-0000-4000-b000-0000000000f4', 'Film Four'),
	('00000000-0000-4000-b000-0000000000f5', 'Film Five');

-- Infrastructure ---------------------------------------------------------------

select is(
	(select count(*)::integer from pg_tables where schemaname = 'public' and not rowsecurity),
	0,
	'RLS is enabled on every public table'
);
select is(
	(select count(*)::integer from pg_policies where schemaname = 'public' and policyname like '%authenticated_all'),
	0,
	'legacy authenticated-all policies are gone'
);
select is(
	(select count(*)::integer from information_schema.role_table_grants where grantee = 'anon' and table_schema = 'public'),
	0,
	'anon has no privileges on public tables or views'
);
select is(
	(select count(*)::integer from pg_proc p
		where p.pronamespace = 'public'::regnamespace and has_function_privilege('anon', p.oid, 'execute')),
	0,
	'anon cannot execute any public function'
);
select ok(
	exists (select 1 from pg_publication_tables
		where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications'),
	'notifications are published to realtime'
);
select ok(
	exists (select 1 from cron.job where jobname = 'close-due-ballots' and schedule = '* * * * *'),
	'pg_cron runs close_due_ballots every minute'
);

-- Creating and joining clubs -------------------------------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000c1", "role": "authenticated"}';

select throws_ok(
	$$ select public.create_club('  ') $$,
	'P0001', 'Give the club a name.',
	'create_club needs a name'
);
select throws_ok(
	$$ select public.create_club('Club X', 'Mars/Olympus_Mons') $$,
	'P0001', 'That time zone is not recognized.',
	'create_club validates the time zone'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';

do $$
begin
	perform set_config(
		't.club_a',
		(public.create_club('Club A', 'America/New_York', 5::smallint, '20:00'::time, 'A place')).id::text,
		true
	);
	perform set_config('t.code_a', (select invite_code from public.clubs where id = current_setting('t.club_a')::uuid), true);
end;
$$;

select is(
	(select role from public.club_members
		where club_id = current_setting('t.club_a')::uuid and user_id = '00000000-0000-4000-b000-0000000000a1'),
	'admin',
	'create_club makes the creator an admin'
);
select is(
	(select rotation_position from public.club_members
		where club_id = current_setting('t.club_a')::uuid and user_id = '00000000-0000-4000-b000-0000000000a1'),
	1,
	'the creator is first in rotation'
);
select matches(current_setting('t.code_a'), '^[2-9A-HJ-NP-Z]{12}$', 'clubs get a 12-character invite code');

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a2", "role": "authenticated"}';

select is(
	(select count(*)::integer from public.club_invite_preview(current_setting('t.code_a')) where name = 'Club A' and member_count = 1 and not is_member),
	1,
	'club_invite_preview shows the club before joining'
);
select is(
	(select count(*)::integer from public.clubs where id = current_setting('t.club_a')::uuid),
	0,
	'a club is invisible before joining'
);
select lives_ok(
	$$ select public.join_club(current_setting('t.code_a')) $$,
	'join_club adds a member by invite code'
);
select lives_ok(
	$$ select public.join_club(lower(substr(current_setting('t.code_a'), 1, 4) || '-' || substr(current_setting('t.code_a'), 5))) $$,
	'join_club is idempotent and forgiving about case and dashes'
);
select is(
	(select count(*)::integer from public.club_members
		where club_id = current_setting('t.club_a')::uuid and user_id = '00000000-0000-4000-b000-0000000000a2'),
	1,
	'joining twice keeps one membership'
);
select is(
	(select rotation_position from public.club_members
		where club_id = current_setting('t.club_a')::uuid and user_id = '00000000-0000-4000-b000-0000000000a2'),
	2,
	'joining twice keeps the rotation position'
);
select throws_ok(
	$$ select public.join_club('NOPE2345') $$,
	'PT404', 'That invite code does not match a club.',
	'unknown invite codes are rejected'
);
select is(
	(select count(*)::integer from public.users where id = '00000000-0000-4000-b000-0000000000a1'),
	1,
	'members can read clubmates'' profiles'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a3", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_a')); end; $$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000b1", "role": "authenticated"}';
do $$
begin
	perform set_config('t.club_b', (public.create_club('Club B', 'America/Chicago')).id::text, true);
	perform set_config('t.code_b', (select invite_code from public.clubs where id = current_setting('t.club_b')::uuid), true);
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000b2", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_b')); end; $$;

-- Sending a ballot -----------------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';

select is(
	public.current_nominator(current_setting('t.club_a')::uuid),
	'00000000-0000-4000-b000-0000000000a1'::uuid,
	'with no ballots yet, the first in rotation nominates'
);
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_a')::uuid, movie_ids => '{}'::uuid[]) $$,
	'P0001', 'Pick between one and four films.',
	'send_ballot needs at least one film'
);
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_a')::uuid, movie_ids => array[
		'00000000-0000-4000-b000-0000000000f1', '00000000-0000-4000-b000-0000000000f2', '00000000-0000-4000-b000-0000000000f3',
		'00000000-0000-4000-b000-0000000000f4', '00000000-0000-4000-b000-0000000000f5']::uuid[]) $$,
	'P0001', 'Pick between one and four films.',
	'send_ballot takes at most four films'
);
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_a')::uuid, movie_ids => array[
		'00000000-0000-4000-b000-0000000000f1', '00000000-0000-4000-b000-0000000000f1']::uuid[]) $$,
	'P0001', 'Each film can only be on the ballot once.',
	'send_ballot rejects duplicate films'
);
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_a')::uuid, movie_ids => array[gen_random_uuid()]) $$,
	'P0001', 'One of those films could not be found.',
	'send_ballot rejects unknown films'
);
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_a')::uuid, closes_at => now(),
		movie_ids => array['00000000-0000-4000-b000-0000000000f1']::uuid[]) $$,
	'P0001', 'Voting has to close in the future.',
	'send_ballot needs closes_at in the future'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a3", "role": "authenticated"}';
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_a')::uuid,
		movie_ids => array['00000000-0000-4000-b000-0000000000f1']::uuid[]) $$,
	'42501', 'It is not your turn to nominate.',
	'a member out of turn cannot send a ballot'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000b2", "role": "authenticated"}';
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_a')::uuid,
		movie_ids => array['00000000-0000-4000-b000-0000000000f1']::uuid[]) $$,
	'42501', 'You are not a member of this club.',
	'non-members cannot send a ballot'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';
do $$
begin
	perform set_config(
		't.poll1',
		(public.send_ballot(
			club_id => current_setting('t.club_a')::uuid,
			note => 'Three for the road.',
			movie_ids => array[
				'00000000-0000-4000-b000-0000000000f1',
				'00000000-0000-4000-b000-0000000000f2',
				'00000000-0000-4000-b000-0000000000f3']::uuid[]
		)).id::text,
		true
	);
	perform set_config('t.p1o1', (select id from public.poll_options where poll_id = current_setting('t.poll1')::uuid and position = 0)::text, true);
	perform set_config('t.p1o2', (select id from public.poll_options where poll_id = current_setting('t.poll1')::uuid and position = 1)::text, true);
	perform set_config('t.p1o3', (select id from public.poll_options where poll_id = current_setting('t.poll1')::uuid and position = 2)::text, true);
	perform set_config('t.s1', (select id from public.club_sessions where poll_id = current_setting('t.poll1')::uuid)::text, true);
end;
$$;

select is(
	array(select movie_id from public.poll_options where poll_id = current_setting('t.poll1')::uuid order by position),
	array['00000000-0000-4000-b000-0000000000f1', '00000000-0000-4000-b000-0000000000f2', '00000000-0000-4000-b000-0000000000f3']::uuid[],
	'send_ballot adds one option per film in array order'
);
select is(
	(select closes_at from public.polls where id = current_setting('t.poll1')::uuid),
	now() + interval '48 hours',
	'closes_at defaults to the club voting window'
);
select ok(
	(select s.screening_at > p.closes_at
		and s.screening_at <= p.closes_at + interval '7 days'
		and to_char(s.screening_at at time zone 'America/New_York', 'D HH24:MI') = '6 20:00'
		from public.club_sessions s join public.polls p on p.id = s.poll_id
		where p.id = current_setting('t.poll1')::uuid),
	'screening_at defaults to the next club night (Friday 20:00 New York) after voting closes'
);
select is(
	(select location from public.club_sessions where id = current_setting('t.s1')::uuid),
	'A place',
	'send_ballot creates the session at the default location'
);
select is(
	(select count(*)::integer from public.notifications where kind = 'ballot_open'),
	0,
	'the nominator is not told about their own ballot'
);
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_a')::uuid,
		movie_ids => array['00000000-0000-4000-b000-0000000000f4']::uuid[]) $$,
	'P0001', 'This club already has an open ballot.',
	'only one open ballot per club'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000b1", "role": "authenticated"}';
do $$
begin
	perform set_config(
		't.poll_b',
		(public.send_ballot(club_id => current_setting('t.club_b')::uuid, movie_ids => array['00000000-0000-4000-b000-0000000000f4']::uuid[])).id::text,
		true
	);
	perform set_config('t.pbo1', (select id from public.poll_options where poll_id = current_setting('t.poll_b')::uuid)::text, true);
end;
$$;

-- Voting ------------------------------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a2", "role": "authenticated"}';

select is(
	(select count(*)::integer from public.notifications
		where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll1')),
	1,
	'members are told the ballot is open'
);
select lives_ok(
	$$ select public.cast_vote(current_setting('t.poll1')::uuid, current_setting('t.p1o2')::uuid) $$,
	'members can vote'
);
select lives_ok(
	$$ select public.cast_vote(current_setting('t.poll1')::uuid, current_setting('t.p1o1')::uuid) $$,
	'members can change their vote'
);
select is(
	array(select poll_option_id from public.poll_votes
		where poll_id = current_setting('t.poll1')::uuid and user_id = '00000000-0000-4000-b000-0000000000a2'),
	array[current_setting('t.p1o1')::uuid],
	'a changed vote replaces the old one'
);
select throws_ok(
	$$ select public.cast_vote(current_setting('t.poll1')::uuid, current_setting('t.pbo1')::uuid) $$,
	'P0001', 'That film is not on this ballot.',
	'cast_vote rejects options from another ballot'
);
select throws_ok(
	$$ insert into public.poll_votes (poll_id, poll_option_id, user_id)
		values (current_setting('t.poll1')::uuid, current_setting('t.p1o3')::uuid, '00000000-0000-4000-b000-0000000000a3') $$,
	'42501', null,
	'votes cannot be written directly'
);
select throws_ok(
	$$ insert into public.polls (club_id, question) values (current_setting('t.club_a')::uuid, 'Sneaky?') $$,
	'42501', null,
	'polls cannot be written directly'
);
select throws_ok(
	$$ insert into public.notifications (user_id, kind) values ('00000000-0000-4000-b000-0000000000a2', 'winner') $$,
	'42501', null,
	'notifications cannot be written directly'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a3", "role": "authenticated"}';
do $$ begin perform public.cast_vote(current_setting('t.poll1')::uuid, current_setting('t.p1o2')::uuid); end; $$;

-- Cross-club isolation ------------------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000b2", "role": "authenticated"}';

select is(
	(select count(*)::integer from public.polls where club_id = current_setting('t.club_b')::uuid),
	1,
	'members read their own club''s polls'
);
select is((select count(*)::integer from public.clubs where id = current_setting('t.club_a')::uuid), 0, 'another club''s row is hidden');
select is((select count(*)::integer from public.polls where club_id = current_setting('t.club_a')::uuid), 0, 'another club''s polls are hidden');
select is((select count(*)::integer from public.poll_options where poll_id = current_setting('t.poll1')::uuid), 0, 'another club''s ballot options are hidden');
select is((select count(*)::integer from public.poll_votes where poll_id = current_setting('t.poll1')::uuid), 0, 'another club''s votes are hidden');
select is((select count(*)::integer from public.vote_counts_by_option where poll_id = current_setting('t.poll1')::uuid), 0, 'another club''s vote counts are hidden');
select is((select count(*)::integer from public.club_members where club_id = current_setting('t.club_a')::uuid), 0, 'another club''s members are hidden');
select is((select count(*)::integer from public.club_sessions where club_id = current_setting('t.club_a')::uuid), 0, 'another club''s sessions are hidden');
select is((select count(*)::integer from public.session_attendance where club_id = current_setting('t.club_a')::uuid), 0, 'another club''s attendance is hidden');
select is(
	(select count(*)::integer from public.users where id in (
		'00000000-0000-4000-b000-0000000000a1', '00000000-0000-4000-b000-0000000000a2', '00000000-0000-4000-b000-0000000000a3')),
	0,
	'profiles of people you share no club with are hidden'
);
select is(
	(select count(*)::integer from public.notifications where payload ->> 'poll_id' = current_setting('t.poll1')),
	0,
	'other people''s notifications are hidden'
);

select throws_ok($$ select public.current_nominator(current_setting('t.club_a')::uuid) $$,
	'42501', 'You are not a member of this club.', 'non-members cannot call current_nominator');
select throws_ok($$ select public.ballot_defaults(current_setting('t.club_a')::uuid) $$,
	'42501', 'You are not a member of this club.', 'non-members cannot call ballot_defaults');
select throws_ok($$ select public.cast_vote(current_setting('t.poll1')::uuid, current_setting('t.p1o1')::uuid) $$,
	'42501', 'You are not a member of this club.', 'non-members cannot vote');
select throws_ok($$ select public.close_ballot(current_setting('t.poll1')::uuid) $$,
	'42501', 'You are not a member of this club.', 'non-members cannot close a ballot');
select throws_ok($$ select public.break_tie(current_setting('t.poll1')::uuid, current_setting('t.p1o1')::uuid) $$,
	'42501', 'You are not a member of this club.', 'non-members cannot break a tie');
select throws_ok($$ select public.regenerate_invite_code(current_setting('t.club_a')::uuid) $$,
	'42501', 'You are not a member of this club.', 'non-members cannot rotate the invite code');
select throws_ok($$ select public.shuffle_rotation(current_setting('t.club_a')::uuid) $$,
	'42501', 'You are not a member of this club.', 'non-members cannot shuffle the rotation');

-- Admin-only and nominator-only actions ---------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a2", "role": "authenticated"}';

select throws_ok($$ select public.shuffle_rotation(current_setting('t.club_a')::uuid) $$,
	'42501', 'Only a club admin can do that.', 'members cannot shuffle the rotation');
select throws_ok(
	$$ select public.set_rotation(current_setting('t.club_a')::uuid, array[
		'00000000-0000-4000-b000-0000000000a2', '00000000-0000-4000-b000-0000000000a1', '00000000-0000-4000-b000-0000000000a3']::uuid[]) $$,
	'42501', 'Only a club admin can do that.', 'members cannot reorder the rotation');
select throws_ok($$ select public.regenerate_invite_code(current_setting('t.club_a')::uuid) $$,
	'42501', 'Only a club admin can do that.', 'members cannot rotate the invite code');
select throws_ok(
	$$ select public.update_member(current_setting('t.club_a')::uuid, '00000000-0000-4000-b000-0000000000a2', 'admin', true, null) $$,
	'42501', 'Only a club admin can do that.', 'members cannot promote themselves');
select throws_ok(
	$$ select public.update_club(current_setting('t.club_a')::uuid, 'Mine now', 'America/New_York', null, null, null, 48) $$,
	'42501', 'Only a club admin can do that.', 'members cannot change club settings');
select throws_ok($$ select public.close_ballot(current_setting('t.poll1')::uuid) $$,
	'42501', 'Only the nominator or a club admin can close this ballot.', 'members cannot close someone else''s ballot');

-- Closing with a tie, breaking it ------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';

select throws_ok($$ select public.break_tie(current_setting('t.poll1')::uuid, current_setting('t.p1o1')::uuid) $$,
	'P0001', 'Close the ballot before breaking a tie.', 'ties are broken only after close');

do $$ begin perform public.close_ballot(current_setting('t.poll1')::uuid); end; $$;

select ok(
	(select closed_at is not null and winning_option_id is null and not active from public.polls where id = current_setting('t.poll1')::uuid),
	'a 1-1 tie closes the ballot without a winner'
);
select is(
	(select count(*)::integer from public.notifications where kind = 'tie_break' and payload ->> 'poll_id' = current_setting('t.poll1')),
	1,
	'the nominator/admin is asked to break the tie'
);
select lives_ok($$ select public.close_ballot(current_setting('t.poll1')::uuid) $$, 'closing twice is allowed');
select is(
	(select count(*)::integer from public.notifications where kind = 'tie_break' and payload ->> 'poll_id' = current_setting('t.poll1')),
	1,
	'closing twice does not notify again'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a2", "role": "authenticated"}';

select is(
	(select count(*)::integer from public.notifications where kind = 'tie_break'),
	0,
	'members who are not nominator/admin get no tie_break notice'
);
select throws_ok($$ select public.cast_vote(current_setting('t.poll1')::uuid, current_setting('t.p1o2')::uuid) $$,
	'P0001', 'Voting is closed for this ballot.', 'cast_vote is rejected after close');
select throws_ok($$ select public.break_tie(current_setting('t.poll1')::uuid, current_setting('t.p1o1')::uuid) $$,
	'42501', 'Only the nominator or a club admin can break the tie.', 'members cannot break a tie');

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';

select throws_ok($$ select public.break_tie(current_setting('t.poll1')::uuid, current_setting('t.p1o3')::uuid) $$,
	'P0001', 'Pick one of the tied films.', 'break_tie only accepts a tied option');
select lives_ok($$ select public.break_tie(current_setting('t.poll1')::uuid, current_setting('t.p1o1')::uuid) $$,
	'the nominator breaks the tie');
select is(
	(select winning_option_id from public.polls where id = current_setting('t.poll1')::uuid),
	current_setting('t.p1o1')::uuid,
	'break_tie records the winner'
);
select is(
	(select winning_movie_id from public.club_sessions where id = current_setting('t.s1')::uuid),
	'00000000-0000-4000-b000-0000000000f1'::uuid,
	'the session gets the winning film'
);
select throws_ok($$ select public.break_tie(current_setting('t.poll1')::uuid, current_setting('t.p1o2')::uuid) $$,
	'P0001', 'This ballot already has a winner.', 'a decided ballot cannot be re-broken');
select is(
	public.current_nominator(current_setting('t.club_a')::uuid),
	'00000000-0000-4000-b000-0000000000a2'::uuid,
	'rotation moves to the next member'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a2", "role": "authenticated"}';

select is(
	(select count(*)::integer from public.notifications where kind = 'winner' and (payload ->> 'tie_broken')::boolean),
	1,
	'members hear about the winner'
);
select is(
	(select count(*)::integer from public.notifications where kind = 'your_turn'),
	1,
	'the next nominator hears it is their turn'
);

-- Rotation ----------------------------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';

select is(
	(select array_agg(rotation_position order by rotation_position)
		from public.shuffle_rotation(current_setting('t.club_a')::uuid)),
	array[1, 2, 3],
	'shuffle_rotation renumbers members 1..n'
);
select throws_ok(
	$$ select public.set_rotation(current_setting('t.club_a')::uuid, array[
		'00000000-0000-4000-b000-0000000000a3', '00000000-0000-4000-b000-0000000000a1']::uuid[]) $$,
	'P0001', 'List every active member in the new order.', 'set_rotation needs every active member'
);
select throws_ok(
	$$ select public.set_rotation(current_setting('t.club_a')::uuid, array[
		'00000000-0000-4000-b000-0000000000a3', '00000000-0000-4000-b000-0000000000a1',
		'00000000-0000-4000-b000-0000000000a2', '00000000-0000-4000-b000-0000000000b2']::uuid[]) $$,
	'P0001', 'Everyone in the rotation has to be a member of this club.', 'set_rotation rejects non-members'
);
select is(
	array(select user_id from public.set_rotation(current_setting('t.club_a')::uuid, array[
		'00000000-0000-4000-b000-0000000000a3', '00000000-0000-4000-b000-0000000000a1', '00000000-0000-4000-b000-0000000000a2']::uuid[])),
	array['00000000-0000-4000-b000-0000000000a3', '00000000-0000-4000-b000-0000000000a1', '00000000-0000-4000-b000-0000000000a2']::uuid[],
	'set_rotation stores the given order'
);
select is(
	public.current_nominator(current_setting('t.club_a')::uuid),
	'00000000-0000-4000-b000-0000000000a2'::uuid,
	'the next nominator follows the last nominator in the new order'
);

-- Deadlines: reminders and auto-close ---------------------------------------------

reset role;
-- Make poll 1 clearly older than the next ballot (one transaction = one now()).
update public.polls set created_at = now() - interval '7 days' where id = current_setting('t.poll1')::uuid;

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a2", "role": "authenticated"}';
do $$
begin
	perform set_config(
		't.poll2',
		(public.send_ballot(
			club_id => current_setting('t.club_a')::uuid,
			closes_at => now() + interval '2 hours',
			location => 'Back room',
			movie_ids => array['00000000-0000-4000-b000-0000000000f4', '00000000-0000-4000-b000-0000000000f5']::uuid[]
		)).id::text,
		true
	);
	perform set_config('t.p2o1', (select id from public.poll_options where poll_id = current_setting('t.poll2')::uuid and position = 0)::text, true);
	perform set_config('t.s2', (select id from public.club_sessions where poll_id = current_setting('t.poll2')::uuid)::text, true);
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a3", "role": "authenticated"}';
do $$ begin perform public.cast_vote(current_setting('t.poll2')::uuid, current_setting('t.p2o1')::uuid); end; $$;

reset role;

select is(
	(select count(*)::integer from public.notifications where kind = 'ballot_closing' and payload ->> 'poll_id' = current_setting('t.poll2')),
	0,
	'no closing reminder before it is due'
);

-- Pretend the ballot opened 3 hours ago and closes in 30 minutes.
update public.polls
set created_at = now() - interval '3 hours', closes_at = now() + interval '30 minutes'
where id = current_setting('t.poll2')::uuid;

do $$ begin perform public.close_due_ballots(); end; $$;

select is(
	array(select user_id from public.notifications
		where kind = 'ballot_closing' and payload ->> 'poll_id' = current_setting('t.poll2') order by user_id),
	array['00000000-0000-4000-b000-0000000000a1', '00000000-0000-4000-b000-0000000000a2']::uuid[],
	'the closing reminder goes to members who have not voted'
);
do $$ begin perform public.close_due_ballots(); end; $$;
select is(
	(select count(*)::integer from public.notifications where kind = 'ballot_closing' and payload ->> 'poll_id' = current_setting('t.poll2')),
	2,
	'the closing reminder is sent once'
);
select ok(
	(select closed_at is null from public.polls where id = current_setting('t.poll2')::uuid),
	'a ballot stays open until closes_at'
);

update public.polls set closes_at = now() - interval '1 minute' where id = current_setting('t.poll2')::uuid;

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';
select throws_ok($$ select public.cast_vote(current_setting('t.poll2')::uuid, current_setting('t.p2o1')::uuid) $$,
	'P0001', 'Voting is closed for this ballot.', 'cast_vote is rejected after closes_at');
select throws_ok($$ select public.close_due_ballots() $$,
	'42501', null, 'members cannot run close_due_ballots');

reset role;
select ok(public.close_due_ballots() >= 1, 'close_due_ballots closes due ballots');
select ok(
	(select closed_at is not null and winning_option_id = current_setting('t.p2o1')::uuid
		from public.polls where id = current_setting('t.poll2')::uuid),
	'a clear winner is recorded at close'
);
select is(
	(select user_id from public.notifications
		where kind = 'your_turn' and payload ->> 'previous_poll_id' = current_setting('t.poll2')),
	'00000000-0000-4000-b000-0000000000a3'::uuid,
	'rotation wraps around to the first member'
);

-- The screening is now decided: one RSVP reminder the day before.
update public.club_sessions set screening_at = now() + interval '12 hours' where id = current_setting('t.s2')::uuid;
do $$ begin perform public.close_due_ballots(); perform public.close_due_ballots(); end; $$;
select is(
	(select count(*)::integer from public.notifications
		where kind = 'rsvp_reminder' and payload ->> 'session_id' = current_setting('t.s2')),
	3,
	'members without an RSVP get one reminder the day before a decided screening'
);

-- RSVPs, attendance, sleep log -------------------------------------------------

-- RSVPs are only open until the screening, so they go in while both sessions
-- are still ahead.
set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a2", "role": "authenticated"}';

select lives_ok(
	$$ insert into public.rsvps (session_id, status) values (current_setting('t.s2')::uuid, 'going') $$,
	'members RSVP for themselves'
);
select lives_ok(
	$$ update public.rsvps set status = 'maybe' where session_id = current_setting('t.s2')::uuid $$,
	'members change their RSVP'
);
select throws_ok(
	$$ insert into public.rsvps (session_id, user_id, status)
		values (current_setting('t.s2')::uuid, '00000000-0000-4000-b000-0000000000a3', 'cant') $$,
	'42501', null,
	'members cannot RSVP for someone else'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';
do $$ begin insert into public.rsvps (session_id, status) values (current_setting('t.s2')::uuid, 'going'); end; $$;

reset role;
-- Backdate memberships and both screenings so they count for attendance.
update public.club_members set joined_at = now() - interval '30 days' where club_id = current_setting('t.club_a')::uuid;
update public.club_sessions set date = current_date - 8, screening_at = now() - interval '8 days'
	where id = current_setting('t.s1')::uuid;
update public.club_sessions set date = current_date - 1, screening_at = now() - interval '1 day'
	where id = current_setting('t.s2')::uuid;

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a2", "role": "authenticated"}';
select lives_ok(
	$$ insert into public.sleep_log (session_id, user_id) values (current_setting('t.s2')::uuid, '00000000-0000-4000-b000-0000000000a3') $$,
	'any member can log someone falling asleep'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';

select is(
	array(select row(user_id, attended)::text from public.session_attendance
		where session_id = current_setting('t.s1')::uuid order by user_id),
	array['(00000000-0000-4000-b000-0000000000a1,f)', '(00000000-0000-4000-b000-0000000000a2,t)', '(00000000-0000-4000-b000-0000000000a3,t)'],
	'without RSVPs, attendance falls back to who voted'
);
select is(
	array(select row(user_id, attended)::text from public.session_attendance
		where session_id = current_setting('t.s2')::uuid order by user_id),
	array['(00000000-0000-4000-b000-0000000000a1,t)', '(00000000-0000-4000-b000-0000000000a2,f)', '(00000000-0000-4000-b000-0000000000a3,f)'],
	'with RSVPs, attendance is RSVP going'
);
with d as (delete from public.sleep_log where session_id = current_setting('t.s2')::uuid returning 1)
select is((select count(*)::integer from d), 0, 'a bystander cannot delete a sleep log entry');

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000b2", "role": "authenticated"}';
select throws_ok(
	$$ insert into public.sleep_log (session_id, user_id) values (current_setting('t.s2')::uuid, '00000000-0000-4000-b000-0000000000a3') $$,
	'42501', null,
	'non-members cannot log sleepers in another club'
);
select throws_ok(
	$$ insert into public.rsvps (session_id, status) values (current_setting('t.s2')::uuid, 'going') $$,
	'42501', null,
	'non-members cannot RSVP in another club'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a3", "role": "authenticated"}';
with d as (delete from public.sleep_log where session_id = current_setting('t.s2')::uuid returning 1)
select is((select count(*)::integer from d), 1, 'the sleeper can delete the entry');

-- Profiles and notifications ----------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a2", "role": "authenticated"}';

select lives_ok(
	$$ update public.users set display_name = 'Second', letterboxd_username = 'second_a' where id = '00000000-0000-4000-b000-0000000000a2' $$,
	'users edit their own name and Letterboxd username'
);
with u as (update public.users set display_name = 'Hacked' where id = '00000000-0000-4000-b000-0000000000a3' returning 1)
select is((select count(*)::integer from u), 0, 'users cannot edit someone else''s profile');
select throws_ok(
	$$ update public.users set created_at = now() where id = '00000000-0000-4000-b000-0000000000a2' $$,
	'42501', null,
	'users cannot edit other profile columns'
);
select throws_ok(
	$$ update public.notifications set kind = 'winner' $$,
	'42501', null,
	'notifications only allow read_at updates'
);
select ok(public.mark_notifications_read(null) > 0, 'mark_notifications_read(null) marks everything read');
select is(
	(select count(*)::integer from public.notifications where read_at is null),
	0,
	'no unread notifications remain'
);

-- Membership admin --------------------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';

select throws_ok(
	$$ select public.update_member(current_setting('t.club_a')::uuid, '00000000-0000-4000-b000-0000000000a1', 'member', true, null) $$,
	'P0001', 'A club needs at least one admin.',
	'the last admin cannot step down'
);
select is(
	(public.update_member(current_setting('t.club_a')::uuid, '00000000-0000-4000-b000-0000000000a2', 'admin', true, 'Co-host')).role,
	'admin',
	'admins can promote members'
);
select isnt(
	public.regenerate_invite_code(current_setting('t.club_a')::uuid),
	current_setting('t.code_a'),
	'regenerate_invite_code issues a new code'
);
select is(
	(public.update_club(current_setting('t.club_a')::uuid, ' Club A+ ', 'America/Los_Angeles', 6::smallint, '19:30'::time, '', 72)).name,
	'Club A+',
	'admins update club settings'
);
select throws_ok(
	$$ select public.update_club(current_setting('t.club_a')::uuid, 'Club A', 'America/New_York', null, null, null, 0) $$,
	'P0001', 'Voting has to last between 1 hour and 14 days.',
	'update_club validates the voting window'
);
select lives_ok(
	$$ select public.update_member(current_setting('t.club_a')::uuid, '00000000-0000-4000-b000-0000000000a3', 'member', false, null) $$,
	'admins can remove a member'
);
do $$ begin perform set_config('t.code_a2', (select invite_code from public.clubs where id = current_setting('t.club_a')::uuid), true); end; $$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a3", "role": "authenticated"}';
select is(
	(select count(*)::integer from public.polls where club_id = current_setting('t.club_a')::uuid),
	0,
	'removed members lose access to the club'
);
select throws_ok(
	$$ select public.join_club(current_setting('t.code_a2')) $$,
	'42501', 'An admin removed you from this club. Ask them to add you back.',
	'a removed member cannot rejoin with the current code'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a1", "role": "authenticated"}';
select lives_ok(
	$$ select public.update_member(current_setting('t.club_a')::uuid, '00000000-0000-4000-b000-0000000000a3', 'member', true, null) $$,
	'an admin can add a removed member back'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000a3", "role": "authenticated"}';
select is(
	(select count(*)::integer from public.polls where club_id = current_setting('t.club_a')::uuid),
	2,
	'being added back restores access'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-b000-0000000000c1", "role": "authenticated"}';
select throws_ok(
	$$ select public.join_club(current_setting('t.code_a')) $$,
	'PT404', 'That invite code does not match a club.',
	'the old invite code stops working'
);

-- anon reads nothing ------------------------------------------------------------

set local role anon;
set local request.jwt.claims to '{"role": "anon"}';

select throws_ok($$ select 1 from public.clubs $$, '42501', null, 'anon cannot read clubs');
select throws_ok($$ select 1 from public.club_members $$, '42501', null, 'anon cannot read members');
select throws_ok($$ select 1 from public.users $$, '42501', null, 'anon cannot read profiles');
select throws_ok($$ select 1 from public.polls $$, '42501', null, 'anon cannot read polls');
select throws_ok($$ select 1 from public.poll_votes $$, '42501', null, 'anon cannot read votes');
select throws_ok($$ select 1 from public.movies $$, '42501', null, 'anon cannot read movies');
select throws_ok($$ select 1 from public.session_attendance $$, '42501', null, 'anon cannot read attendance');
select throws_ok($$ select public.join_club('ANYTHING') $$, '42501', null, 'anon cannot call RPCs');

reset role;

select * from finish();
rollback;
