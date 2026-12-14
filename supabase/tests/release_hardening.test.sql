-- Release hardening (20261211000000_release_hardening.sql). Run with `supabase test db`.
-- Self-contained: builds its own users, club and films and rolls back.
--
-- h1 is the admin of the Hardening Club, h2 and h3 are members; s1 and s2 only
-- sign up.

begin;
create extension if not exists pgtap with schema extensions;

select plan(48);

-- Fixtures (as postgres) -------------------------------------------------------

insert into auth.users (id, email, raw_user_meta_data) values
	('00000000-0000-4000-8000-000000000001', 'h1@hardening.test', '{"display_name": "H1"}'),
	('00000000-0000-4000-8000-000000000002', 'h2@hardening.test', '{"display_name": "H2"}'),
	('00000000-0000-4000-8000-000000000003', 'h3@hardening.test', '{"display_name": "H3"}');

insert into public.movies (id, title) values
	('00000000-0000-4000-8000-0000000000f1', 'Hardening One'),
	('00000000-0000-4000-8000-0000000000f2', 'Hardening Two');

-- [8] Invite codes ----------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
do $$
begin
	perform set_config('t.club', (public.create_club('Hardening Club', 'America/New_York', 5::smallint, '20:00'::time, 'The den')).id::text, true);
end;
$$;

select matches(
	(select invite_code from public.clubs where id = current_setting('t.club')::uuid),
	'^[2-9A-HJ-NP-Z]{12}$',
	'a new club gets a 12-character code from the unambiguous alphabet'
);
select matches(
	public.regenerate_invite_code(current_setting('t.club')::uuid),
	'^[2-9A-HJ-NP-Z]{12}$',
	'a regenerated code has 12 characters too'
);

reset role;
select ok(
	(with codes as materialized (
		select private.generate_invite_code() as code from generate_series(1, 500)
	)
	select count(distinct code) = 500
		and bool_and(code ~ '^[2-9A-HJ-NP-Z]{12}$')
		and (select min(symbols) from (
			select count(distinct substr(c.code, i, 1)) as symbols
			from codes c cross join generate_series(1, 12) as i
			group by i
		) per_position) > 16
	from codes),
	'codes are unique and no position is stuck on the UUID version bits'
);

-- A code issued before this release.
update public.clubs set invite_code = 'LEGACY23' where id = current_setting('t.club')::uuid;

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
select is(
	(public.join_club('legacy-23')).id,
	current_setting('t.club')::uuid,
	'an existing 8-character code still joins'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
do $$ begin perform public.join_club('LEGACY23'); end; $$;

-- [1] Removed members stay out -----------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
select lives_ok(
	$$ select public.update_member(current_setting('t.club')::uuid, '00000000-0000-4000-8000-000000000002', 'member', false, null) $$,
	'an admin removes a member'
);
reset role;
select ok(
	(select not active and removed_at is not null from public.club_members
		where club_id = current_setting('t.club')::uuid and user_id = '00000000-0000-4000-8000-000000000002'),
	'the removal is recorded in removed_at'
);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
select throws_ok(
	$$ select public.join_club('LEGACY23') $$,
	'42501', 'An admin removed you from this club. Ask them to add you back.',
	'a removed member cannot rejoin with the invite code'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
do $$ begin perform set_config('t.code', public.regenerate_invite_code(current_setting('t.club')::uuid), true); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
select throws_ok(
	$$ select public.join_club(current_setting('t.code')) $$,
	'42501', 'An admin removed you from this club. Ask them to add you back.',
	'not even with a new code'
);
select is(public.is_club_member(current_setting('t.club')::uuid), false, 'and stays out of the club');

reset role;
select throws_ok(
	$$ update public.club_members set active = true
		where club_id = current_setting('t.club')::uuid and user_id = '00000000-0000-4000-8000-000000000002' $$,
	'23514', null,
	'a removed membership cannot be reactivated while removed_at is set'
);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
select is(
	(select row(active, removed_at is null, role)::text
		from public.update_member(current_setting('t.club')::uuid, '00000000-0000-4000-8000-000000000002', 'member', true, null)),
	'(t,t,member)',
	'an admin adds the member back, which clears removed_at'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
select is(public.is_club_member(current_setting('t.club')::uuid), true, 'the member is back in the club');

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
select throws_ok(
	$$ select public.update_member(current_setting('t.club')::uuid, '00000000-0000-4000-8000-000000000002', 'member', true, repeat('x', 61)) $$,
	'P0001', 'Keep the title to 60 characters.',
	'update_member limits the club title to 60 characters'
);

-- [9] Limits on user-editable text ---------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
select throws_ok(
	$$ update public.users set display_name = repeat('x', 61) where id = '00000000-0000-4000-8000-000000000003' $$,
	'23514', null,
	'a display name over 60 characters is rejected'
);
select throws_ok(
	$$ update public.users set display_name = E' \t ' where id = '00000000-0000-4000-8000-000000000003' $$,
	'23514', null,
	'and so is a blank one'
);
select lives_ok(
	$$ update public.users set display_name = repeat('x', 60) where id = '00000000-0000-4000-8000-000000000003' $$,
	'a 60-character name is fine'
);

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
	('00000000-0000-4000-8000-000000000011', 's1@hardening.test', jsonb_build_object('display_name', '  ' || repeat('y', 200))),
	('00000000-0000-4000-8000-000000000012', 's2@hardening.test', jsonb_build_object('display_name', E'\t \n'));
select is(
	(select display_name from public.users where id = '00000000-0000-4000-8000-000000000011'),
	repeat('y', 60),
	'sign-up keeps the first 60 characters of a long name instead of failing'
);
select is(
	(select display_name from public.users where id = '00000000-0000-4000-8000-000000000012'),
	null,
	'and stores a blank name as no name'
);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
select throws_ok(
	$$ insert into public.reviews (movie_id, body, source_url)
		values ('00000000-0000-4000-8000-0000000000f1', 'xss', 'javascript:alert(document.cookie)') $$,
	'23514', null,
	'a javascript: review link is rejected'
);
select throws_ok(
	$$ insert into public.reviews (movie_id, body, source_url)
		values ('00000000-0000-4000-8000-0000000000f1', 'look-alike', 'https://letterboxd.com.evil.test/h3/film/one/') $$,
	'23514', null,
	'so is a look-alike host'
);
select throws_ok(
	$$ insert into public.reviews (movie_id, body) values ('00000000-0000-4000-8000-0000000000f1', repeat('x', 10001)) $$,
	'23514', null,
	'review text is limited to 10,000 characters'
);
select throws_ok(
	$$ insert into public.reviews (movie_id, body, source) values ('00000000-0000-4000-8000-0000000000f1', 'x', 'imdb') $$,
	'23514', null,
	'reviews only come from Letterboxd'
);
select throws_ok(
	$$ insert into public.watchlist_items (movie_id, source) values ('00000000-0000-4000-8000-0000000000f1', repeat('x', 100)) $$,
	'23514', null,
	'watchlist rows only come from the Letterboxd CSV'
);

-- What the Letterboxd sync writes, through the member's own client.
select lives_ok(
	$$ insert into public.reviews (user_id, movie_id, rating, body, watched_on, source, source_url)
		values ('00000000-0000-4000-8000-000000000003', '00000000-0000-4000-8000-0000000000f1', 4.5, 'Fine.',
			current_date, 'letterboxd', 'https://letterboxd.com/h3/film/hardening-one/')
		on conflict (user_id, source_url) do nothing $$,
	'the Letterboxd sync still inserts reviews'
);
select lives_ok(
	$$ update public.reviews set movie_id = '00000000-0000-4000-8000-0000000000f2', rating = 4, body = 'Better.',
		watched_on = current_date - 1
		where user_id = '00000000-0000-4000-8000-000000000003' $$,
	'and updates them'
);
select throws_ok(
	$$ insert into public.reviews (movie_id, body, source_url, created_at)
		values ('00000000-0000-4000-8000-0000000000f2', 'old', 'https://letterboxd.com/h3/film/hardening-two/', '1999-01-01') $$,
	'42501', null,
	'a client cannot backdate a review'
);
select throws_ok(
	$$ insert into public.reviews (id, movie_id, body) values (gen_random_uuid(), '00000000-0000-4000-8000-0000000000f2', 'mine') $$,
	'42501', null,
	'or choose its id'
);
select throws_ok(
	$$ update public.reviews set created_at = '1999-01-01' where user_id = '00000000-0000-4000-8000-000000000003' $$,
	'42501', null,
	'or change created_at later'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
select throws_ok(
	$$ select public.send_ballot(club_id => current_setting('t.club')::uuid,
		movie_ids => array['00000000-0000-4000-8000-0000000000f1']::uuid[], location => repeat('x', 121)) $$,
	'P0001', 'Keep the location to 120 characters.',
	'send_ballot limits the screening location to 120 characters'
);
do $$
begin
	perform set_config('t.poll', (public.send_ballot(
		club_id => current_setting('t.club')::uuid,
		movie_ids => array['00000000-0000-4000-8000-0000000000f1', '00000000-0000-4000-8000-0000000000f2']::uuid[],
		location => 'Back room'
	)).id::text, true);
	perform set_config('t.session', (select id from public.club_sessions where poll_id = current_setting('t.poll')::uuid)::text, true);
end;
$$;

reset role;
select throws_ok(
	$$ update public.club_sessions set location = repeat('x', 121) where id = current_setting('t.session')::uuid $$,
	'23514', null,
	'the database itself limits session locations'
);

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
select throws_ok(
	$$ insert into public.sleep_log (session_id, user_id, created_at)
		values (current_setting('t.session')::uuid, '00000000-0000-4000-8000-000000000002', '1999-01-01') $$,
	'42501', null,
	'a client cannot backdate a nap'
);
select lives_ok(
	$$ insert into public.sleep_log (session_id, user_id, logged_by)
		values (current_setting('t.session')::uuid, '00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000003') $$,
	'the sleep log sheet still logs naps'
);
-- The app's RSVP upsert sends its own updated_at.
select lives_ok(
	$$ insert into public.rsvps (session_id, user_id, status, updated_at)
		values (current_setting('t.session')::uuid, '00000000-0000-4000-8000-000000000003', 'going', '1999-01-01')
		on conflict (session_id, user_id) do update set status = excluded.status, updated_at = excluded.updated_at $$,
	'the RSVP upsert still works'
);

reset role;
select is(
	(select updated_at from public.rsvps
		where session_id = current_setting('t.session')::uuid and user_id = '00000000-0000-4000-8000-000000000003'),
	now(),
	'but the server sets updated_at'
);
select is(
	(select count(*)::integer from pg_constraint
		where connamespace = 'public'::regnamespace and convalidated and conname in (
			'users_display_name_check', 'reviews_body_check', 'reviews_source_check', 'reviews_source_url_check',
			'watchlist_items_source_check', 'polls_question_check', 'polls_note_check', 'clubs_default_location_check',
			'club_sessions_location_check', 'club_members_club_title_check', 'club_members_removed_at_check')),
	11,
	'every new check is validated'
);

-- [7] Reviews and watchlists: active clubmates only ---------------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
do $$
begin
	insert into public.reviews (movie_id, body, source_url)
		values ('00000000-0000-4000-8000-0000000000f1', 'Seen it.', 'https://letterboxd.com/h2/film/hardening-one/');
	insert into public.watchlist_items (movie_id) values ('00000000-0000-4000-8000-0000000000f2');
end;
$$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
select is(
	(select count(*)::integer from public.reviews where user_id = '00000000-0000-4000-8000-000000000002'),
	1,
	'clubmates read an active member''s reviews'
);
select is(
	public.member_stats(current_setting('t.club')::uuid, '00000000-0000-4000-8000-000000000002') #>> '{latest_review,body}',
	'Seen it.',
	'and see the latest one in their stats'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
do $$ begin perform public.update_member(current_setting('t.club')::uuid, '00000000-0000-4000-8000-000000000002', 'member', false, null); end; $$;

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
select is(
	(select count(*)::integer from public.reviews where user_id = '00000000-0000-4000-8000-000000000002'),
	0,
	'a removed member''s reviews are hidden from the club'
);
select is(
	(select count(*)::integer from public.watchlist_items where user_id = '00000000-0000-4000-8000-000000000002'),
	0,
	'and so is their watchlist'
);
select is(
	public.member_stats(current_setting('t.club')::uuid, '00000000-0000-4000-8000-000000000002') -> 'latest_review',
	'null'::jsonb,
	'their stats leave the latest review out'
);
select is(
	(select count(*)::integer from public.users where id = '00000000-0000-4000-8000-000000000002'),
	1,
	'their profile stays visible for the club''s history'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000002", "role": "authenticated"}';
select is(
	(select count(*)::integer from public.reviews where user_id = '00000000-0000-4000-8000-000000000002'),
	1,
	'a removed member still sees their own reviews'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000001", "role": "authenticated"}';
do $$ begin perform public.update_member(current_setting('t.club')::uuid, '00000000-0000-4000-8000-000000000002', 'member', true, null); end; $$;
select is(
	(select count(*)::integer from public.reviews where user_id = '00000000-0000-4000-8000-000000000002'),
	1,
	'adding them back shares their reviews again'
);

do $$ begin perform public.update_member(current_setting('t.club')::uuid, '00000000-0000-4000-8000-000000000003', 'member', false, null); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-000000000003", "role": "authenticated"}';
select is(
	(select count(*)::integer from public.reviews where user_id = '00000000-0000-4000-8000-000000000002'),
	0,
	'a removed member no longer reads the club''s reviews'
);

-- [12] Objects created after the migrations ------------------------------------------

reset role;
create function public.zz_hardening_fn() returns integer language sql as 'select 1';
create table public.zz_hardening_tbl (id integer);
create sequence public.zz_hardening_seq;
select ok(
	not has_function_privilege('authenticated', 'public.zz_hardening_fn()', 'execute'),
	'signed-in users cannot execute a function created after the migrations'
);
select ok(
	not has_table_privilege('authenticated', 'public.zz_hardening_tbl', 'select, insert, update, delete, truncate'),
	'or use a table created after them'
);
select ok(
	not has_sequence_privilege('authenticated', 'public.zz_hardening_seq', 'usage, select, update'),
	'or such a sequence'
);
select ok(
	has_table_privilege('service_role', 'public.zz_hardening_tbl', 'select'),
	'while the service role still gets new tables'
);

select * from finish();
rollback;
