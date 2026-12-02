-- SAMPLE DATA. Puts sample patients 1 to 7 in TODAY's queue, spread over the four stations.
-- The queue resets every day: run this again on any day you want to see a live queue.
begin;
do $$
declare
  p record; v_id bigint; e record; i integer; grp text;
  -- Per patient: how many steps are finished, and where the current step stands.
  done integer[] := array[3, 2, 2, 1, 1, 0, 0];
  at_now text[] := array['in_service', 'called', 'waiting', 'in_service', 'waiting', 'called', 'waiting'];
  admin_id uuid := (select user_id from public.staff_profiles where role = 'admin' and approval_status = 'approved' order by created_at limit 1);
begin
  if admin_id is null then raise exception 'An approved admin is needed first'; end if;
  for p in select * from public.patients where email like '%@sample.invalid' order by email limit 7 loop
    i := substr(p.email, 7, 2)::integer;
    continue when exists (select 1 from public.visits where patient_id = p.id and visit_date = private.rhu_today());
    -- The same priority as on the patient's sample visit.
    grp := (select priority_group_code from public.visits where patient_id = p.id order by visit_date limit 1);
    insert into public.visits (patient_id, initial_service_id, visit_source, visit_type, reason_for_consultation, is_priority, priority_group_code, priority_confirmed_by)
    values (p.id, 'S01', 'walk_in', 'returning', 'Sample visit', grp is not null, grp, case when grp is not null then admin_id end)
    returning id into v_id;
    perform private.add_route(v_id, 'S01');
    for n in 1 .. done[i] + 1 loop
      perform private.activate_next_step(v_id);
      select * into e from public.queue_entries where visit_id = v_id and status = 'waiting';
      if n <= done[i] or at_now[i] in ('called', 'in_service') then update public.queue_entries set status = 'called' where id = e.id; end if;
      if n <= done[i] or at_now[i] = 'in_service' then update public.queue_entries set status = 'in_service' where id = e.id; end if;
      if n <= done[i] then update public.queue_entries set status = 'completed' where id = e.id; end if;
    end loop;
  end loop;
end $$;
commit;
