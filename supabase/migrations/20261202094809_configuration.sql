-- 03 Configuration: everything the RHU may change without new code (flowchart Fig. 16).

create table public.stations (
  station_id     text primary key,
  name           text not null unique,
  station_kind   public.station_kind not null,
  step_order     smallint not null check (step_order > 0),
  who            text,
  schedule_note  text,
  fhsis_program  text,
  evidence       text,
  status         public.confirmation_status not null default 'to_confirm',
  status_note    text,
  expected_service_minutes numeric(5,1) check (expected_service_minutes > 0),
  servers        smallint not null default 1 check (servers > 0),
  is_paused      boolean not null default false,
  is_active      boolean not null default true,
  updated_at     timestamptz not null default now()
);
comment on table public.stations is 'Sheet ref_service rows with kind = Station (ST1-ST4).';
comment on column public.stations.servers is 'How many patients the station serves at the same time.';
comment on column public.stations.expected_service_minutes is 'Usual minutes per patient, when service_stations has no value for the service.';
comment on column public.stations.is_paused is 'Kept in step with station_pauses by a trigger; shown on the public display.';

create table public.services (
  service_id     text primary key,
  name           text not null unique,
  description    text,
  queue_prefix   text not null unique check (queue_prefix ~ '^[A-Z]{1,2}$'),
  who            text,
  schedule_note  text,
  fhsis_program  text,
  evidence       text,
  status         public.confirmation_status not null default 'to_confirm',
  status_note    text,
  min_age_years  smallint check (min_age_years >= 0),
  max_age_years  smallint check (max_age_years >= min_age_years),
  is_online_bookable boolean not null default true,
  requires_diagnosis boolean not null default false,
  is_urgent      boolean not null default false,
  urgent_message text,
  sort_order     smallint not null default 0,
  is_active      boolean not null default true,
  updated_at     timestamptz not null default now()
);
comment on table public.services is 'Services patients can avail. Planned rows: 24 services combined from RHU Lucban (photo 1) and RHU Luisiana (photo 2). See docs/database/README.md.';
comment on column public.services.is_urgent is 'Births, fresh animal bites: still bookable, but the booking screen shows urgent_message (come at once) and staff see the booking marked urgent.';
comment on column public.services.requires_diagnosis is 'True when Consultation cannot be completed without a diagnosis category. False for e.g. immunization of a healthy baby.';
comment on column public.services.queue_prefix is 'Letter(s) of the queue number, e.g. A in A-014 (GUI Fig. 12-15).';

create table public.service_stations (
  service_id  text not null references public.services (service_id) on delete cascade,
  station_id  text not null references public.stations (station_id),
  step_order  smallint not null check (step_order > 0),
  is_optional boolean not null default false,
  expected_minutes numeric(5,1) check (expected_minutes > 0),
  primary key (service_id, station_id),
  unique (service_id, step_order)
);
comment on table public.service_stations is 'Station route of each service (flowchart 10.7). Optional steps, e.g. Pharmacy, may be closed as Not needed.';

comment on column public.service_stations.expected_minutes is 'Usual minutes this service takes at this station, e.g. 2 for getting medicine, much longer for a birth. Real averages replace it after 10 completed services.';

create table public.visit_purposes (
  purpose_code text primary key check (purpose_code ~ '^[a-z0-9_]+$'),
  label        text not null unique,
  service_id   text references public.services (service_id),
  asks_details boolean not null default false,
  is_urgent    boolean not null default false,
  sort_order   smallint not null default 0,
  is_active    boolean not null default true,
  updated_at   timestamptz not null default now()
);
comment on table public.visit_purposes is 'What the patient picks online as the purpose of the visit: check-up, cough and wants medicine, vaccination. Not a symptom checklist; nurses and doctors do the assessment.';
comment on column public.visit_purposes.service_id is 'Service suggested for this purpose.';
comment on column public.visit_purposes.is_urgent is 'Shows "come at once" on the booking screen and marks the booking urgent for staff.';

create table public.rhu_hours (
  weekday     smallint primary key check (weekday between 1 and 7),
  opens_at    time,
  closes_at   time,
  lunch_start time,
  lunch_end   time,
  is_open     boolean not null default true,
  updated_at  timestamptz not null default now(),
  check (not is_open or (opens_at is not null and closes_at is not null and closes_at > opens_at)),
  check ((lunch_start is null) = (lunch_end is null) and (lunch_end is null or lunch_end > lunch_start))
);
comment on table public.rhu_hours is 'RHU opening hours. weekday: ISO, 1 = Monday to 7 = Sunday.';

create table public.service_schedules (
  id               bigint generated always as identity primary key,
  service_id       text not null references public.services (service_id) on delete cascade,
  weekday          smallint not null check (weekday between 1 and 7),
  starts_at        time not null,
  ends_at          time not null,
  walk_in_capacity smallint not null check (walk_in_capacity > 0),
  effective_from   date not null default private.rhu_today(),
  effective_to     date,
  is_active        boolean not null default true,
  updated_at       timestamptz not null default now(),
  check (ends_at > starts_at),
  check (effective_to is null or effective_to >= effective_from)
);
create index service_schedules_service_weekday_idx on public.service_schedules (service_id, weekday) where is_active;
comment on table public.service_schedules is 'Days and hours of each service, with the daily walk-in capacity (flowchart 9.14, 16.8).';

create table public.schedule_slots (
  id              bigint generated always as identity primary key,
  schedule_id     bigint not null references public.service_schedules (id) on delete cascade,
  starts_at       time not null,
  ends_at         time not null,
  online_capacity smallint not null check (online_capacity > 0),
  is_active       boolean not null default true,
  updated_at      timestamptz not null default now(),
  unique (schedule_id, starts_at),
  check (ends_at > starts_at)
);
comment on table public.schedule_slots is 'Bookable time slots (GUI Fig. 8). Capacity is per slot per date.';

create table public.slot_overrides (
  slot_id         bigint not null references public.schedule_slots (id) on delete cascade,
  slot_date       date not null,
  is_open         boolean not null default true,
  online_capacity smallint check (online_capacity > 0),
  reason          text not null,
  recorded_by     uuid,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  primary key (slot_id, slot_date)
);
comment on table public.slot_overrides is 'Closes one slot, or changes its capacity, on one date only, e.g. no doctor that morning. Whole-day closures are in calendar_exceptions.';
comment on column public.slot_overrides.online_capacity is 'Capacity for that date; empty keeps the usual capacity.';

create table public.calendar_exceptions (
  id             bigint generated always as identity primary key,
  exception_date date not null,
  service_id     text references public.services (service_id) on delete cascade,
  exception_type public.calendar_exception_type not null,
  opens_at       time,
  closes_at      time,
  reason         text not null,
  recorded_by    uuid,
  created_at     timestamptz not null default now(),
  unique nulls not distinct (exception_date, service_id),
  check (exception_type <> 'service_suspended' or service_id is not null),
  check (exception_type <> 'special_hours' or (opens_at is not null and closes_at is not null and closes_at > opens_at))
);
comment on table public.calendar_exceptions is 'Holidays, closures, suspensions, special hours. service_id null = whole RHU.';

create table public.priority_groups (
  priority_group_code text primary key,
  label         text not null unique,
  min_age_years smallint,
  max_age_years smallint,
  status        public.confirmation_status not null default 'to_confirm',
  is_active     boolean not null default true,
  updated_at    timestamptz not null default now()
);
comment on table public.priority_groups is 'Senior citizen, PWD and pregnant only. Children are not a priority group. Staff confirm priority; ages are hints only.';

create table public.system_settings (
  setting_key   text primary key check (setting_key ~ '^[a-z0-9_]+$'),
  setting_value jsonb not null,
  description   text not null,
  status        public.confirmation_status not null default 'to_confirm',
  updated_by    uuid,
  updated_at    timestamptz not null default now()
);
comment on table public.system_settings is 'RHU rules as key/value: booking window, no-show cutoff, recall limit, small-count threshold, minimum forecast weeks, etc.';
