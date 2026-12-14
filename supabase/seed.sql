-- Local development data, loaded by `supabase db reset` after the migrations.
--
-- Logins (email + password), every password is: movieclub
--   tyler@local.test   THE Movie Club admin; member of Sunday Matinee; nominator of the open ballot
--   maya@local.test    Sunday Matinee admin; member of THE Movie Club
--   sam@local.test     next up in THE Movie Club rotation (gets "your turn" once the open ballot is decided)
--   jules@ ana@ ben@ cleo@ dev@ eli@ fran@ gus@local.test   THE Movie Club members (eli + fran also in Sunday Matinee)
--   newbie@local.test  no club and no display name yet (onboarding)
--
-- THE Movie Club (invite code MOVIECLUB): Fridays at 8 at Tyler's place, 11 members,
-- 12 past screenings over two seasons, one open ballot (Tyler's picks, 6 of 11 voted,
-- closes in about two days), and a sample org chart. Sunday Matinee (invite code MATINEE):
-- 4 members, 3 past screenings, no open ballot, no org chart.
--
-- Dates are relative to the day of the reset so the data never goes stale.

do $seed$
declare
	tz_a constant text := 'America/New_York';
	tz_b constant text := 'America/Chicago';
	-- Most recent Friday / Sunday strictly before today.
	last_friday constant date := (current_date - 1) - ((extract(dow from current_date - 1)::integer + 2) % 7);
	last_sunday constant date := (current_date - 1) - (extract(dow from current_date - 1)::integer % 7);
	club_a constant uuid := 'c0000000-0000-4000-a000-000000000001';
	club_b constant uuid := 'c0000000-0000-4000-a000-000000000002';
	season_1 constant uuid := 'c0000000-0000-4000-b000-000000000001';
	season_2 constant uuid := 'c0000000-0000-4000-b000-000000000002';
	b record;
	v_tz text;
	v_date date;
	v_sent timestamptz;
	v_closes timestamptz;
	v_screening timestamptz;
	v_poll uuid;
	v_winner uuid;
	v_open_poll uuid;
	v_open_created timestamptz := now() - interval '20 hours';
	v_open_closes timestamptz := now() + interval '2 days';
begin
	-- People -----------------------------------------------------------------

	create temporary table seed_people (
		handle text primary key,
		id uuid not null unique,
		display_name text,
		created timestamptz not null,
		letterboxd text
	);

	insert into seed_people (handle, id, display_name, created, letterboxd) values
		('tyler', '00000000-0000-4000-a000-000000000001', 'Tyler', ((last_friday - 92) + time '19:00') at time zone tz_a, 'mc_local_tyler'),
		('maya', '00000000-0000-4000-a000-000000000002', 'Maya', ((last_friday - 91) + time '19:10') at time zone tz_a, 'mc_local_maya'),
		('sam', '00000000-0000-4000-a000-000000000003', 'Sam', ((last_friday - 91) + time '19:20') at time zone tz_a, 'mc_local_sam'),
		('jules', '00000000-0000-4000-a000-000000000004', 'Jules', ((last_friday - 91) + time '19:30') at time zone tz_a, null),
		('ana', '00000000-0000-4000-a000-000000000005', 'Ana', ((last_friday - 91) + time '19:40') at time zone tz_a, null),
		('ben', '00000000-0000-4000-a000-000000000006', 'Ben', ((last_friday - 91) + time '19:50') at time zone tz_a, null),
		('cleo', '00000000-0000-4000-a000-000000000007', 'Cleo', ((last_friday - 90) + time '09:00') at time zone tz_a, null),
		('dev', '00000000-0000-4000-a000-000000000008', 'Dev', ((last_friday - 90) + time '09:10') at time zone tz_a, null),
		('eli', '00000000-0000-4000-a000-000000000009', 'Eli', ((last_friday - 90) + time '09:20') at time zone tz_a, null),
		('fran', '00000000-0000-4000-a000-000000000010', 'Fran', ((last_friday - 59) + time '12:00') at time zone tz_a, null),
		('gus', '00000000-0000-4000-a000-000000000011', 'Gus', ((last_friday - 38) + time '12:00') at time zone tz_a, null),
		('newbie', '00000000-0000-4000-a000-000000000012', null, now() - interval '2 days', null);

	insert into auth.users (
		instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
		raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
		confirmation_token, recovery_token, email_change_token_new, email_change
	)
	select
		'00000000-0000-0000-0000-000000000000',
		p.id,
		'authenticated',
		'authenticated',
		p.handle || '@local.test',
		extensions.crypt('movieclub', extensions.gen_salt('bf')),
		p.created,
		'{"provider": "email", "providers": ["email"]}'::jsonb,
		case when p.display_name is null then '{}'::jsonb else jsonb_build_object('display_name', p.display_name) end,
		p.created,
		p.created,
		'', '', '', ''
	from seed_people p;

	insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
	select
		p.id::text,
		p.id,
		jsonb_build_object('sub', p.id::text, 'email', p.handle || '@local.test', 'email_verified', true, 'phone_verified', false),
		'email',
		p.created,
		p.created,
		p.created
	from seed_people p;

	-- public.users rows come from the on_auth_user_created trigger.
	update public.users u
	set created_at = p.created, letterboxd_username = p.letterboxd
	from seed_people p
	where p.id = u.id;

	-- Films (TMDB metadata; tone set on a few to exercise TypeCard) ---------

	insert into public.movies (tmdb_id, title, year, director, runtime_minutes, backdrop_path, poster_path, tone) values
		(120467, 'The Grand Budapest Hotel', 2014, 'Wes Anderson', 100, '/jK65srQczOKTpW62wPxwwKztGgE.jpg', '/eWdyYQreja6JGCzqHWXpWHDrrPo.jpg', null),
		(83666, 'Moonrise Kingdom', 2012, 'Wes Anderson', 94, '/nv0WuVVLR3D5FYiJCJUQue7qjd3.jpg', '/y4SXcbNl6CEF2t36icuzuBioj7K.jpg', null),
		(10315, 'Fantastic Mr. Fox', 2009, 'Wes Anderson', 87, '/xRxSLhhjPG2D8l0BXi0KdN4IvPt.jpg', '/bOVr292mwn3jxr1e0NmUPM1rcjo.jpg', null),
		(578, 'Jaws', 1975, 'Steven Spielberg', 124, '/i1yf91svRHX45l9BXL8rVFzLoPH.jpg', '/lxM6kqilAdpdhqUl2biYp5frUxE.jpg', null),
		(348, 'Alien', 1979, 'Ridley Scott', 117, '/gZbcm1ADEXuxs1TsBVOBdk4heGI.jpg', '/vfrQk5IPloGg1v9Rzbh2Eg3VGyM.jpg', null),
		(1091, 'The Thing', 1982, 'John Carpenter', 109, '/r9leYNa8nTRCceZrZhP1DXkgKVb.jpg', '/tzGY49kseSE9QAKk47uuDGwnSCu.jpg', null),
		(329865, 'Arrival', 2016, 'Denis Villeneuve', 116, '/8MUZz7oPXQftFTslZpRP3CVMOoq.jpg', '/pEzNVQfdzYDzVK0XqxERIw2x2se.jpg', null),
		(11104, 'Chungking Express', 1994, 'Wong Kar-wai', 102, '/8e6avmXiqurj5LHkmdHBq6rc5jm.jpg', '/43I9DcNoCzpyzK8JCkJYpHqHqGG.jpg', 'gold'),
		(11220, 'Fallen Angels', 1995, 'Wong Kar-wai', 98, '/lInQVVbPjKFGX7GDcxNMXALy2Y4.jpg', '/yyM9BPdwttK5LKZSLvHae7QPKo1.jpg', null),
		(18329, 'Happy Together', 1997, 'Wong Kar-wai', 96, '/2Xkd3WeAx11cHxb4Lr3wnSNDWcd.jpg', '/kO4KjUkQOfWSBw06Bdl7m6AlEP7.jpg', null),
		(531428, 'Portrait of a Lady on Fire', 2019, 'Céline Sciamma', 121, '/ivJ5UzT6IzucLVfbZwCCwiJJoBz.jpg', '/2LquGwEhbg3soxSCs9VNyh5VJd9.jpg', null),
		(666277, 'Past Lives', 2023, 'Celine Song', 106, '/7HR38hMBl23lf38MAN63y4pKsHz.jpg', '/k3waqVXSnvCZWfJYNtdamTgTtTA.jpg', null),
		(965150, 'Aftersun', 2022, 'Charlotte Wells', 101, '/4jdduww9j5RyzO4ITRcuBFhqNN1.jpg', '/evKz85EKouVbIr51zy5fOtpNRPg.jpg', null),
		(258480, 'Carol', 2015, 'Todd Haynes', 118, '/2giW19Qb8Lmyd5XCyVU2avABvhZ.jpg', '/cJeled7EyPdur6TnCA5GYg0UVna.jpg', null),
		(949, 'Heat', 1995, 'Michael Mann', 170, '/uI22JkEMediWyiRqhllNqeeGtW0.jpg', '/umSVjVdbVwtx5ryCA2QXL44Durm.jpg', null),
		(1538, 'Collateral', 2004, 'Michael Mann', 120, '/qVzmXKKOTtd3szkiCheCNrfa394.jpg', '/nV5316WUsVij8sVXLCF1g7TFitg.jpg', null),
		(11524, 'Thief', 1981, 'Michael Mann', 123, '/3pYudqkEC8rkjqpBw8pqoLUtGHe.jpg', '/bpjRGwfYJ71bU0hNhLIz7g3t6Oy.jpg', 'red'),
		(149, 'Akira', 1988, 'Katsuhiro Otomo', 124, '/fK40VGYIm7hmKrLJ26fgPQU0qRG.jpg', '/neZ0ykEsPqxamsX6o5QNUFILQrz.jpg', null),
		(10494, 'Perfect Blue', 1998, 'Satoshi Kon', 82, '/mHG7dpLb0ZScSY3LpP443IHRmjy.jpg', '/6WTiOCfDPP8XV4jqfloiVWf7KHq.jpg', null),
		(4977, 'Paprika', 2006, 'Satoshi Kon', 90, '/3fgcEjBNrhstYgPlG1c8WT7UpIN.jpg', '/nHJljo2Pi7XimYEgV9hvRchQWmg.jpg', 'red'),
		(129, 'Spirited Away', 2001, 'Hayao Miyazaki', 125, '/dyJvKsNs2KP8qQnAXbRwDjblViy.jpg', '/jUo8cNmU400WtZiJss45HNXlQ2e.jpg', null),
		(496243, 'Parasite', 2019, 'Bong Joon Ho', 133, '/TU9NIjwzjoKPwQHoHshkFcQUCG.jpg', '/7IiTTgloJzvGI1TAYymCfbfl3vT.jpg', null),
		(11423, 'Memories of Murder', 2003, 'Bong Joon Ho', 131, '/6Kn6qW3an3DkPl3MahWemTzrjCt.jpg', '/jcgUjx1QcupGzjntTVlnQ15lHqy.jpg', null),
		(491584, 'Burning', 2018, 'Lee Chang-dong', 148, '/qQEt2FqF8McryFBNX30dyDJKiEK.jpg', '/kXiF80o74fE9gf3Utf9moAI7ar0.jpg', null),
		(290098, 'The Handmaiden', 2016, 'Park Chan-wook', 145, '/2b3RNXF7ca9bgX8FrjRBYfLnNQC.jpg', '/dLlH4aNHdnmf62umnInL8xPlPzw.jpg', null),
		(273248, 'The Hateful Eight', 2015, 'Quentin Tarantino', 188, '/7gfDVfaw0VaIkUGiEH13o3TIC7A.jpg', '/jIywvdPjia2t3eKYbjVTcwBQlG8.jpg', null),
		(335, 'Once Upon a Time in the West', 1968, 'Sergio Leone', 166, '/u5IhDThM1SClL4pkCUp8hOmsDQJ.jpg', '/qbYgqOczabWNn2XKwgMtVrntD6P.jpg', null),
		(6977, 'No Country for Old Men', 2007, 'Joel Coen, Ethan Coen', 122, '/fCCvn3xsG29TGKJPvZgTRppsDgk.jpg', '/6d5XOczc226jECq0LIX0siKtgHR.jpg', null),
		(153, 'Lost in Translation', 2003, 'Sofia Coppola', 102, '/6ITVHoipvxAS8luzKtHTbPaHLtT.jpg', '/3jCLmYDIIiSMPujbwygNpqdpM8N.jpg', null),
		(179144, 'The Great Beauty', 2013, 'Paolo Sorrentino', 142, '/4T5d7KGrpx3BTDq9IKm6KpMeeNp.jpg', '/7suf0vaQfv5E7X1GVh4HJwK90yo.jpg', null),
		(370755, 'Paterson', 2016, 'Jim Jarmusch', 118, '/5Bk7kYSKAuNrxI5BXpDqlsln2P0.jpg', '/AuJ1ZlfqwuAr9H5Qr1U9KILylse.jpg', null),
		(76, 'Before Sunrise', 1995, 'Richard Linklater', 101, '/qA2TyqPldTtoTVY3LKrNIG5g6bH.jpg', '/kf1Jb1c2JAOqjuzA3H4oDM263uB.jpg', null),
		(1398, 'Stalker', 1979, 'Andrei Tarkovsky', 162, '/6yrbWzzrPp7pwz6zHdifspJk8t3.jpg', '/1qhOyf5C4s9ZdvY8d5JDx9DFMeT.jpg', 'ink'),
		(593, 'Solaris', 1972, 'Andrei Tarkovsky', 167, '/jZv1u7uzpOE5JOc2MmrvPUZWoyb.jpg', '/pgqj7QoBPWFLLKtLEpPmFYFRMgB.jpg', null),
		(62, '2001: A Space Odyssey', 1968, 'Stanley Kubrick', 149, '/w5IDXtifKntw0ajv2co7jFlTQDM.jpg', '/ve72VxNqjGM69Uky4WTo2bK6rfq.jpg', null),
		(97370, 'Under the Skin', 2014, 'Jonathan Glazer', 108, '/eS5OdKN3kRZXQbWRSSCJ4Gh0z26.jpg', '/55wmcXJIDYITr7JDijJTdvwSaAv.jpg', null),
		(271714, 'Love & Mercy', 2015, 'Bill Pohlad', 120, '/l19ruhwCLotkG5wTcelrqVvmPX8.jpg', '/4jn0hDsl6lsv4qEc7aiLlgbaIjo.jpg', null),
		(167810, 'Lost River', 2015, 'Ryan Gosling', 95, '/AsdzgRhMkJzxviUsdhCgU6EszvV.jpg', '/z00sPSV2Fue6tDPAhtn1mehOHc2.jpg', null),
		(64690, 'Drive', 2011, 'Nicolas Winding Refn', 100, '/hoyAALgfmjMEK7O1wZ4r8wT91RP.jpg', '/602vevIURmpDfzbnv5Ubi6wIkQm.jpg', null),
		(244786, 'Whiplash', 2014, 'Damien Chazelle', 107, '/fRGxZuo7jJUWQsVg9PREb98Aclp.jpg', '/7fn624j5lj3xTme2SgiLCeuedmO.jpg', null),
		(9428, 'The Royal Tenenbaums', 2001, 'Wes Anderson', 110, '/cbuX448RKetr5Y5cZkmJEfu3xji.jpg', '/nG7hZJn7wQTSDCQT39Gy3s3tbrp.jpg', null),
		(11545, 'Rushmore', 1998, 'Wes Anderson', 93, '/m6AI69LyhJu4o7auQNTmjyMHBVT.jpg', '/hSJ6swahAuZ8wM96lHDTwQPXUvZ.jpg', null),
		(13685, 'Bottle Rocket', 1996, 'Wes Anderson', 91, '/yTDwyUEYHZTK35z7Iyp4QHxvVj9.jpg', '/6E7mJ5wpzTFbYFbJvTzzZ8Til9C.jpg', null),
		(843, 'In the Mood for Love', 2000, 'Wong Kar-wai', 99, '/ffQFnAUm2Uu4RU0nijpjPRf9TBT.jpg', '/8BgGbbWiLNhPtkMkN0gGTnbtvBv.jpg', null),
		(376867, 'Moonlight', 2016, 'Barry Jenkins', 112, '/jm1oD3eB08LImSwL1LrzF9AJQ5b.jpg', '/qLnfEmPrDjJfPyyddLJPkXmshkp.jpg', null),
		(11645, 'Ran', 1985, 'Akira Kurosawa', 160, '/vxEfLEdPbUJW8ZD9ymGQ6ZJzuyf.jpg', '/dGgiXMWDcS5aJTBEFu7bmaQPNox.jpg', null),
		(335984, 'Blade Runner 2049', 2017, 'Denis Villeneuve', 164, '/gNdLJU9TxrpGx4dkZidjys3fyy0.jpg', '/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg', null),
		(872, 'Singin'' in the Rain', 1952, 'Gene Kelly, Stanley Donen', 103, '/6qOyw4yfzbzTp5YsCX26C28Do0S.jpg', '/jDNkVrNtVeTdctYdUUgEHNl7VnM.jpg', null),
		(981, 'The Philadelphia Story', 1940, 'George Cukor', 113, '/xQcZeezcuaQ59yLJn6pBTRhOqFG.jpg', '/dKUubjvxO78XDts6VP1Ggcp4R9O.jpg', null),
		(239, 'Some Like It Hot', 1959, 'Billy Wilder', 123, '/sv2VnbZmgy2rkrtkA2nz7rzH0VK.jpg', '/hVIKyTK13AvOGv7ICmJjK44DTzp.jpg', 'teal'),
		(804, 'Roman Holiday', 1953, 'William Wyler', 119, '/gzRISGjiDMj4xqYE9ES2KNIXxpo.jpg', '/8lI9dmz1RH20FAqltkGelY1v4BE.jpg', null),
		(289, 'Casablanca', 1943, 'Michael Curtiz', 102, '/87wqeMeUeMRLjsE1IWNKJcPlpuC.jpg', '/lGCEKlJo2CnWydQj7aamY7s1S7Q.jpg', null),
		(567, 'Rear Window', 1954, 'Alfred Hitchcock', 113, '/5bN06p5OwRUEqcfrtNs5egV16yb.jpg', '/ILVF0eJxHMddjxeQhswFtpMtqx.jpg', null),
		(844, '2046', 2004, 'Wong Kar-wai', 128, '/8ASGDbVRdK0UX71fV7oknkquS7k.jpg', '/jIN65qw0Giplo4CshzMrxz204Wn.jpg', null),
		(18311, 'Days of Being Wild', 1990, 'Wong Kar-wai', 94, '/4TvipgMIlm0Pvk3mCICAodsKP6m.jpg', '/rf20PpEshh1sLqAK7CVMlscSJHX.jpg', null);

	-- Not on TMDB: no still, so the UI falls back to a TypeCard.
	insert into public.movies (title, year, tone) values ('Super 8 Summer, 1987', 1987, 'ink');

	-- Clubs, members, seasons --------------------------------------------------

	insert into public.clubs (id, name, invite_code, timezone, screening_weekday, screening_time, default_location, voting_hours, created_by, created_at) values
		(club_a, 'THE Movie Club', 'MOVIECLUB', tz_a, 5, '20:00', 'Tyler''s place', 48,
			'00000000-0000-4000-a000-000000000001', ((last_friday - 92) + time '19:05') at time zone tz_a),
		(club_b, 'Sunday Matinee', 'MATINEE', tz_b, 0, '14:00', 'Maya''s living room', 72,
			'00000000-0000-4000-a000-000000000002', ((last_sunday - 40) + time '11:00') at time zone tz_b);

	-- `npm run seed:assets` uploads the sample chart (supabase/seed/assets) to the local stack.
	update public.clubs set org_chart_path = 'clubs/' || club_a || '/org-chart.png' where id = club_a;

	-- THE Movie Club rotation was shuffled: Sam is next after Tyler's open ballot.
	insert into public.club_members (club_id, user_id, role, joined_at, rotation_position, club_title)
	select club_a, p.id, m.role, p.created, m.position, m.title
	from (values
		('sam', 1, 'member', null),
		('jules', 2, 'member', null),
		('ana', 3, 'member', null),
		('ben', 4, 'member', null),
		('cleo', 5, 'member', null),
		('dev', 6, 'member', null),
		('eli', 7, 'member', null),
		('fran', 8, 'member', null),
		('gus', 9, 'member', null),
		('maya', 10, 'member', 'Head of Snacks'),
		('tyler', 11, 'admin', 'Movie Tzar')
	) as m(handle, position, role, title)
	join seed_people p on p.handle = m.handle;

	insert into public.club_members (club_id, user_id, role, joined_at, rotation_position)
	select club_b, p.id, m.role, ((last_sunday - 40) + m.joined_at) at time zone tz_b, m.position
	from (values
		('maya', 1, 'admin', time '11:00'),
		('tyler', 2, 'member', time '15:00'),
		('eli', 3, 'member', time '16:30'),
		('fran', 4, 'member', time '18:45')
	) as m(handle, position, role, joined_at)
	join seed_people p on p.handle = m.handle;

	insert into public.seasons (id, club_id, name, start_date, end_date, attendance_tracked) values
		(season_1, club_a, 'Season 1', last_friday - 84, last_friday - 49, true),
		(season_2, club_a, 'Season 2', last_friday - 48, null, true);

	-- Past ballots and screenings ---------------------------------------------
	-- votes: handle -> option number (1-based). rsvps: handle -> status.

	create temporary table seed_ballots (
		club_id uuid not null,
		seq integer not null,
		nominator text not null,
		films text[] not null,
		winner integer not null,
		votes jsonb not null,
		rsvps jsonb not null default '{}',
		note text,
		primary key (club_id, seq)
	);

	insert into seed_ballots (club_id, seq, nominator, films, winner, votes, rsvps, note) values
		(club_a, 1, 'maya', array['The Grand Budapest Hotel', 'Moonrise Kingdom', 'Fantastic Mr. Fox', 'The Royal Tenenbaums'], 1,
			'{"tyler": 1, "maya": 1, "sam": 2, "jules": 1, "ana": 3, "ben": 1, "cleo": 2, "dev": 4, "eli": 1}', '{}',
			'Starting easy. Symmetry, pastels, one dead cat.'),
		(club_a, 2, 'tyler', array['Chungking Express', 'Fallen Angels', 'Days of Being Wild'], 1,
			'{"tyler": 1, "maya": 1, "sam": 2, "jules": 1, "ana": 1, "ben": 3, "cleo": 2, "dev": 1}', '{}',
			'Three from Wong Kar-wai. Pick your favorite kind of heartbreak.'),
		(club_a, 3, 'sam', array['Alien', 'The Thing', 'Jaws'], 2,
			'{"maya": 1, "sam": 2, "jules": 3, "ana": 2, "ben": 2, "cleo": 1, "eli": 2}', '{}', null),
		-- Tie (3-3) broken by the nominator.
		(club_a, 4, 'jules', array['Portrait of a Lady on Fire', 'Carol', 'Past Lives', 'Aftersun'], 4,
			'{"tyler": 1, "maya": 4, "sam": 1, "jules": 4, "ana": 2, "ben": 1, "cleo": 4, "dev": 3, "eli": 3, "fran": 2}', '{}',
			'All four made me cry. Choose wisely.'),
		(club_a, 5, 'ana', array['Heat', 'Collateral', 'Thief'], 1,
			'{"tyler": 1, "maya": 2, "sam": 1, "jules": 1, "ana": 1, "ben": 3, "cleo": 2, "dev": 1, "fran": 1}', '{}', null),
		(club_a, 6, 'ben', array['Akira', 'Perfect Blue', 'Paprika', 'Spirited Away'], 2,
			'{"tyler": 2, "maya": 4, "sam": 1, "jules": 2, "ana": 2, "ben": 2, "cleo": 3, "dev": 1, "eli": 4, "fran": 2}', '{}', null),
		(club_a, 7, 'cleo', array['Parasite', 'Memories of Murder', 'Burning', 'The Handmaiden'], 2,
			'{"tyler": 2, "maya": 2, "sam": 1, "jules": 4, "ana": 2, "ben": 3, "cleo": 2, "dev": 1, "eli": 2, "fran": 4, "gus": 1}', '{}', null),
		(club_a, 8, 'dev', array['Stalker', 'Solaris', '2001: A Space Odyssey', 'Under the Skin'], 1,
			'{"tyler": 1, "maya": 3, "sam": 1, "jules": 4, "ana": 1, "ben": 1, "cleo": 2, "dev": 1, "gus": 3}', '{}',
			'Bring coffee.'),
		(club_a, 9, 'eli', array['Singin'' in the Rain', 'The Philadelphia Story', 'Some Like It Hot', 'Roman Holiday'], 3,
			'{"tyler": 3, "maya": 3, "sam": 1, "jules": 3, "ana": 4, "ben": 3, "cleo": 2, "dev": 3, "eli": 3, "fran": 1, "gus": 1}',
			'{"tyler": "going", "maya": "going", "jules": "going", "ana": "going", "ben": "going", "cleo": "going", "dev": "going", "eli": "going", "fran": "going", "gus": "maybe", "sam": "cant"}',
			null),
		(club_a, 10, 'fran', array['Lost in Translation', 'The Great Beauty', 'Paterson', 'Before Sunrise'], 2,
			'{"tyler": 2, "maya": 1, "sam": 2, "jules": 2, "ana": 3, "ben": 1, "cleo": 2, "eli": 4, "fran": 2, "gus": 2}',
			'{"tyler": "going", "maya": "going", "sam": "going", "jules": "going", "ana": "going", "cleo": "going", "eli": "going", "fran": "going", "gus": "going", "ben": "cant", "dev": "cant"}',
			'Cities at night, people who can''t sleep.'),
		(club_a, 11, 'gus', array['Drive', 'Whiplash', 'Lost River', 'Love & Mercy'], 1,
			'{"tyler": 1, "maya": 2, "sam": 1, "jules": 4, "ana": 1, "ben": 1, "cleo": 2, "dev": 1, "eli": 3, "fran": 2, "gus": 1}',
			'{"tyler": "going", "maya": "going", "sam": "going", "ana": "going", "ben": "going", "cleo": "going", "dev": "going", "eli": "going", "gus": "going", "jules": "maybe", "fran": "cant"}',
			null),
		(club_a, 12, 'maya', array['The Hateful Eight', 'Once Upon a Time in the West', 'No Country for Old Men', 'Arrival'], 3,
			'{"tyler": 3, "maya": 2, "sam": 3, "jules": 4, "ana": 3, "ben": 1, "cleo": 3, "dev": 2, "fran": 4, "gus": 3}',
			'{"tyler": "going", "maya": "going", "sam": "going", "jules": "going", "ana": "going", "ben": "going", "cleo": "going", "dev": "going", "fran": "going", "gus": "going", "eli": "cant"}',
			'Long coats, longer silences.'),
		(club_b, 1, 'maya', array['Casablanca', 'Rear Window', 'Roman Holiday'], 1,
			'{"maya": 1, "tyler": 1, "eli": 2, "fran": 1}', '{}', null),
		(club_b, 2, 'tyler', array['Rushmore', 'Bottle Rocket', 'The Philadelphia Story'], 1,
			'{"maya": 3, "tyler": 1, "eli": 1, "fran": 2}', '{}', null),
		(club_b, 3, 'eli', array['Super 8 Summer, 1987', 'Rear Window', 'Singin'' in the Rain'], 1,
			'{"maya": 1, "tyler": 1, "eli": 1, "fran": 3}',
			'{"maya": "going", "tyler": "going", "eli": "going", "fran": "cant"}',
			'My grandfather''s home movies. Or Hitchcock, if you insist.');

	for b in select * from seed_ballots order by club_id, seq loop
		if b.club_id = club_a then
			v_tz := tz_a;
			v_date := last_friday - 7 * (12 - b.seq);
			v_sent := ((v_date - 4) + time '10:00') at time zone v_tz;
			v_closes := ((v_date - 1) + time '18:00') at time zone v_tz;
			v_screening := (v_date + time '20:00') at time zone v_tz;
		else
			v_tz := tz_b;
			v_date := last_sunday - 14 * (3 - b.seq);
			v_sent := ((v_date - 5) + time '10:00') at time zone v_tz;
			v_closes := ((v_date - 2) + time '18:00') at time zone v_tz;
			v_screening := (v_date + time '14:00') at time zone v_tz;
		end if;

		insert into public.polls (club_id, question, note, created_at, closes_at, closed_at, closing_reminder_sent_at, active, nominator_id)
		select
			b.club_id,
			case when b.club_id = club_a then 'What are we watching Friday?' else 'What are we watching Sunday?' end,
			b.note,
			v_sent,
			v_closes,
			v_closes,
			v_closes - interval '24 hours',
			false,
			p.id
		from seed_people p
		where p.handle = b.nominator
		returning id into v_poll;

		insert into public.poll_options (poll_id, text, movie_id, position, created_at)
		select v_poll, m.title, m.id, (f.ord - 1)::integer, v_sent
		from unnest(b.films) with ordinality as f(title, ord)
		join public.movies m on m.title = f.title;

		insert into public.poll_votes (poll_id, poll_option_id, user_id, cast_at)
		select v_poll, o.id, p.id, v_sent + (row_number() over (order by p.id)) * interval '3 hours'
		from jsonb_each_text(b.votes) as v(handle, option_number)
		join seed_people p on p.handle = v.handle
		join public.poll_options o on o.poll_id = v_poll and o.position = v.option_number::integer - 1;

		select o.id into strict v_winner
		from public.poll_options o
		where o.poll_id = v_poll and o.position = b.winner - 1;

		update public.polls set winning_option_id = v_winner where id = v_poll;

		insert into public.club_sessions (club_id, date, season_id, poll_id, winning_movie_id, screening_at, location, created_at)
		select
			b.club_id,
			v_date,
			case when b.club_id = club_a then (case when b.seq <= 5 then season_1 else season_2 end) end,
			v_poll,
			o.movie_id,
			v_screening,
			(select c.default_location from public.clubs c where c.id = b.club_id),
			v_sent
		from public.poll_options o
		where o.id = v_winner;

		insert into public.rsvps (session_id, user_id, status, updated_at)
		select s.id, p.id, r.status, v_closes + (row_number() over (order by p.id)) * interval '20 minutes'
		from jsonb_each_text(b.rsvps) as r(handle, status)
		join seed_people p on p.handle = r.handle
		join public.club_sessions s on s.poll_id = v_poll;
	end loop;

	-- The open ballot: Tyler's picks, 6 of 11 voted, closes in about two days.

	v_screening := private.next_screening_at(tz_a, 5::smallint, time '20:00', v_open_closes);

	insert into public.polls (club_id, question, note, created_at, closes_at, active, nominator_id)
	values (
		club_a,
		'What are we watching ' || to_char(v_screening at time zone tz_a, 'FMDay') || '?',
		'Two I''ve seen ten times, two I''m embarrassed I haven''t.',
		v_open_created,
		v_open_closes,
		true,
		'00000000-0000-4000-a000-000000000001'
	)
	returning id into v_open_poll;

	insert into public.poll_options (poll_id, text, movie_id, position, created_at)
	select v_open_poll, m.title, m.id, (f.ord - 1)::integer, v_open_created
	from unnest(array['In the Mood for Love', 'Moonlight', 'Ran', 'Blade Runner 2049']) with ordinality as f(title, ord)
	join public.movies m on m.title = f.title;

	insert into public.poll_votes (poll_id, poll_option_id, user_id, cast_at)
	select v_open_poll, o.id, p.id, v_open_created + (row_number() over (order by p.id)) * interval '2 hours'
	from jsonb_each_text('{"maya": 1, "jules": 1, "cleo": 1, "ana": 2, "dev": 2, "ben": 3}'::jsonb) as v(handle, option_number)
	join seed_people p on p.handle = v.handle
	join public.poll_options o on o.poll_id = v_open_poll and o.position = v.option_number::integer - 1;

	insert into public.club_sessions (club_id, date, season_id, poll_id, screening_at, location, created_at)
	values (club_a, (v_screening at time zone tz_a)::date, season_2, v_open_poll, v_screening, 'Tyler''s place', v_open_created);

	insert into public.rsvps (session_id, user_id, status, updated_at)
	select s.id, p.id, r.status, v_open_created + interval '3 hours'
	from jsonb_each_text('{"maya": "going", "jules": "going", "eli": "maybe"}'::jsonb) as r(handle, status)
	join seed_people p on p.handle = r.handle
	join public.club_sessions s on s.poll_id = v_open_poll;

	-- Sleep log, reviews, watchlists -------------------------------------------

	insert into public.sleep_log (session_id, user_id, logged_by, created_at)
	select s.id, asleep.id, logger.id, s.screening_at + interval '2 hours'
	from (values (5, 'dev', 'tyler'), (8, 'ben', 'cleo'), (11, 'eli', 'maya')) as l(reel, asleep, logger)
	join public.club_sessions s on s.club_id = club_a and s.reel_number = l.reel
	join seed_people asleep on asleep.handle = l.asleep
	join seed_people logger on logger.handle = l.logger;

	insert into public.reviews (user_id, movie_id, rating, body, watched_on, source, source_url, created_at)
	select p.id, m.id, r.rating, r.body, s.date, 'letterboxd', r.url, (s.date + 1 + time '09:00') at time zone tz_a
	from (values
		('tyler', 7, 'Memories of Murder', 4.5, 'That last look into the camera is still following me around.',
			'https://letterboxd.com/mc_local_tyler/film/memories-of-murder/'),
		('tyler', 10, 'The Great Beauty', 4.0, 'Rome at four in the morning. Every party ends on a staircase.',
			'https://letterboxd.com/mc_local_tyler/film/the-great-beauty/'),
		('maya', 9, 'Some Like It Hot', 5.0, 'Nobody''s perfect. This one gets close.',
			'https://letterboxd.com/mc_local_maya/film/some-like-it-hot/'),
		('sam', 3, 'The Thing', 4.0, 'Paranoia, in a parka.',
			'https://letterboxd.com/mc_local_sam/film/the-thing/')
	) as r(handle, reel, title, rating, body, url)
	join seed_people p on p.handle = r.handle
	join public.movies m on m.title = r.title
	join public.club_sessions s on s.club_id = club_a and s.reel_number = r.reel;

	insert into public.watchlist_items (user_id, movie_id, added_on)
	select p.id, m.id, current_date - w.days_ago
	from (values
		('tyler', 'Happy Together', 40),
		('tyler', '2046', 12),
		('sam', 'Rear Window', 70),
		('sam', 'Spirited Away', 33),
		('sam', 'Paprika', 33),
		('sam', 'Casablanca', 9),
		('sam', 'Bottle Rocket', 4)
	) as w(handle, title, days_ago)
	join seed_people p on p.handle = w.handle
	join public.movies m on m.title = w.title;

	-- Notifications (payloads match the RPCs) ----------------------------------

	-- Open ballot: everyone but the nominator; read by those who already voted.
	insert into public.notifications (user_id, club_id, kind, payload, created_at, read_at)
	select
		m.user_id,
		club_a,
		'ballot_open',
		private.ballot_payload(v_open_poll) || jsonb_build_object('film_count', 4, 'club_name', 'THE Movie Club'),
		v_open_created,
		(select v.cast_at from public.poll_votes v where v.poll_id = v_open_poll and v.user_id = m.user_id)
	from public.club_members m
	where m.club_id = club_a and m.active and m.user_id <> '00000000-0000-4000-a000-000000000001';

	-- Reel 12's winner; Tyler and Gus have not opened it.
	insert into public.notifications (user_id, club_id, kind, payload, created_at, read_at)
	select
		m.user_id,
		club_a,
		'winner',
		private.ballot_payload(p.id) || jsonb_build_object(
			'option_id', p.winning_option_id,
			'movie_id', s.winning_movie_id,
			'movie_title', mv.title,
			'tie_broken', false,
			'club_name', 'THE Movie Club'
		),
		p.closed_at,
		case when m.user_id in ('00000000-0000-4000-a000-000000000001', '00000000-0000-4000-a000-000000000011')
			then null else p.closed_at + interval '1 hour' end
	from public.club_sessions s
	join public.polls p on p.id = s.poll_id
	join public.movies mv on mv.id = s.winning_movie_id
	join public.club_members m on m.club_id = s.club_id and m.active
	where s.club_id = club_a and s.reel_number = 12;

	-- Tyler was up after reel 12.
	insert into public.notifications (user_id, club_id, kind, payload, created_at, read_at)
	select
		'00000000-0000-4000-a000-000000000001',
		club_a,
		'your_turn',
		jsonb_build_object('previous_poll_id', p.id, 'previous_reel_number', s.reel_number, 'club_name', 'THE Movie Club'),
		p.closed_at,
		v_open_created - interval '1 hour'
	from public.club_sessions s
	join public.polls p on p.id = s.poll_id
	where s.club_id = club_a and s.reel_number = 12;

	-- Sunday Matinee's last winner; unread for Tyler and Fran.
	insert into public.notifications (user_id, club_id, kind, payload, created_at, read_at)
	select
		m.user_id,
		club_b,
		'winner',
		private.ballot_payload(p.id) || jsonb_build_object(
			'option_id', p.winning_option_id,
			'movie_id', s.winning_movie_id,
			'movie_title', mv.title,
			'tie_broken', false,
			'club_name', 'Sunday Matinee'
		),
		p.closed_at,
		case when m.user_id in ('00000000-0000-4000-a000-000000000001', '00000000-0000-4000-a000-000000000010')
			then null else p.closed_at + interval '2 hours' end
	from public.club_sessions s
	join public.polls p on p.id = s.poll_id
	join public.movies mv on mv.id = s.winning_movie_id
	join public.club_members m on m.club_id = s.club_id and m.active
	where s.club_id = club_b and s.reel_number = 3;

	drop table seed_ballots;
	drop table seed_people;
end;
$seed$;
