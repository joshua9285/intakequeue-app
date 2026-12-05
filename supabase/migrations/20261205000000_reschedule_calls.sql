-- 29 A booking marked Please reschedule can be marked "called" by the front desk or the admin. Safe to run again.
-- No SMS is sent (out of scope), so staff phone the patients who may not open My appointments, like older patients.
-- Before, nothing recorded that call, so Admin home kept listing every marked booking as needing attention until the
-- patient picked a new time. Now Admin home lists only the ones nobody has called yet; Schedules and slots shows all.
alter table public.appointments
  add column if not exists reschedule_called_at timestamptz,
  add column if not exists reschedule_called_by uuid references public.staff_profiles (user_id) on delete set null;
comment on column public.appointments.reschedule_called_at is 'When staff phoned the patient about Please reschedule. Cleared when the booking is marked again or moved.';
comment on column public.appointments.reschedule_called_by is 'The staff member who phoned the patient about Please reschedule.';

-- A call is about one marking: a booking marked again, or moved to a new time, needs a new call.
create or replace function private.reschedule_call_reset() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.needs_reschedule is distinct from old.needs_reschedule
     or (new.slot_id, new.appointment_date) is distinct from (old.slot_id, old.appointment_date) then
    new.reschedule_called_at := null;
    new.reschedule_called_by := null;
  end if;
  return new;
end $$;
drop trigger if exists b_reschedule_call_reset on public.appointments;
create trigger b_reschedule_call_reset before update on public.appointments
  for each row execute function private.reschedule_call_reset();
revoke execute on function private.reschedule_call_reset() from public, anon, authenticated;

-- The app may not write these columns itself (it has update on four columns only), so the call is saved here.
create or replace function private.record_reschedule_call(p_appointment_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.has_role('front_desk', 'admin') then
    raise exception 'Only the front desk or an admin can record a call' using errcode = 'insufficient_privilege';
  end if;
  update public.appointments set reschedule_called_at = now(), reschedule_called_by = auth.uid()
   where id = p_appointment_id and needs_reschedule and status = 'booked';
  if not found then
    raise exception 'This booking no longer needs a new time' using errcode = 'check_violation';
  end if;
end $$;

create or replace function public.record_reschedule_call(p_appointment_id bigint) returns void
language sql security invoker set search_path = '' as $$ select private.record_reschedule_call(p_appointment_id) $$;
revoke execute on function public.record_reschedule_call(bigint), private.record_reschedule_call(bigint) from public, anon;
grant execute on function public.record_reschedule_call(bigint), private.record_reschedule_call(bigint) to authenticated;
