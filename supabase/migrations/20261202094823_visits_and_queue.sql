-- 07 Visits and queue (flowchart Fig. 8-15, 21).

create table public.system_outages (
  id          bigint generated always as identity primary key,
  started_at  timestamptz not null,
  ended_at    timestamptz,
  reason      text,
  recorded_by uuid references public.user_profiles (user_id) on delete set null,
  created_at  timestamptz not null default now(),
  check (ended_at is null or ended_at > started_at)
);
comment on table public.system_outages is 'Periods worked on paper; left out of waiting-time averages.';

create table public.visits (
  id                  bigint generated always as identity primary key,
  patient_id          bigint not null references public.patients (id),
  appointment_id      bigint unique references public.appointments (id),
  initial_service_id  text not null references public.services (service_id),
  visit_date          date not null default private.rhu_today(),
  queue_prefix        text,
  queue_number        integer check (queue_number > 0),
  queue_label         text,
  visit_source        public.visit_source not null,
  visit_type          public.visit_type,
  purpose_code        text references public.visit_purposes (purpose_code),
  reason_for_consultation text,
  status              public.visit_status not null default 'active',
  -- Snapshots for the barangay map and reports
  barangay_psgc10     text references public.ref_barangay (psgc10),
  age_years           smallint check (age_years between 0 and 130),
  sex                 public.sex,
  -- Staff-confirmed priority
  is_priority         boolean not null default false,
  priority_group_code text references public.priority_groups (priority_group_code),
  priority_confirmed_by uuid references public.staff_profiles (user_id),
  priority_confirmed_at timestamptz,
  is_emergency        boolean not null default false,
  -- Timestamps
  arrived_at          timestamptz not null default now(),
  completed_at        timestamptz,
  closed_at           timestamptz,
  closing_reason      text,
  reopened_at         timestamptz,
  -- Encoded after an outage
  outage_id           bigint references public.system_outages (id),
  paper_queue_no      text,
  recorded_by         uuid references public.user_profiles (user_id) on delete set null,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (visit_date, queue_prefix, queue_number),
  check ((queue_number is null) = (queue_label is null) and (queue_number is null) = (queue_prefix is null)),
  check (queue_number is not null or is_emergency or outage_id is not null),
  check (not is_priority or (priority_group_code is not null and priority_confirmed_by is not null)),
  check (status <> 'completed' or completed_at is not null),
  check (completed_at is null or completed_at >= arrived_at),
  check ((visit_source = 'walk_in') = (appointment_id is null))
);
create unique index visits_one_per_day on public.visits (patient_id, visit_date) where not is_emergency and status <> 'cancelled';
create index visits_date_barangay_idx on public.visits (visit_date, barangay_psgc10);
comment on table public.visits is 'One visit per patient per day and one queue number for the whole visit. A patient who returns the same day reopens it. Emergencies are separate.';
comment on column public.visits.queue_label is 'A-014 = prefix of the first service + daily number, reserved at booking or given at walk-in. Kept when services are added. Resets daily.';
comment on column public.visits.reopened_at is 'Set when the patient came back the same day; such visits are left out of total-time averages.';
comment on column public.visits.arrived_at is 'Check-in time (checked_in_at). Total time = completed_at - arrived_at.';

create table public.visit_services (
  id           bigint generated always as identity primary key,
  visit_id     bigint not null references public.visits (id),
  service_id   text not null references public.services (service_id),
  sequence     smallint not null default 1 check (sequence > 0),
  status       public.visit_service_status not null default 'requested',
  completed_at timestamptz,
  recorded_by  uuid references public.user_profiles (user_id) on delete set null,
  created_at   timestamptz not null default now(),
  unique (visit_id, service_id)
);
create index visit_services_service_idx on public.visit_services (service_id, visit_id);
comment on table public.visit_services is 'Services availed in a visit; the count behind the barangay service map.';

create table public.queue_entries (
  id                 bigint generated always as identity primary key,
  visit_id           bigint not null references public.visits (id),
  visit_service_id   bigint references public.visit_services (id),
  station_id         text not null references public.stations (station_id),
  step_order         smallint not null check (step_order > 0),
  status             public.queue_status not null default 'pending',
  queued_at          timestamptz,
  original_queued_at timestamptz,
  line_at            timestamptz,
  called_at          timestamptz,
  last_called_at     timestamptz,
  recall_count       smallint not null default 0 check (recall_count >= 0),
  service_started_at timestamptz,
  completed_at       timestamptz,
  skipped_at         timestamptz,
  closed_at          timestamptz,
  status_reason      text,
  served_by          uuid references public.staff_profiles (user_id),
  transferred_to_entry_id bigint references public.queue_entries (id),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  check (called_at >= original_queued_at),
  check (service_started_at >= called_at),
  check (completed_at >= service_started_at)
);
create unique index queue_entries_one_open_per_visit on public.queue_entries (visit_id) where status in ('waiting', 'called', 'in_service');
create unique index queue_entries_one_unfinished_per_station on public.queue_entries (visit_id, station_id) where status in ('pending', 'waiting', 'called', 'in_service', 'skipped');
create index queue_entries_call_order_idx on public.queue_entries (station_id, line_at) where status = 'waiting';
comment on table public.queue_entries is 'One row per station step of a visit. Queue wait = called_at - original_queued_at; service time = completed_at - service_started_at.';
comment on column public.queue_entries.line_at is 'Place in line. Booked patients who arrive on time: their estimated turn. Everyone else: when they joined. queued_at stays the real time, for waiting-time figures.';
comment on column public.queue_entries.original_queued_at is 'First time queued at this station; used to restore a wrongly skipped patient (flowchart 14.4).';

create table public.queue_events (
  id             bigint generated always as identity primary key,
  queue_entry_id bigint not null references public.queue_entries (id),
  event_type     public.queue_event_type not null,
  from_status    public.queue_status,
  to_status      public.queue_status not null,
  reason         text,
  actor_user_id  uuid references public.user_profiles (user_id) on delete set null,
  occurred_at    timestamptz not null default now()
);
comment on table public.queue_events is 'Log of join, call, start, complete and so on. Evidence for the Chapter III system logs. No one can edit it through the API.';

create table public.station_pauses (
  id          bigint generated always as identity primary key,
  station_id  text not null references public.stations (station_id),
  reason      text not null,
  paused_at   timestamptz not null default now(),
  resumed_at  timestamptz,
  takeover_station_id text references public.stations (station_id),
  recorded_by uuid references public.user_profiles (user_id) on delete set null,
  check (resumed_at is null or resumed_at >= paused_at),
  check (takeover_station_id <> station_id)
);
create unique index station_pauses_one_open on public.station_pauses (station_id) where resumed_at is null;
comment on table public.station_pauses is 'Station closed or without staff (flowchart 13.11-13.15).';

create table public.service_disruptions (
  id              bigint generated always as identity primary key,
  kind            public.disruption_kind not null,
  station_id      text references public.stations (station_id),
  blocks_calls    boolean not null default true,
  starts_at       timestamptz not null default now(),
  expected_end_at timestamptz,
  ended_at        timestamptz,
  public_message  text not null,
  visit_id        bigint references public.visits (id),
  recorded_by     uuid references public.user_profiles (user_id) on delete set null,
  created_at      timestamptz not null default now(),
  check (expected_end_at > starts_at),
  check (ended_at >= starts_at)
);
create index service_disruptions_time_idx on public.service_disruptions (starts_at);
comment on table public.service_disruptions is 'Emergencies, earthquakes, power outages and so on. Booked times after it move automatically, and move back if it ends early.';
comment on column public.service_disruptions.station_id is 'Empty = the whole RHU.';
comment on column public.service_disruptions.blocks_calls is 'True stops Call next (earthquake). False only delays it (an emergency being attended).';
comment on column public.service_disruptions.expected_end_at is 'Empty = unknown; later bookings that day are marked Please reschedule.';
comment on column public.service_disruptions.public_message is 'Shown on the display and phones. Never names a patient or a condition.';

create table public.public_queue_board (
  queue_entry_id bigint primary key references public.queue_entries (id) on delete cascade,
  queue_date     date not null,
  queue_label    text not null,
  station_id     text not null references public.stations (station_id),
  service_id     text not null references public.services (service_id),
  status         public.queue_status not null check (status in ('waiting', 'called', 'in_service')),
  is_priority    boolean not null default false,
  sort_key       numeric not null,
  called_at      timestamptz,
  updated_at     timestamptz not null default now()
);
create index public_queue_board_date_idx on public.public_queue_board (queue_date, station_id, sort_key);
comment on table public.public_queue_board is 'The ONLY queue data readable without login: number, station, service, status, priority-lane yes/no. Written by trigger. A table (not a view) because Realtime cannot stream views.';
comment on column public.public_queue_board.sort_key is 'Queue order. Patients ahead = waiting rows at the same station with a smaller sort_key.';

create table private.queue_counters (
  visit_date   date not null,
  queue_prefix text not null,
  last_number  integer not null,
  primary key (visit_date, queue_prefix)
);
alter table private.queue_counters enable row level security;

create function private.can_access_visit(p_visit_id bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.has_role('health_staff') and exists (
    select 1 from public.queue_entries q
    join public.staff_station_assignments a on a.station_id = q.station_id and a.ended_at is null and a.staff_id = (select auth.uid())
    where q.visit_id = p_visit_id)
$$;
create function private.health_staff_sees_patient(p_patient_id bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.has_role('health_staff') and exists (
    select 1 from public.visits v join public.queue_entries q on q.visit_id = v.id
    join public.staff_station_assignments a on a.station_id = q.station_id and a.ended_at is null and a.staff_id = (select auth.uid())
    where v.patient_id = p_patient_id)
$$;
create function private.owns_visit(p_visit_id bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.visits v where v.id = p_visit_id and private.owns_patient(v.patient_id))
$$;
