-- 06 Appointments (GUI Fig. 6-9; flowchart Fig. 3, 4, 8).

create sequence private.reference_no_seq;

create table public.appointments (
  id               bigint generated always as identity primary key,
  reference_no     text not null unique,
  patient_id       bigint not null references public.patients (id),
  service_id       text not null references public.services (service_id),
  slot_id          bigint not null references public.schedule_slots (id),
  appointment_date date not null,
  starts_at        time not null,
  slot_position    smallint not null default 1 check (slot_position > 0),
  booked_turn_at   timestamptz not null default now(),
  expected_at      timestamptz not null default now(),
  delay_message    text,
  queue_prefix     text,
  queue_number     integer,
  queue_label      text,
  status           public.appointment_status not null default 'booked',
  booking_channel  public.booking_channel not null default 'online',
  visit_type       public.visit_type,
  stated_patient_no text,
  purpose_code     text references public.visit_purposes (purpose_code),
  reason_for_consultation text,
  is_urgent        boolean not null default false,
  needs_reschedule boolean not null default false,
  needs_reschedule_reason text,
  reschedule_count smallint not null default 0,
  checked_in_at    timestamptz,
  checked_in_by    uuid references public.staff_profiles (user_id),
  cancelled_at     timestamptz,
  cancellation_reason text,
  no_show_at       timestamptz,
  completed_at     timestamptz,
  recorded_by      uuid references public.user_profiles (user_id) on delete set null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (status not in ('checked_in', 'completed') or checked_in_at is not null),
  check (status <> 'cancelled' or cancelled_at is not null),
  check (status <> 'no_show' or no_show_at is not null)
);
create unique index appointments_one_active_per_service_day on public.appointments (patient_id, service_id, appointment_date)
  where status in ('booked', 'checked_in');
create unique index appointments_one_per_place on public.appointments (slot_id, appointment_date, slot_position) where status in ('booked', 'checked_in', 'completed');
create unique index appointments_queue_number_key on public.appointments (appointment_date, queue_prefix, queue_number);
create index appointments_slot_date_active_idx on public.appointments (slot_id, appointment_date) where status in ('booked', 'checked_in', 'completed');
create index appointments_date_status_idx on public.appointments (appointment_date, status);
comment on table public.appointments is 'Capacity is enforced inside the transaction, so the last slot cannot be taken twice.';
comment on column public.appointments.reference_no is 'IQ-000123, assigned by the database. Unchanged when rescheduled.';
comment on column public.appointments.queue_label is 'Queue number reserved at booking. The visit uses it at check-in. Changes only when moved to another date or service.';
comment on column public.appointments.slot_position is 'Place within the time slot, 1 to the slot capacity.';
comment on column public.appointments.expected_at is 'Estimated turn, shown when booking: slot start + (place - 1) x minutes the service takes. Moves by itself when a disruption delays the queue.';
comment on column public.appointments.booked_turn_at is 'The turn given at booking, before any delay.';
comment on column public.appointments.starts_at is 'Copied from the slot when booked or moved.';
comment on column public.appointments.stated_patient_no is 'What a returning patient typed (GUI Fig. 7). Not used to look up records.';
comment on column public.appointments.is_urgent is 'From the purpose or service. Tells staff to expect an urgent case; it does not change the queue.';
comment on column public.appointments.purpose_code is 'Purpose of the visit chosen by the patient. reason_for_consultation holds optional details.';

