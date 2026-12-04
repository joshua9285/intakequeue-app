-- 27 The scheduled check of the flowchart, run by the database itself (Supabase Cron = the pg_cron extension). Safe to run again.
-- Every 5 minutes: what an earlier day left open is closed, booked times follow the delays, and who is past the no-show
-- cutoff becomes a no-show, also when no staff screen is open. See private.scheduled_check() in migration 24.
-- Not run by the database tests: the small test database has no pg_cron. They test scheduled_check() itself.
create extension if not exists pg_cron with schema pg_catalog;
grant usage on schema cron to postgres;
grant all privileges on all tables in schema cron to postgres;

select cron.schedule('intakequeue-scheduled-check', '*/5 * * * *', $$select private.scheduled_check()$$);
-- The log of the runs is kept for 7 days (cleaned at 12:30 AM Philippine time; the schedule is in UTC).
select cron.schedule('intakequeue-clean-job-log', '30 16 * * *', $$delete from cron.job_run_details where end_time < now() - interval '7 days'$$);
