-- 25 Patient records, privacy requests and staff accounts: gaps found in the full database check. Safe to run again.

-- Patient records ---------------------------------------------------------------------------------
-- 1. 'missing_fields' explains an empty field and is written by staff only. Before, a patient could use it to register a
--    minor without a guardian.
-- 2. A record is not linked to a record that was closed.
create or replace function private.patients_before_write() returns trigger language plpgsql security definer set search_path = '' as $$
declare
  outside_caller boolean := (select auth.uid()) is not null and not private.is_staff();
  kept bigint;
begin
  if new.birthdate > private.rhu_today() then
    raise exception 'Birthdate cannot be in the future' using errcode = 'check_violation';
  end if;
  if tg_op = 'INSERT' then
    new.patient_no := 'P-' || lpad(nextval('private.patient_no_seq')::text, 6, '0');
    if outside_caller then
      new.registration_channel := 'online';
      new.date_of_registration := private.rhu_today();
      new.relationship_to_holder := coalesce(new.relationship_to_holder, 'self');
      if num_nonnulls(new.merged_into_patient_id, new.anonymized_at, new.archived_at, new.konsulta_facility, new.konsulta_address, new.atc_code) > 0
         or new.missing_fields <> '{}'::jsonb then
        raise exception 'Staff-only field' using errcode = 'insufficient_privilege';
      end if;
    end if;
  else
    if new.patient_no <> old.patient_no then
      raise exception 'The patient number is permanent' using errcode = 'insufficient_privilege';
    end if;
    if outside_caller and (
      (new.first_name, new.middle_name, new.last_name, new.suffix, new.birthdate, new.sex, new.account_user_id, new.relationship_to_holder,
       new.konsulta_facility, new.konsulta_address, new.atc_code, new.date_of_registration, new.registration_channel,
       new.merged_into_patient_id, new.anonymized_at, new.archived_at, new.missing_fields)
      is distinct from
      (old.first_name, old.middle_name, old.last_name, old.suffix, old.birthdate, old.sex, old.account_user_id, old.relationship_to_holder,
       old.konsulta_facility, old.konsulta_address, old.atc_code, old.date_of_registration, old.registration_channel,
       old.merged_into_patient_id, old.anonymized_at, old.archived_at, old.missing_fields)) then
      raise exception 'Name, birthdate, sex and record fields are corrected at the front desk' using errcode = 'insufficient_privilege';
    end if;
    if (new.merged_into_patient_id, new.anonymized_at, new.archived_at) is distinct from (old.merged_into_patient_id, old.anonymized_at, old.archived_at)
       and (select auth.uid()) is not null and not private.has_role('admin') then
      raise exception 'Only an admin may link, archive or anonymize a record' using errcode = 'insufficient_privilege';
    end if;
  end if;
  -- Linked records all point to the one record that is kept, so a link to a linked record goes to the kept one.
  if new.merged_into_patient_id is not null and (tg_op = 'INSERT' or new.merged_into_patient_id is distinct from old.merged_into_patient_id) then
    select coalesce(p.merged_into_patient_id, p.id) into kept from public.patients p where p.id = new.merged_into_patient_id;
    if kept = new.id then
      raise exception 'These two records are already linked';
    end if;
    if tg_op = 'UPDATE' and kept <> (select coalesce(p.merged_into_patient_id, p.id) from public.patients p where p.id = old.merged_into_patient_id) then
      raise exception 'This record is already linked to another record. Choose this record as the one to keep';
    end if;
    if exists (select 1 from public.patients p where p.id = kept and p.archived_at is not null) then
      raise exception 'The record to keep is closed. Choose the other record as the one to keep';
    end if;
    new.merged_into_patient_id := kept;
  end if;
  -- A minor needs a guardian (flowchart 2.13-2.14).
  if new.anonymized_at is null and new.birthdate > (private.rhu_today() - interval '18 years')::date
     and ((new.guardian_name is null and not new.missing_fields ? 'guardian_name')
       or (new.guardian_contact_number is null and not new.missing_fields ? 'guardian_contact_number')) then
    raise exception 'A parent or guardian name and contact number is required for patients below 18' using errcode = 'check_violation';
  end if;
  return new;
end $$;

-- 3. After duplicates are linked, the login of one of them also opens the record that is kept: that is where the visits and
--    the queue number are. With two different logins nothing is shared.
create or replace function private.share_login(p_kept bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare login uuid; rel public.relationship_to_holder;
begin
  if (select count(distinct account_user_id) from public.patients where id in (select private.same_person(p_kept)) and archived_at is null) <> 1 then return; end if;
  select account_user_id, relationship_to_holder into login, rel from public.patients
   where id in (select private.same_person(p_kept)) and account_user_id is not null and archived_at is null
   order by coalesce(relationship_to_holder = 'self', false) desc, id limit 1;
  update public.patients set account_user_id = login, relationship_to_holder = rel
   where id in (select private.same_person(p_kept)) and account_user_id is null and archived_at is null;
exception when unique_violation then
  null;   -- the login still has another record of its own holder; it is shared when that record is linked too
end $$;

create or replace function private.patients_after_write() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.anonymized_at is null and new.merged_into_patient_id is null then
    insert into public.patient_duplicate_flags (patient_id, possible_match_id)
    select new.id, p.id from public.patients p
    where p.id <> new.id and lower(p.last_name) = lower(new.last_name) and lower(p.first_name) = lower(new.first_name)
      and p.birthdate = new.birthdate and p.merged_into_patient_id is null and p.anonymized_at is null
    on conflict do nothing;
  end if;
  -- A new link: records linked to this one follow it, and pairs that are now the same person leave the list.
  if tg_op = 'UPDATE' and new.merged_into_patient_id is not null and new.merged_into_patient_id is distinct from old.merged_into_patient_id then
    update public.patients set merged_into_patient_id = new.merged_into_patient_id where merged_into_patient_id = new.id;
    update public.patient_duplicate_flags f
       set status = 'linked', reviewed_by = (select auth.uid()), reviewed_at = now(), review_note = 'Both are linked to the same record'
      from public.patients a, public.patients b
     where f.status = 'open' and a.id = f.patient_id and b.id = f.possible_match_id
       and coalesce(a.merged_into_patient_id, a.id) = new.merged_into_patient_id
       and coalesce(b.merged_into_patient_id, b.id) = new.merged_into_patient_id;
    perform private.share_login(new.merged_into_patient_id);
  end if;
  -- A barangay correction moves today's visit on the map (flowchart 14.10); earlier visits keep where the patient lived then.
  if tg_op = 'UPDATE' and new.barangay_psgc10 is distinct from old.barangay_psgc10 then
    update public.visits set barangay_psgc10 = new.barangay_psgc10 where visit_date = private.rhu_today()
       and (patient_id = new.id or (new.merged_into_patient_id is null and patient_id in (select private.same_person(new.id))));
  end if;
  -- A closed record holds no place in a slot.
  if tg_op = 'UPDATE' and new.archived_at is not null and old.archived_at is null then
    update public.appointments set status = 'cancelled', cancellation_reason = 'The patient record was closed' where patient_id = new.id and status = 'booked';
  end if;
  return null;
end $$;

-- Records linked before this rule.
do $$ declare k bigint; begin
  for k in select distinct merged_into_patient_id from public.patients where merged_into_patient_id is not null loop
    perform private.share_login(k);
  end loop;
end $$;

-- 4. A withdrawn consent stays withdrawn, with the time it was saved.
create or replace function private.patient_consents_direct_write() returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user <> 'authenticated' then return new; end if;
  if old.withdrawn_at is not null then raise exception 'This consent was already withdrawn'; end if;
  if new.withdrawn_at is not null then new.withdrawn_at := now(); end if;
  return new;
end $$;
drop trigger if exists direct_write on public.patient_consents;
create trigger direct_write before update on public.patient_consents for each row execute function private.patient_consents_direct_write();

-- Who recorded it ---------------------------------------------------------------------------------
-- 5. recorded_by always equals the signed-in user. It becomes empty only when that login was erased (item 8); before, the
--    rule put the erased login back and the erasure failed.
create or replace function private.stamp_recorded_by() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then new.recorded_by := coalesce((select auth.uid()), new.recorded_by);
  elsif (select auth.uid()) is not null and (new.recorded_by is not null or exists (select 1 from public.user_profiles where user_id = old.recorded_by)) then
    new.recorded_by := old.recorded_by;
  end if;
  return new;
end $$;

-- 6. The second correction of one entry needs its own reason, and the message says so.
create or replace function private.require_correction_reason() returns trigger language plpgsql set search_path = '' as $$
begin
  if coalesce(btrim(new.correction_reason), '') = '' then
    raise exception 'A correction reason is required to change this record' using errcode = 'check_violation';
  elsif new.correction_reason is not distinct from old.correction_reason then
    raise exception 'Write a new reason for this correction' using errcode = 'check_violation';
  end if;
  return new;
end $$;

-- Privacy requests (RA 10173) -----------------------------------------------------------------------
-- 7. A request goes received -> identity verified -> completed, or is declined. Who and when are stamped here, and
--    'completed' is reached only by complete_privacy_request, which does the work.
create or replace function private.privacy_requests_direct_write() returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user <> 'authenticated' then return new; end if;
  if tg_op = 'INSERT' then
    if new.status <> 'received' or num_nonnulls(new.identity_verified_by, new.identity_verified_at, new.completed_by, new.completed_at) > 0 then
      raise exception 'A new request starts as received' using errcode = 'insufficient_privilege';
    end if;
    if not private.has_role('admin') then new.requested_at := now(); end if;
    if exists (select 1 from public.data_privacy_requests where patient_id = new.patient_id and request_type = new.request_type
                and status in ('received', 'identity_verified')) then
      raise exception 'This request was already sent. The RHU will answer it.';
    end if;
    return new;
  end if;
  if old.status in ('completed', 'rejected') then raise exception 'This request is already closed'; end if;
  if new.status <> old.status and new.status <> 'rejected' and not (old.status = 'received' and new.status = 'identity_verified') then
    raise exception 'Verify the identity first, then use Complete request';
  end if;
  if new.status = 'identity_verified' and old.status = 'received' then
    new.identity_verified_by := (select auth.uid()); new.identity_verified_at := now();
  else
    new.identity_verified_by := old.identity_verified_by; new.identity_verified_at := old.identity_verified_at;
  end if;
  return new;
end $$;
drop trigger if exists direct_write on public.data_privacy_requests;
create trigger direct_write before insert or update on public.data_privacy_requests for each row execute function private.privacy_requests_direct_write();
create unique index if not exists data_privacy_requests_one_open on public.data_privacy_requests (patient_id, request_type)
  where status in ('received', 'identity_verified');
revoke update on public.data_privacy_requests from authenticated;
grant update (status, identity_verified_by, identity_verified_at, notes) on public.data_privacy_requests to authenticated;

-- 8. Carries out a verified request, for every linked record of the person. Erasing keeps anonymous counts by barangay and
--    service, blanks the free text of visits and queue steps too, and removes the login with its email when nobody else uses it.
--    Clinical notes stay until the RHU Data Protection Officer sets the record-keeping rule.
create or replace function private.complete_privacy_request(p_request_id bigint, p_notes text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.data_privacy_requests; people bigint[]; logins uuid[];
begin
  if not private.has_role('admin') then raise exception 'Admin only' using errcode = 'insufficient_privilege'; end if;
  select * into r from public.data_privacy_requests where id = p_request_id for update;
  if not found or r.status <> 'identity_verified' then raise exception 'Verify the identity first'; end if;
  update public.data_privacy_requests set status = 'completed', completed_by = (select auth.uid()), completed_at = now(), notes = coalesce(p_notes, notes) where id = r.id;
  if r.request_type not in ('withdraw_consent', 'erase_data') then return; end if;
  people := array(select private.same_person(r.patient_id));
  if exists (select 1 from public.visits where patient_id = any (people) and status = 'active') then
    raise exception 'The patient has an active visit';
  end if;
  update public.patient_consents set withdrawn_at = now(), withdrawal_reason = 'Privacy request', withdrawal_recorded_by = (select auth.uid())
   where patient_id = any (people) and withdrawn_at is null;
  update public.appointments set status = 'cancelled', cancellation_reason = 'Privacy request' where patient_id = any (people) and status = 'booked';
  update public.patients set archived_at = coalesce(archived_at, now()) where id = any (people);
  -- A login closes only when no other family member still uses it.
  logins := array(select distinct p.account_user_id from public.patients p where p.id = any (people) and p.account_user_id is not null
                     and not exists (select 1 from public.patients f where f.account_user_id = p.account_user_id and f.archived_at is null)
                     and not exists (select 1 from public.staff_profiles s where s.user_id = p.account_user_id));
  update public.user_profiles set is_active = false, deactivated_at = now(), deactivation_reason = 'Privacy request' where user_id = any (logins) and is_active;
  if r.request_type = 'withdraw_consent' then return; end if;

  delete from public.patient_medical_history where patient_id = any (people);
  delete from public.patient_medications where patient_id = any (people);
  update public.patients set anonymized_at = now(), account_user_id = null, relationship_to_holder = null, first_name = null, middle_name = null, last_name = null,
    suffix = null, birthdate = null, civil_status = null, occupation = null, education = null, religion = null, spouse_name = null, mothers_maiden_name = null,
    contact_number = null, email = null, street_purok = null, outside_address = null, guardian_name = null, guardian_contact_number = null,
    guardian_relationship = null, alternate_contact_name = null, alternate_contact_number = null, alternate_contact_relationship = null,
    philhealth_membership = 'unknown', philhealth_no = null, konsulta_facility = null, konsulta_address = null, atc_code = null, is_pwd = null,
    pwd_id_no = null, disability_type = null, missing_fields = '{}' where id = any (people);
  update public.appointments set reason_for_consultation = null, stated_patient_no = null, cancellation_reason = null where patient_id = any (people);
  update public.visits set reason_for_consultation = null, closing_reason = null, paper_queue_no = null where patient_id = any (people);
  update public.queue_entries q set status_reason = null from public.visits v
   where v.id = q.visit_id and v.patient_id = any (people) and q.status_reason is not null;
  update public.queue_events x set reason = null from public.queue_entries q, public.visits v
   where q.id = x.queue_entry_id and v.id = q.visit_id and v.patient_id = any (people) and x.reason is not null;
  update public.patient_consents set granted_by_name = null, granted_by_relationship = null where patient_id = any (people);
  delete from public.patient_duplicate_flags where patient_id = any (people) or possible_match_id = any (people);
  update public.data_privacy_requests set requested_by_name = 'Erased', requested_by_relationship = null, notes = case when id = r.id then p_notes end
   where patient_id = any (people);
  delete from auth.users where id = any (logins);
  -- Last, so the changes above are blanked too.
  update public.audit_log_values x set old_values = '{"redacted": true}', new_values = '{"redacted": true}'
    from public.audit_logs l where l.id = x.audit_log_id
     and (l.patient_id = any (people) or (l.table_name = 'user_profiles' and l.record_id = any (logins::text[])));
  update public.audit_logs set reason = null where patient_id = any (people) and not is_clinical and reason is not null;
end $$;

-- Staff accounts -----------------------------------------------------------------------------------
-- 9. There is always one active admin, so nobody can lock the RHU out of its own system.
create or replace function private.keep_one_admin() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'user_profiles' and not exists (select 1 from public.staff_profiles where user_id = new.user_id and role = 'admin' and approval_status = 'approved') then
    return null;
  end if;
  perform pg_advisory_xact_lock(hashtext('intakequeue keep_one_admin'));   -- two admins removing each other take turns
  if not exists (select 1 from public.staff_profiles s join public.user_profiles u using (user_id)
                  where s.role = 'admin' and s.approval_status = 'approved' and u.is_active) then
    raise exception 'At least one active admin must remain';
  end if;
  return null;
end $$;
drop trigger if exists keep_one_admin on public.staff_profiles;
create trigger keep_one_admin after update on public.staff_profiles for each row
  when (old.role = 'admin' and old.approval_status = 'approved' and (new.role is distinct from 'admin' or new.approval_status <> 'approved'))
  execute function private.keep_one_admin();
drop trigger if exists keep_one_admin on public.user_profiles;
create trigger keep_one_admin after update on public.user_profiles for each row
  when (old.is_active and not new.is_active) execute function private.keep_one_admin();

-- 10. Who approved, assigned or changed something, and when, comes from the login, not from the screen.
create or replace function private.stamp_admin_change() returns trigger language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid());
begin
  if me is null then return new; end if;
  if tg_table_name = 'staff_profiles' then
    new.created_by := old.created_by;
    if (new.approval_status, new.role) is distinct from (old.approval_status, old.role) then
      new.reviewed_by := me; new.reviewed_at := now();
    else
      new.reviewed_by := old.reviewed_by; new.reviewed_at := old.reviewed_at;
    end if;
  elsif tg_table_name = 'user_profiles' then
    new.deactivated_at := case when new.is_active then null when old.is_active then now() else old.deactivated_at end;
  elsif tg_table_name = 'system_settings' then
    new.updated_by := me;
  elsif tg_op = 'INSERT' then   -- staff_station_assignments
    new.assigned_by := me; new.assigned_at := now(); new.ended_at := null;
  else
    if old.ended_at is not null then raise exception 'This assignment already ended. Add a new one.'; end if;
    new.staff_id := old.staff_id; new.station_id := old.station_id; new.assigned_by := old.assigned_by; new.assigned_at := old.assigned_at;
    if new.ended_at is not null then new.ended_at := now(); end if;
  end if;
  return new;
end $$;
drop trigger if exists stamp_admin_change on public.staff_profiles;
create trigger stamp_admin_change before update on public.staff_profiles for each row execute function private.stamp_admin_change();
drop trigger if exists stamp_admin_change on public.user_profiles;
create trigger stamp_admin_change before update of is_active, deactivated_at on public.user_profiles for each row execute function private.stamp_admin_change();
drop trigger if exists stamp_admin_change on public.system_settings;
create trigger stamp_admin_change before insert or update on public.system_settings for each row execute function private.stamp_admin_change();
drop trigger if exists stamp_admin_change on public.staff_station_assignments;
create trigger stamp_admin_change before insert or update on public.staff_station_assignments for each row execute function private.stamp_admin_change();

-- 11. An admin switches a login on or off. The username and mobile number are changed by their owner (update_my_login).
revoke update on public.user_profiles from authenticated;
grant update (is_active, deactivated_at, deactivation_reason) on public.user_profiles to authenticated;

-- 12. A staff account waiting for approval is not an active user yet, like a rejected one.
create or replace function private.is_active_user() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.user_profiles where user_id = (select auth.uid()) and is_active)
     and not exists (select 1 from public.staff_profiles where user_id = (select auth.uid()) and approval_status <> 'approved')
$$;

-- 13. A pause starts and ends when it is saved; afterwards it cannot be rewritten.
create or replace function private.station_pauses_direct_write() returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user <> 'authenticated' then return new; end if;
  if tg_op = 'INSERT' then new.paused_at := now(); new.resumed_at := null;
  elsif old.resumed_at is not null then raise exception 'This pause is already over' using errcode = 'check_violation';
  elsif new.resumed_at is not null then new.resumed_at := now();
  end if;
  return new;
end $$;
drop trigger if exists direct_write on public.station_pauses;
create trigger direct_write before insert or update on public.station_pauses for each row execute function private.station_pauses_direct_write();
revoke update on public.station_pauses from authenticated;
grant update (resumed_at) on public.station_pauses to authenticated;

-- Internal helpers stay internal -------------------------------------------------------------------
revoke execute on function private.share_login(bigint), private.patient_consents_direct_write(), private.privacy_requests_direct_write(),
  private.keep_one_admin(), private.stamp_admin_change(), private.station_pauses_direct_write() from public, anon, authenticated;
grant execute on all functions in schema private to service_role;
notify pgrst, 'reload schema';
