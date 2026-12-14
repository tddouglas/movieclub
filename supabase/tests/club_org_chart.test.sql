-- Club org charts (20261214000000_club_org_chart.sql). Run with `supabase test db`.
-- Self-contained: builds its own users and clubs and rolls back.
--
-- o1 is the admin of Chart Club, o2 a member and o3 a member who gets removed.
-- o4 is the admin of Other Club, o5 is in no club.

begin;
create extension if not exists pgtap with schema extensions;

select plan(16);

-- Fixtures (as postgres) -------------------------------------------------------

insert into auth.users (id, email, raw_user_meta_data) values
	('00000000-0000-4000-5000-000000000001', 'o1@orgchart.test', '{"display_name": "O1"}'),
	('00000000-0000-4000-5000-000000000002', 'o2@orgchart.test', '{"display_name": "O2"}'),
	('00000000-0000-4000-5000-000000000003', 'o3@orgchart.test', '{"display_name": "O3"}'),
	('00000000-0000-4000-5000-000000000004', 'o4@orgchart.test', '{"display_name": "O4"}'),
	('00000000-0000-4000-5000-000000000005', 'o5@orgchart.test', '{"display_name": "O5"}');

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000001", "role": "authenticated"}';
do $$
declare
	v_club public.clubs := public.create_club('Chart Club');
begin
	perform set_config('t.club', v_club.id::text, true);
	perform set_config('t.code', v_club.invite_code, true);
end;
$$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000002", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code')); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000003", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code')); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000004", "role": "authenticated"}';
do $$ begin perform set_config('t.other', (public.create_club('Other Club')).id::text, true); end; $$;

reset role;
do $$
begin
	perform set_config('t.chart', 'clubs/' || current_setting('t.club') || '/org-chart.png', true);
	perform set_config('t.other_chart', 'clubs/' || current_setting('t.other') || '/org-chart.webp', true);
end;
$$;
insert into storage.objects (bucket_id, name) values
	('assets', current_setting('t.chart')),
	('assets', 'clubs/' || current_setting('t.club') || '/draft.png'),
	('assets', current_setting('t.other_chart')),
	('assets', 'movieclub_orgchart.png');

-- The path ------------------------------------------------------------------------

select is(
	(select org_chart_path from public.clubs where id = current_setting('t.club')::uuid),
	null,
	'a new club has no org chart'
);
select throws_ok(
	$$ update public.clubs set org_chart_path = current_setting('t.other_chart')
		where id = current_setting('t.club')::uuid $$,
	'23514', null,
	'a club cannot point at another club''s chart'
);
select throws_ok(
	$$ update public.clubs set org_chart_path = 'movieclub_orgchart.png'
		where id = current_setting('t.club')::uuid $$,
	'23514', null,
	'nor at a file outside its own folder'
);
select lives_ok(
	$$ update public.clubs set org_chart_path = current_setting('t.chart')
		where id = current_setting('t.club')::uuid $$,
	'the service role sets the club''s chart'
);
update public.clubs set org_chart_path = current_setting('t.other_chart')
	where id = current_setting('t.other')::uuid;

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000001", "role": "authenticated"}';
select throws_ok(
	$$ update public.clubs set org_chart_path = null where id = current_setting('t.club')::uuid $$,
	'42501', null,
	'an admin cannot change the path directly'
);

-- Who can read it -----------------------------------------------------------------

select is(
	(select count(*)::integer from storage.objects where bucket_id = 'assets' and name = current_setting('t.chart')),
	1,
	'the admin can read the club''s chart'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000002", "role": "authenticated"}';
select is(
	(select org_chart_path from public.clubs where id = current_setting('t.club')::uuid),
	current_setting('t.chart'),
	'a member sees that the club has a chart'
);
select is(
	(select array_agg(name order by name) from storage.objects where bucket_id = 'assets'),
	array[current_setting('t.chart')],
	'a member can read the club''s chart and nothing else in assets'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000004", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'assets' and name = current_setting('t.chart')),
	0,
	'a member of another club cannot read it'
);
select is(
	(select array_agg(name order by name) from storage.objects where bucket_id = 'assets'),
	array[current_setting('t.other_chart')],
	'but reads their own club''s chart'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000005", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'assets'),
	0,
	'someone in no club reads nothing in assets'
);

set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000003", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'assets' and name = current_setting('t.chart')),
	1,
	'a member reads the chart before being removed'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000001", "role": "authenticated"}';
do $$
begin
	perform public.update_member(current_setting('t.club')::uuid, '00000000-0000-4000-5000-000000000003', 'member', false, null);
end;
$$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000003", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'assets'),
	0,
	'a removed member cannot read it'
);

reset role;
set local role anon;
set local request.jwt.claims to '{"role": "anon"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'assets'),
	0,
	'anon reads nothing in assets'
);

-- Members still cannot write to assets.
set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-5000-000000000002", "role": "authenticated"}';
select throws_ok(
	$$ insert into storage.objects (bucket_id, name, owner_id)
		values ('assets', 'clubs/' || current_setting('t.club') || '/org-chart.jpg', '00000000-0000-4000-5000-000000000002') $$,
	'42501', null,
	'a member cannot upload a chart'
);
update storage.objects set name = 'clubs/' || current_setting('t.club') || '/org-chart.jpg'
	where bucket_id = 'assets' and name = current_setting('t.chart');
reset role;
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'assets' and name = current_setting('t.chart')),
	1,
	'or rename the readable one'
);

select * from finish();
rollback;
