-- Whose ballot it is when an admin sends. Run with `supabase test db`.
-- Self-contained: builds its own users, clubs and films and rolls back.
--
-- A member sends their own ballot, and only on their turn. An admin out of turn
-- who names nobody sends the current nominator's ballot, so the rotation moves
-- on to the member after that nominator, not after the admin. An explicit
-- nominator_id still wins for an admin and is refused for anyone else. With
-- nobody in the rotation the sending admin is the nominator.
-- Whoever sends is not sent a ballot_open notification. When an admin sent
-- someone else's ballot, that nominator gets one that says who sent it.
--
-- Club M, rotation m1, m2, m3, m4: m1 and m4 are admins.
-- Club Z: z1 and z2 are admins; neither is in the rotation.

begin;
create extension if not exists pgtap with schema extensions;

select plan(19);

-- Fixtures (as postgres) -------------------------------------------------------

insert into auth.users (id, email, raw_user_meta_data) values
	('00000000-0000-4000-7000-000000000001', 'm1@nominator.test', '{"display_name": "M1"}'),
	('00000000-0000-4000-7000-000000000002', 'm2@nominator.test', '{"display_name": "M2"}'),
	('00000000-0000-4000-7000-000000000003', 'm3@nominator.test', '{"display_name": "M3"}'),
	('00000000-0000-4000-7000-000000000004', 'm4@nominator.test', '{"display_name": "M4"}'),
	('00000000-0000-4000-7000-000000000005', 'z1@nominator.test', '{"display_name": "Z1"}'),
	('00000000-0000-4000-7000-000000000006', 'z2@nominator.test', '{"display_name": "Z2"}');

insert into public.movies (id, title) values
	('00000000-0000-4000-7000-0000000000f1', 'Nominator One'),
	('00000000-0000-4000-7000-0000000000f2', 'Nominator Two'),
	('00000000-0000-4000-7000-0000000000f3', 'Nominator Three');

set local role authenticated;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000001", "role": "authenticated"}';
do $$
begin
	perform set_config('t.club_m', (public.create_club('Club M')).id::text, true);
	perform set_config('t.code_m', (select invite_code from public.clubs where id = current_setting('t.club_m')::uuid), true);
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000002", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_m')); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000003", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_m')); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000004", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_m')); end; $$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000001", "role": "authenticated"}';
do $$
begin
	perform public.update_member(current_setting('t.club_m')::uuid, '00000000-0000-4000-7000-000000000004', 'admin', true, null);
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000005", "role": "authenticated"}';
do $$
begin
	perform set_config('t.club_z', (public.create_club('Club Z')).id::text, true);
	perform set_config('t.code_z', (select invite_code from public.clubs where id = current_setting('t.club_z')::uuid), true);
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000006", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code_z')); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000005", "role": "authenticated"}';
do $$
begin
	perform public.update_member(current_setting('t.club_z')::uuid, '00000000-0000-4000-7000-000000000006', 'admin', true, null);
end;
$$;

reset role;
update public.club_members set rotation_position = null where club_id = current_setting('t.club_z')::uuid;

-- Club M: an admin on their own turn sends their own ballot -------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000001", "role": "authenticated"}';
do $$
begin
	perform set_config('t.poll_a', (public.send_ballot(
		club_id => current_setting('t.club_m')::uuid,
		movie_ids => array['00000000-0000-4000-7000-0000000000f1']::uuid[]
	)).id::text, true);
	perform public.close_ballot(current_setting('t.poll_a')::uuid);
end;
$$;
select is(
	(select nominator_id from public.polls where id = current_setting('t.poll_a')::uuid),
	'00000000-0000-4000-7000-000000000001'::uuid,
	'an admin on their own turn sends their own ballot'
);

reset role;
select is(
	array(select user_id from public.notifications
		where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll_a') order by user_id),
	array['00000000-0000-4000-7000-000000000002', '00000000-0000-4000-7000-000000000003', '00000000-0000-4000-7000-000000000004']::uuid[],
	'a nominator who sends their own ballot is the only one not told about it'
);
select is(
	(select count(*)::integer from public.notifications
		where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll_a') and payload ->> 'sent_by_name' is not null),
	0,
	'and nobody is told who sent it'
);

-- One transaction is one now(): put the first ballot clearly before the next ones.
update public.polls set created_at = now() - interval '10 days' where id = current_setting('t.poll_a')::uuid;

-- Club M: out of turn ---------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000003", "role": "authenticated"}';
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_m')::uuid,
		movie_ids => array['00000000-0000-4000-7000-0000000000f2']::uuid[]) $$,
	'42501', 'It is not your turn to nominate.',
	'a member out of turn cannot send a ballot'
);
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club_m')::uuid,
		movie_ids => array['00000000-0000-4000-7000-0000000000f2']::uuid[],
		nominator_id => '00000000-0000-4000-7000-000000000001') $$,
	'42501', 'Only a club admin can send a ballot for someone else.',
	'and cannot name another nominator'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000004", "role": "authenticated"}';
select is(
	public.current_nominator(current_setting('t.club_m')::uuid),
	'00000000-0000-4000-7000-000000000002'::uuid,
	'it is m2''s turn, and m4 is an admin'
);
do $$
begin
	perform set_config('t.poll_b', (public.send_ballot(
		club_id => current_setting('t.club_m')::uuid,
		movie_ids => array['00000000-0000-4000-7000-0000000000f2']::uuid[]
	)).id::text, true);
end;
$$;
select is(
	(select nominator_id from public.polls where id = current_setting('t.poll_b')::uuid),
	'00000000-0000-4000-7000-000000000002'::uuid,
	'an admin out of turn sends the current nominator''s ballot'
);

reset role;
select is(
	array(select user_id from public.notifications
		where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll_b') order by user_id),
	array['00000000-0000-4000-7000-000000000001', '00000000-0000-4000-7000-000000000002', '00000000-0000-4000-7000-000000000003']::uuid[],
	'everyone but the sending admin hears about it, the nominator included'
);
select is(
	(select array_agg(distinct (payload ->> 'nominator_id') || ' ' || (payload ->> 'nominator_name'))
		from public.notifications where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll_b')),
	array['00000000-0000-4000-7000-000000000002 M2'],
	'the notification names the nominator, not the admin who sent it'
);
select is(
	array(select user_id from public.notifications
		where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll_b') and payload ->> 'sent_by_name' is not null),
	array['00000000-0000-4000-7000-000000000002']::uuid[],
	'only the nominator is told who sent it'
);
select is(
	(select payload ->> 'sent_by_name' from public.notifications
		where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll_b')
			and user_id = '00000000-0000-4000-7000-000000000002'),
	'M4',
	'by the admin''s display name'
);

-- The rotation carries on after the nominator ---------------------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000004", "role": "authenticated"}';
do $$ begin perform public.close_ballot(current_setting('t.poll_b')::uuid); end; $$;
select is(
	public.current_nominator(current_setting('t.club_m')::uuid),
	'00000000-0000-4000-7000-000000000003'::uuid,
	'the rotation moves on to the member after the nominator, not after the admin'
);

reset role;
select is(
	(select user_id from public.notifications
		where kind = 'your_turn' and payload ->> 'previous_poll_id' = current_setting('t.poll_b')),
	'00000000-0000-4000-7000-000000000003'::uuid,
	'who is told it is their turn'
);
update public.polls set created_at = now() - interval '5 days' where id = current_setting('t.poll_b')::uuid;

-- An admin can still name the nominator ---------------------------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000004", "role": "authenticated"}';
do $$
begin
	perform set_config('t.poll_c', (public.send_ballot(
		club_id => current_setting('t.club_m')::uuid,
		movie_ids => array['00000000-0000-4000-7000-0000000000f3']::uuid[],
		nominator_id => '00000000-0000-4000-7000-000000000001'
	)).id::text, true);
end;
$$;
select is(
	(select nominator_id from public.polls where id = current_setting('t.poll_c')::uuid),
	'00000000-0000-4000-7000-000000000001'::uuid,
	'an admin can still name the nominator, even out of turn'
);
select is(
	public.current_nominator(current_setting('t.club_m')::uuid),
	'00000000-0000-4000-7000-000000000002'::uuid,
	'and the rotation follows the member they named'
);

reset role;
select is(
	array(select user_id from public.notifications
		where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll_c') order by user_id),
	array['00000000-0000-4000-7000-000000000001', '00000000-0000-4000-7000-000000000002', '00000000-0000-4000-7000-000000000003']::uuid[],
	'a nominator the admin named hears about it too, and the admin does not'
);
select is(
	array(select user_id from public.notifications
		where kind = 'ballot_open' and payload ->> 'poll_id' = current_setting('t.poll_c') and payload ->> 'sent_by_name' is not null),
	array['00000000-0000-4000-7000-000000000001']::uuid[],
	'and is the one told who sent it'
);
set local role authenticated;

-- Club Z: nobody in the rotation ------------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-7000-000000000006", "role": "authenticated"}';
select is(
	public.current_nominator(current_setting('t.club_z')::uuid),
	null::uuid,
	'with nobody in the rotation there is no current nominator'
);
do $$
begin
	perform set_config('t.poll_z', (public.send_ballot(
		club_id => current_setting('t.club_z')::uuid,
		movie_ids => array['00000000-0000-4000-7000-0000000000f1']::uuid[]
	)).id::text, true);
end;
$$;
select is(
	(select nominator_id from public.polls where id = current_setting('t.poll_z')::uuid),
	'00000000-0000-4000-7000-000000000006'::uuid,
	'so the sending admin is the nominator'
);

reset role;
select * from finish();
rollback;
