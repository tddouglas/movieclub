-- Profile photos.
--
-- A member uploads a photo to headshots/<their user id>/<file>, then calls
-- set_my_headshot(), which points users.headshot_url at it. That RPC is the only
-- way to set headshot_url (the users UPDATE grant still leaves the column out),
-- and it takes only an image from the caller's own folder, so nobody can point a
-- profile at another member's file or at an arbitrary URL. Clubmates read the
-- file through headshots_select_clubmates (20261128000001_rls.sql), which opens
-- a file as soon as a profile they can see points at it.
--
-- Replacing or clearing a photo does not delete the old file from SQL: storage
-- blocks direct deletes from storage.objects, and removing only the row would
-- leave the file behind in the bucket. Both RPCs return the names of the
-- caller's other files instead, and the caller removes them through the Storage
-- API, which deletes the file as well.
--
-- SQLSTATE -> HTTP status through PostgREST, as in the club RPCs:
--   42501  not allowed (signed out, not your folder)  -> 403
--   PT404  not found (file not uploaded, no profile)  -> 404
--   P0001  validation (not an image, too big)         -> 400

set lock_timeout = '10s';

-- ---------------------------------------------------------------------------
-- Storage: a member manages the files in their own folder
-- ---------------------------------------------------------------------------

-- Select is not only for reading: Postgres checks the select policy on rows an
-- UPDATE or DELETE touches, so without it members could not remove their own
-- files. Files in the folder that no profile points at stay private to the
-- owner; clubmates only see the one headshot_url names.
create policy headshots_select_own_folder on storage.objects
	for select to authenticated
	using (bucket_id = 'headshots' and (storage.foldername(name))[1] = (select auth.uid()::text));

create policy headshots_insert_own_folder on storage.objects
	for insert to authenticated
	with check (bucket_id = 'headshots' and (storage.foldername(name))[1] = (select auth.uid()::text));

create policy headshots_update_own_folder on storage.objects
	for update to authenticated
	using (bucket_id = 'headshots' and (storage.foldername(name))[1] = (select auth.uid()::text))
	with check (bucket_id = 'headshots' and (storage.foldername(name))[1] = (select auth.uid()::text));

create policy headshots_delete_own_folder on storage.objects
	for delete to authenticated
	using (bucket_id = 'headshots' and (storage.foldername(name))[1] = (select auth.uid()::text));

-- Anything a member can now upload has to look like a photo. The app crops to a
-- 512 px JPEG and Letterboxd avatars are well under this, so 5 MB is generous.
-- Existing files are not affected.
update storage.buckets
set file_size_limit = 5242880,
	allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']
where id = 'headshots';

-- ---------------------------------------------------------------------------
-- RPCs
-- ---------------------------------------------------------------------------

-- Makes an uploaded file the caller's photo. Returns the caller's other files in
-- the folder (the earlier photos), which the caller then removes via the
-- Storage API.
create function public.set_my_headshot(object_path text)
returns text[]
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
	v_uid uuid := auth.uid();
	v_path text := set_my_headshot.object_path;
	v_found boolean;
	v_metadata jsonb;
	v_stale text[];
begin
	if v_uid is null then
		raise exception 'Sign in first.' using errcode = '42501';
	end if;
	-- <your id>/<file>, with the plain file names the app generates: nothing
	-- deeper, nothing that climbs out of the folder.
	if v_path is null or v_path !~ ('^' || v_uid::text || '/[A-Za-z0-9][A-Za-z0-9._-]{0,120}$') then
		raise exception 'That photo is not in your folder.' using errcode = '42501';
	end if;

	select true, o.metadata into v_found, v_metadata
	from storage.objects o
	where o.bucket_id = 'headshots' and o.name = v_path;
	if v_found is not true then
		raise exception 'Upload the photo first.' using errcode = 'PT404';
	end if;
	if coalesce(v_metadata ->> 'mimetype', '') not in ('image/jpeg', 'image/png', 'image/webp') then
		raise exception 'Use a JPEG, PNG or WebP photo.';
	end if;
	if coalesce((v_metadata ->> 'size')::bigint, 0) > 5242880 then
		raise exception 'That photo is too big. Keep it under 5 MB.';
	end if;

	update public.users u
	set headshot_url = '/storage/v1/object/authenticated/headshots/' || v_path
	where u.id = v_uid;
	if not found then
		raise exception 'Your profile could not be found.' using errcode = 'PT404';
	end if;

	select coalesce(array_agg(o.name order by o.name), '{}')
	into v_stale
	from storage.objects o
	where o.bucket_id = 'headshots'
		and o.name like v_uid::text || '/%'
		and o.name <> v_path;
	return v_stale;
end;
$$;

-- Takes the caller's photo off their profile. Returns every file in their folder
-- for the caller to remove via the Storage API.
create function public.clear_my_headshot()
returns text[]
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
	v_uid uuid := auth.uid();
	v_files text[];
begin
	if v_uid is null then
		raise exception 'Sign in first.' using errcode = '42501';
	end if;

	update public.users u
	set headshot_url = null
	where u.id = v_uid;
	if not found then
		raise exception 'Your profile could not be found.' using errcode = 'PT404';
	end if;

	select coalesce(array_agg(o.name order by o.name), '{}')
	into v_files
	from storage.objects o
	where o.bucket_id = 'headshots'
		and o.name like v_uid::text || '/%';
	return v_files;
end;
$$;

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------

revoke all on function public.set_my_headshot(text), public.clear_my_headshot() from public, anon, authenticated;
grant execute on function public.set_my_headshot(text), public.clear_my_headshot() to authenticated, service_role;
