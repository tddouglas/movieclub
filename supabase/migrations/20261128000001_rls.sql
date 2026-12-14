-- Row level security for the multi-club model.
--
-- Reads: rows are visible to active members of the row's club; profiles,
-- reviews and watchlists to users who share a club. Writes go through the
-- security-definer RPCs, except own-row writes on rsvps (until the screening
-- has happened), reviews, watchlist_items, sleep_log, notifications.read_at and
-- the editable profile columns. Headshots in storage are readable by clubmates
-- only. anon gets nothing in public.

-- Give up on a table lock after 10 s instead of queueing behind a long-running
-- query (which would also block every query that queues behind this migration).
set lock_timeout = '10s';

-- ---------------------------------------------------------------------------
-- Membership helpers (security definer: no recursive RLS on club_members)
-- ---------------------------------------------------------------------------

create function public.is_club_member(club_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
	select exists (
		select 1
		from public.club_members m
		where m.club_id = is_club_member.club_id
			and m.user_id = auth.uid()
			and m.active
	);
$$;

create function public.is_club_admin(club_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
	select exists (
		select 1
		from public.club_members m
		where m.club_id = is_club_admin.club_id
			and m.user_id = auth.uid()
			and m.active
			and m.role = 'admin'
	);
$$;

-- True for yourself, and for anyone (current or former member) in a club you
-- are an active member of.
create function public.shares_club_with(user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
	select shares_club_with.user_id = auth.uid()
		or exists (
			select 1
			from public.club_members me
			join public.club_members them on them.club_id = me.club_id
			where me.user_id = auth.uid()
				and me.active
				and them.user_id = shares_club_with.user_id
		);
$$;

create function public.is_poll_member(poll_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
	select exists (
		select 1
		from public.polls p
		join public.club_members m on m.club_id = p.club_id
		where p.id = is_poll_member.poll_id
			and m.user_id = auth.uid()
			and m.active
	);
$$;

create function public.is_session_member(session_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
	select exists (
		select 1
		from public.club_sessions s
		join public.club_members m on m.club_id = s.club_id
		where s.id = is_session_member.session_id
			and m.user_id = auth.uid()
			and m.active
	);
$$;

-- A session in one of your clubs that has not been screened yet (same "past"
-- test as session_attendance, so RSVPs cannot rewrite history).
create function public.is_upcoming_session(session_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
	select exists (
		select 1
		from public.club_sessions s
		join public.club_members m on m.club_id = s.club_id
		where s.id = is_upcoming_session.session_id
			and m.user_id = auth.uid()
			and m.active
			and case when s.screening_at is not null then s.screening_at > now() else s.date > current_date end
	);
$$;

-- ---------------------------------------------------------------------------
-- Views
-- ---------------------------------------------------------------------------

-- Votes per option, including options with no votes.
create view public.vote_counts_by_option
with (security_invoker = true)
as
select
	o.poll_id,
	o.id as poll_option_id,
	count(v.id)::integer as count
from public.poll_options o
left join public.poll_votes v on v.poll_option_id = o.id
group by o.poll_id, o.id;

-- One row per member per past session. Sessions with any RSVP count RSVP
-- "going"; older sessions fall back to "voted in that session's ballot".
-- Members appear for sessions on/after the day they joined, or any session
-- they attended.
create view public.session_attendance
with (security_invoker = true)
as
select
	s.club_id,
	s.id as session_id,
	m.user_id,
	a.attended,
	case when h.has_rsvps then 'rsvp' else 'vote' end as source,
	s.reel_number,
	s.date
from public.club_sessions s
cross join lateral (
	select exists (select 1 from public.rsvps r where r.session_id = s.id) as has_rsvps
) h
join public.club_members m on m.club_id = s.club_id
cross join lateral (
	select case
		when h.has_rsvps then exists (
			select 1 from public.rsvps r
			where r.session_id = s.id and r.user_id = m.user_id and r.status = 'going'
		)
		else exists (
			select 1 from public.poll_votes v
			where v.poll_id = s.poll_id and v.user_id = m.user_id
		)
	end as attended
) a
where (h.has_rsvps or s.poll_id is not null)
	and case
		when s.screening_at is not null then s.screening_at <= now()
		else s.date <= current_date
	end
	and (m.joined_at::date <= s.date or a.attended);

-- ---------------------------------------------------------------------------
-- Policies: drop everything legacy (including dashboard drift), then rebuild
-- ---------------------------------------------------------------------------

do $$
declare
	r record;
begin
	for r in select schemaname, tablename, policyname from pg_policies where schemaname = 'public' loop
		execute format('drop policy %I on %I.%I', r.policyname, r.schemaname, r.tablename);
	end loop;
	for r in select tablename from pg_tables where schemaname = 'public' loop
		execute format('alter table public.%I enable row level security', r.tablename);
	end loop;
end;
$$;

create policy clubs_select_member on public.clubs
	for select to authenticated
	using (public.is_club_member(id));

create policy club_members_select_member on public.club_members
	for select to authenticated
	using (public.is_club_member(club_id));

create policy users_select_self_or_clubmate on public.users
	for select to authenticated
	using (public.shares_club_with(id));

create policy users_update_self on public.users
	for update to authenticated
	using (id = (select auth.uid()))
	with check (id = (select auth.uid()));

create policy seasons_select_member on public.seasons
	for select to authenticated
	using (public.is_club_member(club_id));

create policy movies_select_authenticated on public.movies
	for select to authenticated
	using (true);

create policy polls_select_member on public.polls
	for select to authenticated
	using (public.is_club_member(club_id));

create policy poll_options_select_member on public.poll_options
	for select to authenticated
	using (public.is_poll_member(poll_id));

create policy poll_votes_select_member on public.poll_votes
	for select to authenticated
	using (public.is_poll_member(poll_id));

create policy club_sessions_select_member on public.club_sessions
	for select to authenticated
	using (public.is_club_member(club_id));

create policy rsvps_select_member on public.rsvps
	for select to authenticated
	using (public.is_session_member(session_id));

-- RSVPs are open until the screening: changing one afterwards would rewrite
-- session_attendance (a session with any RSVP counts RSVPs instead of votes).
create policy rsvps_insert_own on public.rsvps
	for insert to authenticated
	with check (user_id = (select auth.uid()) and public.is_upcoming_session(session_id));

create policy rsvps_update_own on public.rsvps
	for update to authenticated
	using (user_id = (select auth.uid()) and public.is_upcoming_session(session_id))
	with check (user_id = (select auth.uid()) and public.is_upcoming_session(session_id));

create policy rsvps_delete_own on public.rsvps
	for delete to authenticated
	using (user_id = (select auth.uid()) and public.is_upcoming_session(session_id));

create policy sleep_log_select_member on public.sleep_log
	for select to authenticated
	using (public.is_session_member(session_id));

-- Any member can log anyone from the same club.
create policy sleep_log_insert_member on public.sleep_log
	for insert to authenticated
	with check (
		logged_by = (select auth.uid())
		and public.is_session_member(session_id)
		and exists (
			select 1
			from public.club_sessions s
			join public.club_members m on m.club_id = s.club_id
			where s.id = sleep_log.session_id and m.user_id = sleep_log.user_id
		)
	);

-- The logger or the sleeper can take it back.
create policy sleep_log_delete_logger_or_subject on public.sleep_log
	for delete to authenticated
	using ((select auth.uid()) in (logged_by, user_id));

create policy reviews_select_self_or_clubmate on public.reviews
	for select to authenticated
	using (public.shares_club_with(user_id));

create policy reviews_insert_own on public.reviews
	for insert to authenticated
	with check (user_id = (select auth.uid()));

create policy reviews_update_own on public.reviews
	for update to authenticated
	using (user_id = (select auth.uid()))
	with check (user_id = (select auth.uid()));

create policy reviews_delete_own on public.reviews
	for delete to authenticated
	using (user_id = (select auth.uid()));

create policy watchlist_items_select_self_or_clubmate on public.watchlist_items
	for select to authenticated
	using (public.shares_club_with(user_id));

create policy watchlist_items_insert_own on public.watchlist_items
	for insert to authenticated
	with check (user_id = (select auth.uid()));

create policy watchlist_items_update_own on public.watchlist_items
	for update to authenticated
	using (user_id = (select auth.uid()))
	with check (user_id = (select auth.uid()));

create policy watchlist_items_delete_own on public.watchlist_items
	for delete to authenticated
	using (user_id = (select auth.uid()));

create policy notifications_select_own on public.notifications
	for select to authenticated
	using (user_id = (select auth.uid()));

create policy notifications_update_own on public.notifications
	for update to authenticated
	using (user_id = (select auth.uid()))
	with check (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------

revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke all on all functions in schema public from public, anon, authenticated;

-- Future objects: nothing for anon. PUBLIC's EXECUTE on functions is a global
-- default, so it can only be revoked globally (per-schema revokes are no-ops).
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke all on sequences from anon;
alter default privileges for role postgres in schema public revoke all on functions from anon;
alter default privileges for role postgres revoke execute on functions from public;

grant select on all tables in schema public to authenticated;
grant insert, update, delete on public.rsvps, public.reviews, public.watchlist_items to authenticated;
grant insert, delete on public.sleep_log to authenticated;
grant update (read_at) on public.notifications to authenticated;
grant update (display_name, letterboxd_username) on public.users to authenticated;

grant all on all tables in schema public to service_role;

grant execute on function
	public.is_club_member(uuid),
	public.is_club_admin(uuid),
	public.shares_club_with(uuid),
	public.is_poll_member(uuid),
	public.is_session_member(uuid),
	public.is_upcoming_session(uuid)
to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Storage
-- ---------------------------------------------------------------------------

-- Headshots: yourself and people who share a club with you (public.users RLS
-- decides which profiles, and so which headshot_url values, you can see).
-- The assets bucket keeps its signed-in-users policy.
drop policy if exists "Authenticated users can view headshots 1vpnil5_0" on storage.objects;
create policy headshots_select_clubmates on storage.objects
	for select to authenticated
	using (
		bucket_id = 'headshots'
		and exists (
			select 1 from public.users u
			where right(u.headshot_url, char_length(objects.name) + 11) = '/headshots/' || objects.name
		)
	);
