-- Checks for the legacy -> multi-club data step (20261128000000_multi_club.sql)
-- against supabase/tests/legacy_fixture.sql. Not a pgTAP test: it prints one
-- row per check, and every row has to say t.
--
--   DB=postgresql://postgres:postgres@127.0.0.1:54322/postgres
--   supabase db reset --version 20260516000001 --no-seed
--   psql $DB -v ON_ERROR_STOP=1 -f supabase/tests/legacy_fixture.sql
--   supabase migration up --local        # prints the data step's NOTICEs
--   psql $DB -v ON_ERROR_STOP=1 -f supabase/tests/legacy_check.sql
--   supabase db reset                    # back to the seeded local database
--
-- Fixture people: Lena + Sol are admins (Sol is the earlier user), Omar is
-- first in the old ordering, Quinn and Rex are inactive, Tyler is active
-- without an ordering and the only one with that name.

-- `supabase test db` runs every .sql file here; without the migrated fixture
-- this file reports a TAP skip and does nothing.
select not exists (
	select 1 from public.users where id = '10000000-0000-4000-a000-000000000001'
) as legacy_check_skip \gset
\if :legacy_check_skip
select '1..0 # SKIP legacy_check.sql needs the migrated legacy fixture (see the header)';
\quit
\endif

create temporary table legacy_checks as
select check_name, passed from (values
	('one club, named THE Movie Club, created by earliest admin (Sol)',
		(select count(*) = 1 and bool_and(name = 'THE Movie Club' and timezone = 'America/New_York'
			and created_by = '10000000-0000-4000-a000-000000000006') from public.clubs)),
	('club meets Fridays at 20:00 New York, votes for 48 hours, has no default location',
		(select count(*) = 1 and bool_and(screening_weekday = 5 and screening_time = '20:00' and timezone = 'America/New_York'
			and voting_hours = 48 and default_location is null) from public.clubs)),
	('every user is a member', (select count(*) = 7 from public.club_members)),
	('admins: Lena + Sol', (select array_agg(user_id order by user_id) = array['10000000-0000-4000-a000-000000000001', '10000000-0000-4000-a000-000000000006']::uuid[]
		from public.club_members where role = 'admin')),
	('rotation: Omar 1, Lena 2, Quinn 3, Sol 4, Pia 5, Tyler 6, Rex none',
		(select array_agg(u.display_name || '=' || coalesce(m.rotation_position::text, '-') order by u.display_name)
			= array['Lena=2', 'Omar=1', 'Pia=5', 'Quinn=3', 'Rex=-', 'Sol=4', 'Tyler=6']
		from public.club_members m join public.users u on u.id = m.user_id)),
	('inactive: Quinn + Rex', (select array_agg(user_id order by user_id) = array['10000000-0000-4000-a000-000000000004', '10000000-0000-4000-a000-000000000005']::uuid[]
		from public.club_members where not active)),
	('club_title moved, blank dropped', (select count(*) = 1 and bool_and(club_title = 'Movie Tzar') from public.club_members where club_title is not null)),
	('joined_at = users.created_at', (select bool_and(m.joined_at = u.created_at) from public.club_members m join public.users u on u.id = m.user_id)),
	('club_id stamped everywhere', (select (select count(*) from public.seasons where club_id is null) + (select count(*) from public.polls where club_id is null)
		+ (select count(*) from public.club_sessions where club_id is null) = 0)),
	('duplicate session removed, later one kept', (select count(*) = 5 and bool_and(id <> '60000000-0000-4000-a000-000000000003') from public.club_sessions)),
	('reel numbers by date', (select array_agg(id order by reel_number) = array[
		'60000000-0000-4000-a000-000000000001', '60000000-0000-4000-a000-000000000002', '60000000-0000-4000-a000-000000000004',
		'60000000-0000-4000-a000-000000000005', '60000000-0000-4000-a000-000000000006']::uuid[]
		and array_agg(reel_number order by reel_number) = array[1, 2, 3, 4, 5] from public.club_sessions)),
	('winners linked: option.movie_id = session movie, polls.winning_option_id set',
		(select count(*) = 4 and bool_and(o.movie_id = s.winning_movie_id)
		from public.polls p join public.poll_options o on o.id = p.winning_option_id join public.club_sessions s on s.poll_id = p.id)),
	('case/space-insensitive title match ( arrival  -> Arrival)',
		(select movie_id = '30000000-0000-4000-a000-000000000004' from public.poll_options where id = '50000000-0000-4000-a000-000000000032')),
	('only winning options linked', (select count(*) = 4 from public.poll_options where movie_id is not null)),
	('backfilled poll closed at its session time', (select closed_at = '2024-04-12 22:00+00' and active = false from public.polls where id = '40000000-0000-4000-a000-000000000004')),
	('current poll stays open, abandoned one closed', (select bool_and(case when id = '40000000-0000-4000-a000-000000000006' then closed_at is null and active
		else closed_at is not null and not active end) from public.polls)),
	('option positions by created_at', (select array_agg(text order by position) = array[' arrival ', 'Contact'] from public.poll_options where poll_id = '40000000-0000-4000-a000-000000000003')),
	('letterboxd usernames parsed', (select array_agg(coalesce(letterboxd_username, '-') order by display_name) = array['lena_watches', '-', 'pia_k', '-', '-', 'Sol_Reyes', '-'] from public.users)),
	('legacy user columns dropped', (select count(*) = 0 from information_schema.columns where table_schema = 'public' and table_name = 'users'
		and column_name in ('admin', 'active', 'ordering', 'club_title'))),
	('legacy views/RPC dropped', (select to_regclass('public.get_vote_summary') is null and to_regclass('public.get_all_attendance') is null
		and to_regprocedure('public.finalize_poll_close(uuid,text)') is null)),
	('Final Marcy poll: missing nominator set to Tyler, other polls without one left alone',
		(select (select nominator_id from public.polls where id = '40000000-0000-4000-a000-000000000007') = '10000000-0000-4000-a000-000000000007'
			and (select array_agg(id order by id) from public.polls where nominator_id is null)
				= array['40000000-0000-4000-a000-000000000004', '40000000-0000-4000-a000-000000000005']::uuid[])),
	('next nominator after the final Marcy ballot (Tyler, last in rotation) wraps to Omar',
		(select private.next_nominator(id) = '10000000-0000-4000-a000-000000000002' from public.clubs)),
	('legacy policies replaced', (select count(*) = 0 from pg_policies where schemaname = 'public' and policyname like '%authenticated_all')),
	('removed duplicate session kept in private.migrated_duplicate_sessions',
		(select count(*) = 1 and bool_and(id = '60000000-0000-4000-a000-000000000003' and poll_id = '40000000-0000-4000-a000-000000000001')
		from private.migrated_duplicate_sessions)),
	('dropped user columns kept in private.migrated_users_legacy',
		(select count(*) = 7
			and array_agg(coalesce(ordering::text, '-') order by id) = array['2', '1', '-', '3', '-', '4', '-']
			and array_agg(id order by id) filter (where admin) = array['10000000-0000-4000-a000-000000000001', '10000000-0000-4000-a000-000000000006']::uuid[]
			and array_agg(id order by id) filter (where not active) = array['10000000-0000-4000-a000-000000000004', '10000000-0000-4000-a000-000000000005']::uuid[]
			and count(*) filter (where club_title is not null) = 2
		from private.migrated_users_legacy))
) as t(check_name, passed);

\pset footer off
select check_name, passed from legacy_checks;
select count(*) filter (where passed) || ' of ' || count(*) as checks_passed, bool_and(coalesce(passed, false)) as all_passed from legacy_checks;
