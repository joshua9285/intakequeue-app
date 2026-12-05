-- Staff review of a possible trend (flowchart: "Staff reviews analytical output").
-- A review says who looked at which simulated trend and what they noted. It is not a diagnosis and not an
-- outbreak declaration. A review cannot be edited or deleted: a later review of the same trend is a new row.

create table public.prediction_reviews (
  id                bigint generated always as identity primary key,
  dataset_id        bigint not null references public.simulated_datasets (id),
  barangay          text,                       -- null: all barangays
  category          text not null check (btrim(category) <> ''),
  method            text not null check (btrim(method) <> ''),
  possible_increase boolean not null,
  note              text not null check (char_length(btrim(note)) between 3 and 500),
  recorded_by       uuid references public.user_profiles (user_id) on delete set null,
  reviewed_at       timestamptz not null default now()
);
comment on table public.prediction_reviews is 'A staff note on one possible trend of a simulated dataset. Append only. Never holds patient names.';
create index prediction_reviews_trend_idx on public.prediction_reviews (dataset_id, category, reviewed_at desc);

alter table public.prediction_reviews enable row level security;
grant select, insert on public.prediction_reviews to authenticated;
create policy read on public.prediction_reviews for select to authenticated
  using ((select private.has_role('health_staff', 'admin')));
create policy add on public.prediction_reviews for insert to authenticated
  with check ((select private.has_role('health_staff', 'admin')));

-- The integrity migration attached these triggers only to tables that existed then.
create trigger a_stamp_recorded_by before insert or update on public.prediction_reviews
  for each row execute function private.stamp_recorded_by();
create trigger z_audit after insert or update or delete on public.prediction_reviews
  for each row execute function private.write_audit('id', 'false');
