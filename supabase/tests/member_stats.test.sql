-- Member statistics, attendance semantics and cross-club isolation.
-- Fixtures are rolled back. One smoke check reads the seeded club; it is
-- reported as skipped when the seed is not loaded (`supabase db reset --no-seed`).
begin;
create extension if not exists pgtap with schema extensions;
select plan(30);
select ok(
	(select p.prosecdef and 'search_path=public' = any(p.proconfig)
	 from pg_proc p where p.oid = 'public.member_stats(uuid,uuid)'::regprocedure),
	'member_stats is security definer with a fixed search path'
);

insert into auth.users (id, email, raw_user_meta_data) values
	('00000000-0000-4000-d000-000000000001', 'stats-a1@pgtap.test', '{"display_name":"A1"}'),
	('00000000-0000-4000-d000-000000000002', 'stats-a2@pgtap.test', '{"display_name":"A2"}'),
	('00000000-0000-4000-d000-000000000003', 'stats-new@pgtap.test', '{"display_name":"New"}'),
	('00000000-0000-4000-d000-000000000004', 'stats-b1@pgtap.test', '{"display_name":"B1"}');

insert into public.clubs (id, name, invite_code, created_by) values
	('d0000000-0000-4000-a000-000000000001', 'Stats A', 'STATSA01', '00000000-0000-4000-d000-000000000001'),
	('d0000000-0000-4000-a000-000000000002', 'Stats B', 'STATSB01', '00000000-0000-4000-d000-000000000004');
insert into public.club_members (club_id, user_id, role, joined_at) values
	('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001', 'admin', now() - interval '1 year'),
	('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000002', 'member', now() - interval '1 year'),
	('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000003', 'member', now()),
	('d0000000-0000-4000-a000-000000000002', '00000000-0000-4000-d000-000000000004', 'admin', now() - interval '1 year');

insert into public.movies (id, title, director, runtime_minutes, dominant_color, tone) values
	('d0000000-0000-4000-b000-000000000001', 'First Film', 'A Director', 100, '#112233', 'ink'),
	('d0000000-0000-4000-b000-000000000002', 'Missed Film', 'A Director', 170, '#223344', 'red'),
	('d0000000-0000-4000-b000-000000000003', 'Latest Film', 'Other Director', 120, '#334455', 'teal');
insert into public.polls (id, club_id, question, nominator_id, closed_at, active) values
	('d0000000-0000-4000-c000-000000000001', 'd0000000-0000-4000-a000-000000000001', 'First?', '00000000-0000-4000-d000-000000000001', now() - interval '11 days', false),
	('d0000000-0000-4000-c000-000000000002', 'd0000000-0000-4000-a000-000000000001', 'Second?', '00000000-0000-4000-d000-000000000002', now() - interval '10 days', false),
	('d0000000-0000-4000-c000-000000000003', 'd0000000-0000-4000-a000-000000000001', 'Third?', '00000000-0000-4000-d000-000000000002', now() - interval '9 days', false),
	('d0000000-0000-4000-c000-000000000004', 'd0000000-0000-4000-a000-000000000001', 'Next?', '00000000-0000-4000-d000-000000000001', null, true);
insert into public.poll_options (id, poll_id, text, movie_id, position) values
	('d0000000-0000-4000-e000-000000000001', 'd0000000-0000-4000-c000-000000000001', 'First Film', 'd0000000-0000-4000-b000-000000000001', 0),
	('d0000000-0000-4000-e000-000000000002', 'd0000000-0000-4000-c000-000000000001', 'Missed Film', 'd0000000-0000-4000-b000-000000000002', 1),
	('d0000000-0000-4000-e000-000000000003', 'd0000000-0000-4000-c000-000000000002', 'Missed Film', 'd0000000-0000-4000-b000-000000000002', 0),
	('d0000000-0000-4000-e000-000000000004', 'd0000000-0000-4000-c000-000000000003', 'Latest Film', 'd0000000-0000-4000-b000-000000000003', 0),
	('d0000000-0000-4000-e000-000000000005', 'd0000000-0000-4000-c000-000000000004', 'Latest Film', 'd0000000-0000-4000-b000-000000000003', 0);
update public.polls set winning_option_id = case id
	when 'd0000000-0000-4000-c000-000000000001' then 'd0000000-0000-4000-e000-000000000001'::uuid
	when 'd0000000-0000-4000-c000-000000000002' then 'd0000000-0000-4000-e000-000000000003'::uuid
	when 'd0000000-0000-4000-c000-000000000003' then 'd0000000-0000-4000-e000-000000000004'::uuid
	end
where id in ('d0000000-0000-4000-c000-000000000001', 'd0000000-0000-4000-c000-000000000002', 'd0000000-0000-4000-c000-000000000003');
insert into public.club_sessions (id, club_id, reel_number, date, screening_at, poll_id, winning_movie_id) values
	('d0000000-0000-4000-f000-000000000001', 'd0000000-0000-4000-a000-000000000001', 1, current_date - 10, now() - interval '10 days', 'd0000000-0000-4000-c000-000000000001', 'd0000000-0000-4000-b000-000000000001'),
	('d0000000-0000-4000-f000-000000000002', 'd0000000-0000-4000-a000-000000000001', 2, current_date - 9, now() - interval '9 days', 'd0000000-0000-4000-c000-000000000002', 'd0000000-0000-4000-b000-000000000002'),
	('d0000000-0000-4000-f000-000000000003', 'd0000000-0000-4000-a000-000000000001', 3, current_date - 8, now() - interval '8 days', 'd0000000-0000-4000-c000-000000000003', 'd0000000-0000-4000-b000-000000000003'),
	('d0000000-0000-4000-f000-000000000004', 'd0000000-0000-4000-a000-000000000001', 4, current_date + 7, now() + interval '7 days', 'd0000000-0000-4000-c000-000000000004', null);
insert into public.poll_votes (poll_id, poll_option_id, user_id) values
	('d0000000-0000-4000-c000-000000000001', 'd0000000-0000-4000-e000-000000000001', '00000000-0000-4000-d000-000000000001');
insert into public.rsvps (session_id, user_id, status) values
	('d0000000-0000-4000-f000-000000000002', '00000000-0000-4000-d000-000000000002', 'going'),
	('d0000000-0000-4000-f000-000000000003', '00000000-0000-4000-d000-000000000001', 'going'),
	('d0000000-0000-4000-f000-000000000004', '00000000-0000-4000-d000-000000000001', 'going');
insert into public.sleep_log (session_id, user_id, logged_by) values
	('d0000000-0000-4000-f000-000000000003', '00000000-0000-4000-d000-000000000001', '00000000-0000-4000-d000-000000000002');
insert into public.reviews (user_id, movie_id, body, rating, watched_on, source_url) values
	('00000000-0000-4000-d000-000000000001', 'd0000000-0000-4000-b000-000000000001', 'Earlier', 3, current_date - 10, 'https://letterboxd.com/stats_a1/film/first-film/'),
	('00000000-0000-4000-d000-000000000001', 'd0000000-0000-4000-b000-000000000003', 'Most recent', 4.5, current_date - 8, 'https://letterboxd.com/stats_a1/film/latest-film/');

select ok(not has_function_privilege('anon', 'public.member_stats(uuid,uuid)', 'execute'), 'anon cannot execute member_stats');

do $$
begin
	perform set_config('t.seeded', exists (
		select 1 from public.club_members
		where club_id = 'c0000000-0000-4000-a000-000000000001' and user_id = '00000000-0000-4000-a000-000000000001'
	)::text, true);
end;
$$;

set local role authenticated;
set local request.jwt.claims to '{"sub":"00000000-0000-4000-a000-000000000001","role":"authenticated"}';
select case when current_setting('t.seeded')::boolean
	then is(
		public.member_stats('c0000000-0000-4000-a000-000000000001', '00000000-0000-4000-a000-000000000001')->>'club_name',
		'THE Movie Club', 'Tyler sees the seeded club name'
	)
	else skip('the seed is not loaded', 1)
end;

set local request.jwt.claims to '{"sub":"00000000-0000-4000-d000-000000000001","role":"authenticated"}';
select throws_ok(
	$$ select public.member_stats('d0000000-0000-4000-a000-000000000002', '00000000-0000-4000-d000-000000000004') $$,
	'42501', 'You are not a member of this club.', 'a caller cannot read another club'
);
select throws_ok(
	$$ select public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000004') $$,
	'42501', 'That person is not a member of this club.', 'a clubmate must belong to the requested club'
);

select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')->>'nights')::integer, 2, 'nights count vote and RSVP attendance');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')->>'missed')::integer, 1, 'an RSVP night without going is missed');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')->>'attendance_pct')::integer, 67, 'attendance percentage is rounded');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')->>'current_streak')::integer, 1, 'streak stops at the last missed reel and excludes future reels');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')->>'picks_won')::integer, 1, 'decided nominated ballots count as picks won');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')->>'picks_total')::integer, 2, 'open nominated ballots count in the total');
select is(jsonb_array_length(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')->'last_nights'), 3, 'the strip contains only past eligible reels');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{last_nights,0,reel_number}')::integer, 1, 'the strip is in reel order');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{last_nights,1,attended}')::boolean, false, 'missed frames remain in the strip');
select is(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{longest_sit,title}', 'Latest Film', 'longest sit excludes missed films');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{longest_sit,runtime_minutes}')::integer, 120, 'longest sit includes runtime');
select is(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{top_nominated_director,director}', 'A Director', 'director counts nominated options');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{top_nominated_director,count}')::integer, 2, 'director count includes both options');
select is(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{fell_asleep,0,film,title}', 'Latest Film', 'sleep log returns the feature');
select is(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{fell_asleep,0,logged_by}', '00000000-0000-4000-d000-000000000002', 'sleep log preserves the logger');
select is(jsonb_array_length(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')->'color_script'), 2, 'color script contains only attended features');
select is(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{color_script,0,title}', 'First Film', 'color script follows reel order');
select is(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{latest_review,body}', 'Most recent', 'latest review uses watched date');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001')#>>'{latest_review,reel_number}')::integer, 3, 'a review names the film’s club reel');

select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000003')->>'nights')::integer, 0, 'a new member has no nights');
select is(jsonb_array_length(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000003')->'last_nights'), 0, 'a new member has an empty strip');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000003')->>'attendance_pct')::integer, 0, 'an empty attendance percentage is zero');
select is((public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000003')->>'current_streak')::integer, 0, 'a new member has no streak');
select is(public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000003')->'top_nominated_director', 'null'::jsonb, 'fewer than two nominations has no top director');

set local role anon;
set local request.jwt.claims to '{"role":"anon"}';
select throws_ok(
	$$ select public.member_stats('d0000000-0000-4000-a000-000000000001', '00000000-0000-4000-d000-000000000001') $$,
	'42501', null, 'anon cannot call member_stats'
);
reset role;
select * from finish();
rollback;
