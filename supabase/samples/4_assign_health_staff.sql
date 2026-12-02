-- Puts every approved health staff account at all four stations (for testing).
-- First: sign up at /staff/register, then log in as admin and approve the account as Health staff
-- (tick "May enter diagnosis categories" for the Consultation screen). Safe to run again.
insert into public.staff_station_assignments (staff_id, station_id)
select s.user_id, t.station_id from public.staff_profiles s cross join public.stations t
 where s.role = 'health_staff' and s.approval_status = 'approved'
on conflict do nothing;
