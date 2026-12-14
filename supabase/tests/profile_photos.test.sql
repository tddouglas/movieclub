-- Profile photos: the storage policies and set_my_headshot / clear_my_headshot.
-- Run with `supabase test db`. Self-contained: builds its own users and clubs and rolls back.
--
-- p1 owns the photo, p2 shares a club with p1, p3 is in no club and p4 is in another club.
-- Files live at <user id>/<file> in the headshots bucket.

begin;
create extension if not exists pgtap with schema extensions;

select plan(38);

-- Fixtures (as postgres) -------------------------------------------------------

insert into auth.users (id, email, raw_user_meta_data) values
	('00000000-0000-4000-9000-0000000000b1', 'p1@photos.test', '{"display_name": "P1"}'),
	('00000000-0000-4000-9000-0000000000b2', 'p2@photos.test', '{"display_name": "P2"}'),
	('00000000-0000-4000-9000-0000000000b3', 'p3@photos.test', '{"display_name": "P3"}'),
	('00000000-0000-4000-9000-0000000000b4', 'p4@photos.test', '{"display_name": "P4"}');

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b1", "role": "authenticated"}';
do $$ begin perform set_config('t.code', (public.create_club('Photo Club')).invite_code, true); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b2", "role": "authenticated"}';
do $$ begin perform public.join_club(current_setting('t.code')); end; $$;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b4", "role": "authenticated"}';
do $$ begin perform public.create_club('Other Club'); end; $$;

-- A file p2 uploaded earlier, to try the other members' paths against.
reset role;
insert into storage.objects (bucket_id, name, owner_id, metadata) values
	('headshots', '00000000-0000-4000-9000-0000000000b2/theirs.jpg', '00000000-0000-4000-9000-0000000000b2',
		'{"mimetype": "image/jpeg", "size": 50000}');

-- Policies: a member manages only their own folder -----------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b1", "role": "authenticated"}';

select lives_ok(
	$$ insert into storage.objects (bucket_id, name, owner_id, metadata)
		values ('headshots', '00000000-0000-4000-9000-0000000000b1/first.jpg', '00000000-0000-4000-9000-0000000000b1',
			'{"mimetype": "image/jpeg", "size": 50000}') $$,
	'a member can add a file to their own folder'
);
select throws_ok(
	$$ insert into storage.objects (bucket_id, name, owner_id, metadata)
		values ('headshots', '00000000-0000-4000-9000-0000000000b2/planted.jpg', '00000000-0000-4000-9000-0000000000b1',
			'{"mimetype": "image/jpeg", "size": 50000}') $$,
	'42501', null,
	'but not to another member''s folder'
);
select throws_ok(
	$$ insert into storage.objects (bucket_id, name, owner_id, metadata)
		values ('headshots', 'loose.jpg', '00000000-0000-4000-9000-0000000000b1',
			'{"mimetype": "image/jpeg", "size": 50000}') $$,
	'42501', null,
	'or to the top of the bucket'
);
select throws_ok(
	$$ insert into storage.objects (bucket_id, name, owner_id, metadata)
		values ('assets', '00000000-0000-4000-9000-0000000000b1/first.jpg', '00000000-0000-4000-9000-0000000000b1',
			'{"mimetype": "image/jpeg", "size": 50000}') $$,
	'42501', null,
	'or to another bucket'
);
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name like '00000000-0000-4000-9000-0000000000b1/%'),
	1,
	'a member can read their own folder, even before a profile points at the file'
);
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name like '00000000-0000-4000-9000-0000000000b2/%'),
	0,
	'but not another member''s folder'
);

-- Updates and deletes that touch no row are not errors; count what they changed.
-- (storage blocks plain SQL deletes unless this setting is on; the Storage API sets it.)
do $$
declare
	n integer;
begin
	update storage.objects set user_metadata = '{"edited": true}'
	where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/first.jpg';
	get diagnostics n = row_count;
	perform set_config('t.own_updated', n::text, true);

	update storage.objects set user_metadata = '{"edited": true}'
	where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b2/theirs.jpg';
	get diagnostics n = row_count;
	perform set_config('t.other_updated', n::text, true);

	perform set_config('storage.allow_delete_query', 'true', true);
	insert into storage.objects (bucket_id, name, owner_id, metadata)
	values ('headshots', '00000000-0000-4000-9000-0000000000b1/scratch.jpg', '00000000-0000-4000-9000-0000000000b1',
		'{"mimetype": "image/jpeg", "size": 1}');
	delete from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/scratch.jpg';
	get diagnostics n = row_count;
	perform set_config('t.own_deleted', n::text, true);

	delete from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b2/theirs.jpg';
	get diagnostics n = row_count;
	perform set_config('t.other_deleted', n::text, true);
end;
$$;
select is(current_setting('t.own_updated')::integer, 1, 'a member can update a file in their own folder');
select is(current_setting('t.other_updated')::integer, 0, 'but not one in another member''s folder');
select is(current_setting('t.own_deleted')::integer, 1, 'a member can delete a file in their own folder');
select is(current_setting('t.other_deleted')::integer, 0, 'but not one in another member''s folder');

-- set_my_headshot ---------------------------------------------------------------

select is(
	public.set_my_headshot('00000000-0000-4000-9000-0000000000b1/first.jpg'),
	'{}'::text[],
	'the first photo has nothing to replace'
);
select is(
	(select headshot_url from public.users where id = '00000000-0000-4000-9000-0000000000b1'),
	'/storage/v1/object/authenticated/headshots/00000000-0000-4000-9000-0000000000b1/first.jpg',
	'and the profile points at it'
);
select throws_ok(
	$$ select public.set_my_headshot('00000000-0000-4000-9000-0000000000b2/theirs.jpg') $$,
	'42501', 'That photo is not in your folder.',
	'a file in someone else''s folder is refused'
);
select throws_ok(
	$$ select public.set_my_headshot('00000000-0000-4000-9000-0000000000b1/missing.jpg') $$,
	'PT404', 'Upload the photo first.',
	'a file that was never uploaded is refused'
);
select throws_ok(
	$$ select public.set_my_headshot('00000000-0000-4000-9000-0000000000b1/nested/first.jpg') $$,
	'42501', 'That photo is not in your folder.',
	'a path below the folder is refused'
);
select throws_ok(
	$$ select public.set_my_headshot(null) $$,
	'42501', 'That photo is not in your folder.',
	'so is no path at all'
);

insert into storage.objects (bucket_id, name, owner_id, metadata) values
	('headshots', '00000000-0000-4000-9000-0000000000b1/notes.txt', '00000000-0000-4000-9000-0000000000b1',
		'{"mimetype": "text/plain", "size": 20}'),
	('headshots', '00000000-0000-4000-9000-0000000000b1/huge.jpg', '00000000-0000-4000-9000-0000000000b1',
		'{"mimetype": "image/jpeg", "size": 6000000}');
select throws_ok(
	$$ select public.set_my_headshot('00000000-0000-4000-9000-0000000000b1/notes.txt') $$,
	'P0001', 'Use a JPEG, PNG or WebP photo.',
	'a file that is not an image is refused'
);
select throws_ok(
	$$ select public.set_my_headshot('00000000-0000-4000-9000-0000000000b1/huge.jpg') $$,
	'P0001', 'That photo is too big. Keep it under 5 MB.',
	'a file over 5 MB is refused'
);
select is(
	(select headshot_url from public.users where id = '00000000-0000-4000-9000-0000000000b1'),
	'/storage/v1/object/authenticated/headshots/00000000-0000-4000-9000-0000000000b1/first.jpg',
	'and none of the refusals changed the photo'
);

-- Who can read the photo -----------------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b2", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/first.jpg'),
	1,
	'a clubmate can read the new photo'
);
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/notes.txt'),
	0,
	'but not a file in that folder no profile points at'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b3", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/first.jpg'),
	0,
	'someone who is in no club cannot read it'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b4", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/first.jpg'),
	0,
	'a member of another club cannot read it'
);

-- Replacing the photo --------------------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b1", "role": "authenticated"}';
insert into storage.objects (bucket_id, name, owner_id, metadata)
values ('headshots', '00000000-0000-4000-9000-0000000000b1/second.jpg', '00000000-0000-4000-9000-0000000000b1',
	'{"mimetype": "image/jpeg", "size": 60000}');
select is(
	public.set_my_headshot('00000000-0000-4000-9000-0000000000b1/second.jpg'),
	array[
		'00000000-0000-4000-9000-0000000000b1/first.jpg',
		'00000000-0000-4000-9000-0000000000b1/huge.jpg',
		'00000000-0000-4000-9000-0000000000b1/notes.txt'
	],
	'a new photo returns the other files in the folder for the caller to remove'
);
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/first.jpg'),
	1,
	'the RPC leaves them in place, so the owner can still read the earlier file and remove it through the Storage API'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b2", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/second.jpg'),
	1,
	'a clubmate can read the replacement'
);
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/first.jpg'),
	0,
	'and can no longer read the photo it replaced'
);

-- Removing the photo ---------------------------------------------------------------

set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b1", "role": "authenticated"}';
select is(
	public.clear_my_headshot(),
	array[
		'00000000-0000-4000-9000-0000000000b1/first.jpg',
		'00000000-0000-4000-9000-0000000000b1/huge.jpg',
		'00000000-0000-4000-9000-0000000000b1/notes.txt',
		'00000000-0000-4000-9000-0000000000b1/second.jpg'
	],
	'removing the photo returns every file in the folder'
);
select is(
	(select headshot_url from public.users where id = '00000000-0000-4000-9000-0000000000b1'),
	null,
	'and the profile has no photo'
);
set local request.jwt.claims to '{"sub": "00000000-0000-4000-9000-0000000000b2", "role": "authenticated"}';
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots' and name = '00000000-0000-4000-9000-0000000000b1/second.jpg'),
	0,
	'a clubmate can no longer read it'
);

-- Signed out and anon ----------------------------------------------------------------

set local request.jwt.claims to '{"role": "authenticated"}';
select throws_ok(
	$$ select public.set_my_headshot('00000000-0000-4000-9000-0000000000b1/second.jpg') $$,
	'42501', 'Sign in first.',
	'a session with no user is turned away'
);

set local role anon;
set local request.jwt.claims to '{"role": "anon"}';
select throws_ok(
	$$ select public.set_my_headshot('00000000-0000-4000-9000-0000000000b1/second.jpg') $$,
	'42501', 'permission denied for function set_my_headshot',
	'anon cannot call set_my_headshot'
);
select throws_ok(
	$$ select public.clear_my_headshot() $$,
	'42501', 'permission denied for function clear_my_headshot',
	'or clear_my_headshot'
);
select throws_ok(
	$$ insert into storage.objects (bucket_id, name, metadata)
		values ('headshots', '00000000-0000-4000-9000-0000000000b1/anon.jpg', '{"mimetype": "image/jpeg", "size": 1}') $$,
	'42501', null,
	'anon cannot upload a headshot'
);
select is(
	(select count(*)::integer from storage.objects where bucket_id = 'headshots'),
	0,
	'or see any'
);

-- Settings --------------------------------------------------------------------------

reset role;
select ok(
	not has_column_privilege('authenticated', 'public.users', 'headshot_url', 'update'),
	'members still cannot write headshot_url themselves'
);
select is(
	(select file_size_limit from storage.buckets where id = 'headshots'),
	5242880::bigint,
	'the bucket caps a file at 5 MB'
);
select is(
	(select allowed_mime_types from storage.buckets where id = 'headshots'),
	array['image/jpeg', 'image/png', 'image/webp'],
	'and takes only JPEG, PNG and WebP'
);

select * from finish();
rollback;
