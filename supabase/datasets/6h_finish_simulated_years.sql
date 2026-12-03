-- SIMULATED DATA - NOT REAL PATIENTS. Made by build_simulated_years.py. Safe to run again: existing rows are kept.
-- Run last. Counts the weekly cases from the visits, shows the new datasets and hides the old ones (nothing is deleted).
begin;
do $$ begin
  if (select count(*) from public.simulated_visits where dataset_id = 100) <> 67735 then
    raise exception 'Some years are missing: % of 67735 visits. Run 6a to 6g first.', (select count(*) from public.simulated_visits where dataset_id = 100);
  end if;
end $$;
insert into public.simulated_datasets (id, name, kind, file_name, description, is_active, counted_from) overriding system value values
  (101, 'SIMULATED weekly counts, 2020-2026', 'weekly_counts', '6h', 'SIMULATED - NOT REAL CASES. Counted from dataset 100', false, 100)
on conflict do nothing;
insert into public.simulated_weekly_counts (dataset_id, barangay_psgc10, morbidity_id, year, week, cases)
select 101, barangay_psgc10, morbidity_id, extract(isoyear from visit_date), extract(week from visit_date), count(*)
  from public.simulated_visits where dataset_id = 100 and morbidity_id is not null group by 2, 3, 4, 5
on conflict do nothing;
update public.simulated_datasets set row_count = (select count(*) from public.simulated_weekly_counts where dataset_id = 101) where id = 101;
update public.simulated_datasets set is_active = id in (100, 101)
 where name in ('SIMULATED visits, 2020-2026', 'SIMULATED weekly counts, 2020-2026', 'SIMULATED visits (520 visits, 2 to 27 Nov 2026)', 'SIMULATED weekly counts, 2024-2026');
select setval(pg_get_serial_sequence('public.simulated_datasets', 'id'), (select max(id) from public.simulated_datasets));
commit;
analyze public.simulated_visits;
