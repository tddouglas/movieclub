-- Club org charts.
--
-- A club's chart lives in the private assets bucket at
-- clubs/<club id>/org-chart.<png|jpg|jpeg|webp>, and clubs.org_chart_path points
-- at it. Only the service role writes either one (there is no upload UI yet).
-- Active members of that club can read the file the column points at; every
-- other object in assets stays readable by the service role only.

alter table public.clubs add column if not exists org_chart_path text;

comment on column public.clubs.org_chart_path is
	'Path in the assets bucket of the club''s org chart (clubs/<id>/org-chart.<ext>), or null when the club has none. Active members can read that object.';

alter table public.clubs
	drop constraint if exists clubs_org_chart_path_check,
	add constraint clubs_org_chart_path_check
		check (org_chart_path ~ ('^clubs/' || id::text || '/org-chart\.(png|jpe?g|webp)$'));

-- Members cannot write clubs directly (update_club only sets the club settings),
-- so the path can only come from the service role.
drop policy if exists org_chart_select_members on storage.objects;
create policy org_chart_select_members on storage.objects
	for select to authenticated
	using (
		bucket_id = 'assets'
		and exists (
			select 1 from public.clubs c
			where c.org_chart_path = objects.name
				and public.is_club_member(c.id)
		)
	);
