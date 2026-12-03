-- Undoing a wrong transfer cancelled the step the patient was sent to, even when it was part of the route, so the patient
-- later missed that station. Now only a step added by the transfer is cancelled; a step of the route waits for its turn again.
create or replace function private.reopen_step(p_entry_id bigint, p_reason text) returns public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries;
begin
  perform private.require_reason(p_reason);
  e := private.lock_entry(p_entry_id);
  if e.status not in ('completed', 'transferred') then raise exception 'Only a completed or transferred step can be reopened' using errcode = 'check_violation'; end if;
  if not private.has_role('admin') and e.served_by is not null and e.served_by <> (select auth.uid()) then
    raise exception 'Another person''s entry is corrected by the admin' using errcode = 'insufficient_privilege';
  end if;
  if exists (select 1 from public.queue_entries where visit_id = e.visit_id and status in ('called', 'in_service')) then
    raise exception 'The next station already called this patient' using errcode = 'check_violation';
  end if;
  if e.transferred_to_entry_id is not null then
    update public.queue_entries q set status = 'cancelled', status_reason = p_reason where q.id = e.transferred_to_entry_id and q.status = 'waiting'
       and not exists (select 1 from public.queue_events x where x.queue_entry_id = q.id and x.from_status = 'pending');
  end if;
  update public.queue_entries set status = 'pending' where visit_id = e.visit_id and status = 'waiting';
  update public.visit_services s set status = 'requested', completed_at = null from public.visits v
   where v.id = s.visit_id and v.id = e.visit_id and v.status = 'completed' and s.status = 'completed';
  update public.visits set status = 'active' where id = e.visit_id and status = 'completed';
  update public.queue_entries set status = 'waiting', queued_at = coalesce(original_queued_at, now()), status_reason = p_reason, transferred_to_entry_id = null
   where id = e.id returning * into e;
  return e;
end $$;
