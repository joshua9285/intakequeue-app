-- 10 Governance: privacy requests and the audit log (flowchart Fig. 14, 17, 20).

create table public.data_privacy_requests (
  id                   bigint generated always as identity primary key,
  patient_id           bigint not null references public.patients (id),
  request_type         public.privacy_request_type not null,
  status               public.privacy_request_status not null default 'received',
  requested_by         uuid references public.user_profiles (user_id) on delete set null,
  requested_by_name    text not null,
  requested_by_relationship text,
  requested_at         timestamptz not null default now(),
  identity_verified_by uuid references public.staff_profiles (user_id),
  identity_verified_at timestamptz,
  completed_by         uuid references public.staff_profiles (user_id),
  completed_at         timestamptz,
  notes                text,
  check (status not in ('identity_verified', 'completed') or identity_verified_by is not null),
  check (status <> 'completed' or completed_at is not null)
);
comment on table public.data_privacy_requests is 'RA 10173 requests. Nothing is acted on before identity is verified.';

create table public.audit_logs (
  id             bigint generated always as identity primary key,
  occurred_at    timestamptz not null default now(),
  actor_user_id  uuid,
  actor_role     text,
  action         public.audit_action not null,
  table_name     text not null,
  record_id      text,
  patient_id     bigint references public.patients (id) on delete set null,
  changed_fields text[],
  reason         text,
  is_clinical    boolean not null default false
);
create index audit_logs_occurred_idx on public.audit_logs (occurred_at desc);
create index audit_logs_record_idx on public.audit_logs (table_name, record_id);
create index audit_logs_actor_idx on public.audit_logs (actor_user_id);
comment on table public.audit_logs is 'Who changed what, when, why. Read-only for everyone. patient_id lets an erasure find and blank the values. No FK on actor, so the log survives account removal.';

create table public.audit_log_values (
  audit_log_id bigint primary key references public.audit_logs (id) on delete cascade,
  old_values   jsonb,
  new_values   jsonb
);
comment on table public.audit_log_values is 'Old and new values. Kept apart so an admin can see THAT a clinical entry changed without reading it.';
