-- 28 The audit log stays append-only (20261203230000), except for what an erasure must remove (RA 10173). Safe to run again.
-- Without this, "Delete my data" and deleting the sample patients were refused: erasing a person blanks the reason someone
-- typed about them, and removing a patient record clears the link to it. Who did what and when can never be changed, no
-- row can be deleted, and nothing can be written in: these two fields can only be emptied.
create or replace function private.refuse_audit_log_change() returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if new is distinct from old
       and to_jsonb(new) - '{patient_id,reason}'::text[] = to_jsonb(old) - '{patient_id,reason}'::text[]
       and (new.patient_id is null or new.patient_id is not distinct from old.patient_id)
       and (new.reason is null or new.reason is not distinct from old.reason) then
      return new;
    end if;
  end if;
  raise exception 'The audit log cannot be changed or deleted.' using errcode = 'insufficient_privilege';
end $$;
revoke execute on function private.refuse_audit_log_change() from public, anon, authenticated;
grant execute on function private.refuse_audit_log_change() to service_role;
