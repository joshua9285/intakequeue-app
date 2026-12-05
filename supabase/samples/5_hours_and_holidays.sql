-- RHU hours and national holidays, as applied to the hosted project on 5 Dec 2026. Safe to run again.
-- Not sample data: delete_samples.sql keeps it. Booking: patients may book any day, but only for Monday to Friday
-- and not on a national holiday. The booking page greys those days out and the database refuses them.
-- Hours are a PLACEHOLDER (standard government office hours) until RHU Luisiana confirms them; change them on
-- Admin > Schedules and slots.
begin;

-- Monday to Friday 8:00 AM to 5:00 PM, lunch 12:00 to 1:00 PM. Saturday and Sunday closed.
insert into public.rhu_hours (weekday, opens_at, closes_at, lunch_start, lunch_end, is_open)
select d, case when d <= 5 then time '08:00' end, case when d <= 5 then time '17:00' end,
       case when d <= 5 then time '12:00' end, case when d <= 5 then time '13:00' end, d <= 5
from generate_series(1, 7) d
on conflict (weekday) do update set opens_at = excluded.opens_at, closes_at = excluded.closes_at,
  lunch_start = excluded.lunch_start, lunch_end = excluded.lunch_end, is_open = excluded.is_open, updated_at = now();

-- National regular holidays and special (non-working) days, whole RHU. Special working days (EDSA Anniversary)
-- stay open. Eid'l Fitr and Eid'l Adha are set by later proclamations: add them on Holidays and closures.
-- 2027: on LawPhil, 2 Nov and 24 Dec are printed under "Special (Working) Day", but the proclamation's
-- WHEREAS clause and news reports call them additional special non-working days; check the Official Gazette.
-- Chinese New Year (6 Feb 2027) and Black Saturday (27 Mar 2027) fall on Saturdays, closed anyway.
insert into public.calendar_exceptions (exception_date, service_id, exception_type, reason) values
  -- 2026, Proclamation No. 1006 s. 2025 (from 5 Dec 2026 on)
  ('2026-12-08', null, 'holiday', 'Feast of the Immaculate Conception (special non-working day, Proc. 1006)'),
  ('2026-12-24', null, 'holiday', 'Christmas Eve (additional special non-working day, Proc. 1006)'),
  ('2026-12-25', null, 'holiday', 'Christmas Day (regular holiday, Proc. 1006)'),
  ('2026-12-30', null, 'holiday', 'Rizal Day (regular holiday, Proc. 1006)'),
  ('2026-12-31', null, 'holiday', 'Last Day of the Year (special non-working day, Proc. 1006)'),
  -- 2027, Proclamation No. 1427 s. 2026
  ('2027-01-01', null, 'holiday', 'New Year''s Day (regular holiday, Proc. 1427)'),
  ('2027-03-25', null, 'holiday', 'Maundy Thursday (regular holiday, Proc. 1427)'),
  ('2027-03-26', null, 'holiday', 'Good Friday (regular holiday, Proc. 1427)'),
  ('2027-04-09', null, 'holiday', 'Araw ng Kagitingan (regular holiday, Proc. 1427)'),
  ('2027-05-01', null, 'holiday', 'Labor Day (regular holiday, Proc. 1427)'),
  ('2027-06-12', null, 'holiday', 'Independence Day (regular holiday, Proc. 1427)'),
  ('2027-08-21', null, 'holiday', 'Ninoy Aquino Day (special non-working day, Proc. 1427)'),
  ('2027-08-30', null, 'holiday', 'National Heroes Day (regular holiday, Proc. 1427)'),
  ('2027-11-01', null, 'holiday', 'All Saints'' Day (special non-working day, Proc. 1427)'),
  ('2027-11-02', null, 'holiday', 'All Souls'' Day (additional special non-working day, Proc. 1427)'),
  ('2027-11-30', null, 'holiday', 'Bonifacio Day (regular holiday, Proc. 1427)'),
  ('2027-12-08', null, 'holiday', 'Feast of the Immaculate Conception (special non-working day, Proc. 1427)'),
  ('2027-12-24', null, 'holiday', 'Christmas Eve (additional special non-working day, Proc. 1427)'),
  ('2027-12-25', null, 'holiday', 'Christmas Day (regular holiday, Proc. 1427)'),
  ('2027-12-30', null, 'holiday', 'Rizal Day (regular holiday, Proc. 1427)'),
  ('2027-12-31', null, 'holiday', 'Last Day of the Year (special non-working day, Proc. 1427)')
on conflict (exception_date, service_id) do nothing;

commit;
