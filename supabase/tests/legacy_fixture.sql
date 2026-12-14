-- Legacy single-club data (schema as of 20260516000001) for checking the
-- multi-club data migration (20261128000000_multi_club.sql). Not a pgTAP test.
--
--   supabase db reset --version 20260516000001 --no-seed
--   psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f supabase/tests/legacy_fixture.sql
--   supabase migration up --local
--   psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f supabase/tests/legacy_check.sql
--   supabase db reset
--
-- Cases: two admins (earliest becomes created_by), ordering gaps, an active
-- member without ordering, inactive members with and without ordering,
-- Letterboxd values as URL / bare name / short link / film page, a poll
-- closed twice (duplicate session), a backfilled session dated before older
-- ones, a session without a poll, option text differing from the movie title
-- in case and spacing, a backfilled poll with closed_at NULL, an abandoned
-- open poll, the current open poll and the "Final Marcy movie club" poll: no
-- nominator, opened 21:30 Eastern on 2025-08-21 (already the 22nd in UTC),
-- with exactly one user named Tyler for the data step to hand it to.

-- `supabase test db` runs every .sql file here; on the migrated schema this
-- file reports a TAP skip and does nothing.
select not exists (
	select 1 from information_schema.columns
	where table_schema = 'public' and table_name = 'users' and column_name = 'admin'
) as legacy_fixture_skip \gset
\if :legacy_fixture_skip
select '1..0 # SKIP legacy_fixture.sql needs the pre-multi-club schema';
\quit
\endif

begin;

insert into auth.users (id, email, created_at, raw_user_meta_data) values
	('10000000-0000-4000-a000-000000000001', 'lena@legacy.test', '2024-01-05 18:00+00', '{"display_name": "Lena"}'),
	('10000000-0000-4000-a000-000000000002', 'omar@legacy.test', '2024-01-06 18:00+00', '{"display_name": "Omar"}'),
	('10000000-0000-4000-a000-000000000003', 'pia@legacy.test', '2024-02-01 18:00+00', '{"display_name": "Pia"}'),
	('10000000-0000-4000-a000-000000000004', 'quinn@legacy.test', '2024-01-07 18:00+00', '{"display_name": "Quinn"}'),
	('10000000-0000-4000-a000-000000000005', 'rex@legacy.test', '2024-03-01 18:00+00', '{"display_name": "Rex"}'),
	('10000000-0000-4000-a000-000000000006', 'sol@legacy.test', '2024-01-04 18:00+00', '{"display_name": "Sol"}'),
	('10000000-0000-4000-a000-000000000007', 'tyler@legacy.test', '2024-03-15 18:00+00', '{"display_name": "Tyler"}');

update public.users u
set created_at = f.created_at,
	admin = f.admin,
	active = f.active,
	ordering = f.ordering,
	club_title = f.club_title,
	letterboxd_name = f.letterboxd_name
from (values
	('10000000-0000-4000-a000-000000000001'::uuid, '2024-01-05 18:00+00'::timestamptz, true, true, 2, 'Movie Tzar', 'https://letterboxd.com/lena_watches/'),
	('10000000-0000-4000-a000-000000000002'::uuid, '2024-01-06 18:00+00'::timestamptz, false, true, 1, null, 'https://boxd.it/2aX4'),
	('10000000-0000-4000-a000-000000000003'::uuid, '2024-02-01 18:00+00'::timestamptz, false, true, null, '  ', 'pia_k'),
	('10000000-0000-4000-a000-000000000004'::uuid, '2024-01-07 18:00+00'::timestamptz, false, false, 3, null, null),
	('10000000-0000-4000-a000-000000000005'::uuid, '2024-03-01 18:00+00'::timestamptz, false, false, null, null, 'https://letterboxd.com/film/heat/'),
	('10000000-0000-4000-a000-000000000006'::uuid, '2024-01-04 18:00+00'::timestamptz, true, true, 4, null, 'letterboxd.com/Sol_Reyes/films/diary/'),
	('10000000-0000-4000-a000-000000000007'::uuid, '2024-03-15 18:00+00'::timestamptz, false, true, null, null, null)
) as f(id, created_at, admin, active, ordering, club_title, letterboxd_name)
where u.id = f.id;

insert into public.seasons (id, name, start_date, end_date, attendance_tracked) values
	('20000000-0000-4000-a000-000000000001', 'Season 1', '2023-11-01', '2024-03-31', false),
	('20000000-0000-4000-a000-000000000002', 'Season 2', '2024-04-01', null, true);

-- finalize_poll_close inserted a new movie row on every close, so "Heat" twice.
insert into public.movies (id, title, created_at) values
	('30000000-0000-4000-a000-000000000001', 'Heat', '2024-01-12 10:00+00'),
	('30000000-0000-4000-a000-000000000002', 'Heat', '2024-01-12 10:05+00'),
	('30000000-0000-4000-a000-000000000003', 'Alien', '2024-01-20 09:00+00'),
	('30000000-0000-4000-a000-000000000004', 'Arrival', '2024-04-05 10:00+00'),
	('30000000-0000-4000-a000-000000000005', 'Ran', '2023-12-01 10:00+00');

insert into public.polls (id, question, created_at, closed_at, active, nominator_id) values
	-- P1: closed twice.
	('40000000-0000-4000-a000-000000000001', 'Week 6?', '2024-01-10 12:00+00', '2024-01-12 10:05+00', false, '10000000-0000-4000-a000-000000000002'),
	-- P2: backfilled later, screening earlier than P1.
	('40000000-0000-4000-a000-000000000002', 'Week 5?', '2024-01-02 12:00+00', '2024-01-05 10:00+00', false, '10000000-0000-4000-a000-000000000006'),
	-- P3: option text differs from the movie title in case and spacing.
	('40000000-0000-4000-a000-000000000003', 'Week 7?', '2024-04-02 12:00+00', '2024-04-05 10:00+00', false, '10000000-0000-4000-a000-000000000001'),
	-- P4: backfilled, never got closed_at / active.
	('40000000-0000-4000-a000-000000000004', 'Week 8?', '2024-04-10 12:00+00', null, null, null),
	-- P5: abandoned open poll.
	('40000000-0000-4000-a000-000000000005', 'Test poll', '2024-04-14 12:00+00', null, true, null),
	-- P6: the current open poll.
	('40000000-0000-4000-a000-000000000006', 'Week 9?', '2024-04-15 12:00+00', null, true, '10000000-0000-4000-a000-000000000002'),
	-- P7: the final Marcy ballot, closed, opened without a nominator.
	('40000000-0000-4000-a000-000000000007', 'Final Marcy movie club', '2025-08-22 01:30+00', '2025-08-23 02:00+00', false, null);

insert into public.poll_options (id, poll_id, text, created_at) values
	('50000000-0000-4000-a000-000000000011', '40000000-0000-4000-a000-000000000001', 'Heat', '2024-01-10 12:00:01+00'),
	('50000000-0000-4000-a000-000000000012', '40000000-0000-4000-a000-000000000001', 'Collateral', '2024-01-10 12:00:02+00'),
	('50000000-0000-4000-a000-000000000021', '40000000-0000-4000-a000-000000000002', 'Alien', '2024-01-02 12:00:01+00'),
	('50000000-0000-4000-a000-000000000022', '40000000-0000-4000-a000-000000000002', 'Aliens', '2024-01-02 12:00:02+00'),
	('50000000-0000-4000-a000-000000000031', '40000000-0000-4000-a000-000000000003', 'Contact', '2024-04-02 12:00:02+00'),
	('50000000-0000-4000-a000-000000000032', '40000000-0000-4000-a000-000000000003', ' arrival ', '2024-04-02 12:00:01+00'),
	('50000000-0000-4000-a000-000000000041', '40000000-0000-4000-a000-000000000004', 'Ran', '2024-04-10 12:00:01+00'),
	('50000000-0000-4000-a000-000000000042', '40000000-0000-4000-a000-000000000004', 'Kagemusha', '2024-04-10 12:00:02+00'),
	('50000000-0000-4000-a000-000000000051', '40000000-0000-4000-a000-000000000005', 'asdf', '2024-04-14 12:00:01+00'),
	('50000000-0000-4000-a000-000000000061', '40000000-0000-4000-a000-000000000006', 'Stalker', '2024-04-15 12:00:01+00'),
	('50000000-0000-4000-a000-000000000062', '40000000-0000-4000-a000-000000000006', 'Solaris', '2024-04-15 12:00:02+00'),
	('50000000-0000-4000-a000-000000000063', '40000000-0000-4000-a000-000000000006', 'Mirror', '2024-04-15 12:00:03+00');

insert into public.poll_votes (poll_id, poll_option_id, user_id, cast_at) values
	('40000000-0000-4000-a000-000000000001', '50000000-0000-4000-a000-000000000011', '10000000-0000-4000-a000-000000000001', '2024-01-11 12:00+00'),
	('40000000-0000-4000-a000-000000000001', '50000000-0000-4000-a000-000000000011', '10000000-0000-4000-a000-000000000002', '2024-01-11 12:00+00'),
	('40000000-0000-4000-a000-000000000001', '50000000-0000-4000-a000-000000000012', '10000000-0000-4000-a000-000000000003', '2024-01-11 12:00+00'),
	('40000000-0000-4000-a000-000000000002', '50000000-0000-4000-a000-000000000021', '10000000-0000-4000-a000-000000000006', '2024-01-03 12:00+00'),
	('40000000-0000-4000-a000-000000000002', '50000000-0000-4000-a000-000000000021', '10000000-0000-4000-a000-000000000004', '2024-01-03 12:00+00'),
	('40000000-0000-4000-a000-000000000002', '50000000-0000-4000-a000-000000000022', '10000000-0000-4000-a000-000000000001', '2024-01-03 12:00+00'),
	('40000000-0000-4000-a000-000000000003', '50000000-0000-4000-a000-000000000032', '10000000-0000-4000-a000-000000000003', '2024-04-03 12:00+00'),
	('40000000-0000-4000-a000-000000000003', '50000000-0000-4000-a000-000000000031', '10000000-0000-4000-a000-000000000002', '2024-04-03 12:00+00'),
	('40000000-0000-4000-a000-000000000003', '50000000-0000-4000-a000-000000000032', '10000000-0000-4000-a000-000000000006', '2024-04-03 12:00+00'),
	('40000000-0000-4000-a000-000000000004', '50000000-0000-4000-a000-000000000041', '10000000-0000-4000-a000-000000000001', '2024-04-11 12:00+00'),
	('40000000-0000-4000-a000-000000000006', '50000000-0000-4000-a000-000000000061', '10000000-0000-4000-a000-000000000001', '2024-04-16 12:00+00'),
	('40000000-0000-4000-a000-000000000006', '50000000-0000-4000-a000-000000000062', '10000000-0000-4000-a000-000000000003', '2024-04-16 12:00+00');

insert into public.club_sessions (id, date, season_id, poll_id, winning_movie_id, created_at) values
	-- No poll (backfilled from memory): earliest date, reel 1.
	('60000000-0000-4000-a000-000000000001', '2023-12-01', '20000000-0000-4000-a000-000000000001', null, '30000000-0000-4000-a000-000000000005', '2024-01-20 09:00+00'),
	-- P2, backfilled: created last but dated before P1.
	('60000000-0000-4000-a000-000000000002', '2024-01-05', '20000000-0000-4000-a000-000000000001', '40000000-0000-4000-a000-000000000002', '30000000-0000-4000-a000-000000000003', '2024-01-20 09:01+00'),
	-- P1 closed twice: the later row (and its movie) is kept.
	('60000000-0000-4000-a000-000000000003', '2024-01-12', '20000000-0000-4000-a000-000000000001', '40000000-0000-4000-a000-000000000001', '30000000-0000-4000-a000-000000000001', '2024-01-12 10:00+00'),
	('60000000-0000-4000-a000-000000000004', '2024-01-12', '20000000-0000-4000-a000-000000000001', '40000000-0000-4000-a000-000000000001', '30000000-0000-4000-a000-000000000002', '2024-01-12 10:05+00'),
	('60000000-0000-4000-a000-000000000005', '2024-04-05', '20000000-0000-4000-a000-000000000002', '40000000-0000-4000-a000-000000000003', '30000000-0000-4000-a000-000000000004', '2024-04-05 10:00+00'),
	('60000000-0000-4000-a000-000000000006', '2024-04-12', '20000000-0000-4000-a000-000000000002', '40000000-0000-4000-a000-000000000004', '30000000-0000-4000-a000-000000000005', '2024-04-12 22:00+00');

commit;
