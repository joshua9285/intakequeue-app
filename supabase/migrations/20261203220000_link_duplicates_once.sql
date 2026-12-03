-- Two corrections found in the live test of 3 December 2026. Same triggers, new function bodies.

-- 1. Three records of one person: after two pairs were linked, the third pair stayed in the list, and linking it
--    again replaced the first link (P-000041 pointed to P-000040, which was itself linked to P-000039).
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
      if num_nonnulls(new.merged_into_patient_id, new.anonymized_at, new.archived_at, new.konsulta_facility, new.konsulta_address, new.atc_code) > 0 then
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
       new.merged_into_patient_id, new.anonymized_at, new.archived_at)
      is distinct from
      (old.first_name, old.middle_name, old.last_name, old.suffix, old.birthdate, old.sex, old.account_user_id, old.relationship_to_holder,
       old.konsulta_facility, old.konsulta_address, old.atc_code, old.date_of_registration, old.registration_channel,
       old.merged_into_patient_id, old.anonymized_at, old.archived_at)) then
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
  end if;
  -- A barangay correction moves today's visit on the map (flowchart 14.10); earlier visits keep where the patient lived then.
  if tg_op = 'UPDATE' and new.barangay_psgc10 is distinct from old.barangay_psgc10 then
    update public.visits set barangay_psgc10 = new.barangay_psgc10 where patient_id = new.id and visit_date = private.rhu_today();
  end if;
  return null;
end $$;

-- Records that point to a linked record now point to the one that is kept.
update public.patients p set merged_into_patient_id = t.merged_into_patient_id
  from public.patients t where t.id = p.merged_into_patient_id and t.merged_into_patient_id is not null;

-- 2. The queue history repeated an old reason: after a skipped patient came back, the next call, service start and
--    completion showed the same reason. A reason is now kept only with the event it was given for.
create or replace function private.queue_entries_after_write() returns trigger language plpgsql security definer set search_path = '' as $$
declare v record; ev public.queue_event_type;
begin
  if tg_op = 'INSERT' then
    if new.status = 'waiting' then ev := 'join'; end if;
  elsif new.status <> old.status then
    ev := case new.status when 'called' then 'call' when 'in_service' then 'start_service' when 'completed' then 'complete' when 'skipped' then 'skip'
            when 'transferred' then 'transfer' when 'cancelled' then 'cancel' when 'not_needed' then 'not_needed' when 'not_served' then 'not_served'
            when 'waiting' then case old.status when 'pending' then 'join' when 'skipped' then 'requeue' else 'correction' end
            else 'correction' end::public.queue_event_type;
  elsif new.recall_count > old.recall_count then ev := 'recall';
  end if;
  if ev is not null then
    insert into public.queue_events (queue_entry_id, event_type, from_status, to_status, reason, actor_user_id)
    values (new.id, ev, case when tg_op = 'UPDATE' then old.status end, new.status,
            case when ev in ('requeue', 'correction', 'transfer', 'cancel', 'not_needed', 'not_served') then new.status_reason end, (select auth.uid()));
  end if;
  select visit_date, queue_label, initial_service_id, is_priority into v from public.visits where id = new.visit_id;
  if new.status in ('waiting', 'called', 'in_service') and v.queue_label is not null then
    insert into public.public_queue_board (queue_entry_id, queue_date, queue_label, station_id, service_id, status, is_priority, sort_key, called_at)
    values (new.id, v.visit_date, v.queue_label, new.station_id, v.initial_service_id, new.status, v.is_priority,
            case when v.is_priority then 0 else 1e11 end + extract(epoch from new.line_at), new.last_called_at)
    on conflict (queue_entry_id) do update set status = excluded.status, sort_key = excluded.sort_key, called_at = excluded.called_at, updated_at = now();
  else
    delete from public.public_queue_board where queue_entry_id = new.id;
  end if;
  return null;
end $$;
