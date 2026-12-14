-- The statistics for one member of one club. Attendance is taken from the
-- shared view so RSVP-based nights and the legacy vote fallback agree with
-- the rest of the application.
create function public.member_stats(club_id uuid, user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
	v_club_id alias for $1;
	v_user_id alias for $2;
	v_club_name text;
	v_joined_at timestamptz;
	v_result jsonb;
begin
	perform private.require_member(v_club_id);

	-- A caller who belongs to two clubs must not be able to ask for someone
	-- from the other club. Former members remain visible to their clubmates,
	-- just as they are under the profile policy.
	select c.name, cm.joined_at
	into v_club_name, v_joined_at
	from public.club_members cm
	join public.clubs c on c.id = cm.club_id
	where cm.club_id = v_club_id and cm.user_id = v_user_id;

	if not found then
		raise exception 'That person is not a member of this club.' using errcode = '42501';
	end if;

	with attendance as materialized (
		select a.session_id, a.reel_number, a.attended,
			m.id as movie_id, m.title, m.runtime_minutes, m.backdrop_path,
			m.dominant_color, m.tone
		from public.session_attendance a
		join public.club_sessions s on s.id = a.session_id
		left join public.movies m on m.id = s.winning_movie_id
		where a.club_id = v_club_id and a.user_id = v_user_id
	),
	totals as (
		select count(*)::integer as total,
			count(*) filter (where attended)::integer as nights,
			count(*) filter (where not attended)::integer as missed
		from attendance
	),
	streak as (
		select attended,
			count(*) filter (where not attended) over (order by reel_number desc) as misses
		from attendance
	),
	recent as (
		select * from attendance order by reel_number desc limit 8
	),
	poll_totals as (
		select count(*)::integer as total,
			count(*) filter (where p.winning_option_id is not null)::integer as won
		from public.polls p
		where p.club_id = v_club_id and p.nominator_id = v_user_id
	),
	directors as (
		select btrim(m.director) as director, count(*)::integer as count
		from public.polls p
		join public.poll_options o on o.poll_id = p.id
		join public.movies m on m.id = o.movie_id
		where p.club_id = v_club_id and p.nominator_id = v_user_id
			and nullif(btrim(m.director), '') is not null
		group by btrim(m.director)
		having count(*) >= 2
	)
	select jsonb_build_object(
		'nights', t.nights,
		'missed', t.missed,
		'attendance_pct', case when t.total = 0 then 0 else round(100.0 * t.nights / t.total)::integer end,
		-- A streak only counts when it reaches the club's latest past reel,
		-- even if a member joined after that reel or its attendance is unknown.
		'current_streak', case when
			(select max(a.reel_number) from attendance a) = (
				select max(s.reel_number) from public.club_sessions s
				where s.club_id = v_club_id and case
					when s.screening_at is not null then s.screening_at <= now()
					else s.date <= current_date
				end
			)
			then (select count(*)::integer from streak where attended and misses = 0)
			else 0 end,
		'picks_won', p.won,
		'picks_total', p.total,
		'last_nights', (
			select coalesce(jsonb_agg(jsonb_build_object(
				'session_id', r.session_id,
				'reel_number', r.reel_number,
				'attended', r.attended,
				'film', case when r.movie_id is null then null else jsonb_build_object(
					'id', r.movie_id, 'title', r.title, 'backdrop_path', r.backdrop_path, 'tone', r.tone,
					'dominant_color', r.dominant_color
				) end
			) order by r.reel_number), '[]'::jsonb)
			from recent r
		),
		'longest_sit', (
			select jsonb_build_object('title', a.title, 'runtime_minutes', a.runtime_minutes)
			from attendance a
			where a.attended and a.runtime_minutes is not null
			order by a.runtime_minutes desc, a.reel_number desc
			limit 1
		),
		'top_nominated_director', (
			select jsonb_build_object('director', d.director, 'count', d.count)
			from directors d order by d.count desc, d.director limit 1
		),
		'fell_asleep', (
			select coalesce(jsonb_agg(jsonb_build_object(
				'id', l.id, 'session_id', l.session_id, 'logged_by', l.logged_by,
				'created_at', l.created_at, 'reel_number', s.reel_number,
				'film', case when m.id is null then null else jsonb_build_object(
					'id', m.id, 'title', m.title, 'backdrop_path', m.backdrop_path, 'tone', m.tone, 'dominant_color', m.dominant_color
				) end
			) order by s.reel_number desc, l.created_at desc), '[]'::jsonb)
			from public.sleep_log l
			join public.club_sessions s on s.id = l.session_id
			left join public.movies m on m.id = s.winning_movie_id
			where s.club_id = v_club_id and l.user_id = v_user_id
		),
		'color_script', (
			select coalesce(jsonb_agg(jsonb_build_object(
				'title', a.title, 'dominant_color', a.dominant_color, 'tone', a.tone
			) order by a.reel_number), '[]'::jsonb)
			from attendance a where a.attended and a.movie_id is not null
		),
		'latest_review', (
			select jsonb_build_object(
				'body', r.body, 'rating', r.rating,
				'movie', jsonb_build_object('id', m.id, 'title', m.title, 'backdrop_path', m.backdrop_path, 'tone', m.tone, 'dominant_color', m.dominant_color),
				'reel_number', (
					select s.reel_number from public.club_sessions s
					where s.club_id = v_club_id and s.winning_movie_id = r.movie_id
						and case when s.screening_at is not null then s.screening_at <= now() else s.date <= current_date end
					order by s.reel_number desc limit 1
				),
				'source_url', r.source_url, 'watched_on', r.watched_on
			)
			from public.reviews r
			join public.movies m on m.id = r.movie_id
			where r.user_id = v_user_id
			order by r.watched_on desc nulls last, r.created_at desc, r.id desc
			limit 1
		),
		'joined_at', v_joined_at,
		'club_name', v_club_name
	)
	into v_result
	from totals t cross join poll_totals p;

	return v_result;
end;
$$;

revoke all on function public.member_stats(uuid, uuid) from public, anon;
grant execute on function public.member_stats(uuid, uuid) to authenticated, service_role;
