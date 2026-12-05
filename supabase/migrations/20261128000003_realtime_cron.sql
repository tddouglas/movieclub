-- Realtime: the notification bell and live ballot state (close / winner).
-- Subscribers only receive rows their RLS policies let them read.
do $$
declare
	t text;
begin
	foreach t in array array['notifications', 'polls'] loop
		if not exists (
			select 1 from pg_publication_tables
			where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
		) then
			execute format('alter publication supabase_realtime add table public.%I', t);
		end if;
	end loop;
end;
$$;

-- Ballots close themselves at closes_at; reminders go out from the same job.
create extension if not exists pg_cron with schema pg_catalog;

select cron.schedule('close-due-ballots', '* * * * *', 'select public.close_due_ballots()');

-- A job every minute adds about 1,440 rows a day to cron.job_run_details.
select cron.schedule('purge-cron-history', '30 4 * * *', $$delete from cron.job_run_details where end_time < now() - interval '7 days'$$);
