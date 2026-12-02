-- 01 Foundation: schemas, controlled values (enums), shared helpers.
-- Structure only. No data rows are inserted by any migration.

create schema if not exists private;   -- never exposed through the Data API
revoke all on schema private from public;

-- Secure defaults: nothing is reachable until migration 12 grants it.
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
alter default privileges in schema public revoke execute on functions from anon, authenticated;
alter default privileges revoke execute on functions from public;

-- Accounts (GUI Fig. 2-4, 10-11; flowchart Fig. 2, 7, 16)
create type public.account_type          as enum ('patient', 'staff');
create type public.staff_role            as enum ('front_desk', 'health_staff', 'admin');
create type public.staff_approval_status as enum ('pending', 'approved', 'rejected');

-- Patient information (GUI Fig. 6; RHU Patient Information sheet)
create type public.sex                   as enum ('M', 'F');
create type public.civil_status          as enum ('single', 'married', 'widowed', 'separated', 'annulled', 'live_in', 'unknown');
create type public.philhealth_membership as enum ('member', 'dependent', 'none', 'unknown');
create type public.relationship_to_holder as enum ('self', 'child', 'spouse', 'parent', 'sibling', 'grandchild', 'grandparent', 'ward', 'other');
create type public.registration_channel  as enum ('online', 'front_desk', 'outage_encoding');
create type public.history_type          as enum ('past_medical', 'family');
create type public.consent_type          as enum ('data_privacy', 'contact_messages', 'konsulta_photo');
create type public.duplicate_status      as enum ('open', 'different_people', 'linked');

-- Answers on the paper forms
create type public.yes_no_quit           as enum ('yes', 'no', 'quit');
create type public.yes_no_unknown        as enum ('yes', 'no', 'dont_know');

-- Appointments, visits, queue (flowchart Fig. 3-5, 8-15)
create type public.appointment_status    as enum ('booked', 'checked_in', 'completed', 'cancelled', 'no_show');
create type public.booking_channel       as enum ('online', 'front_desk');
create type public.visit_type            as enum ('new', 'returning');
create type public.visit_source          as enum ('online_appointment', 'front_desk_appointment', 'walk_in');
create type public.visit_status          as enum ('active', 'completed', 'referred', 'left', 'incomplete', 'cancelled');
create type public.visit_service_status  as enum ('requested', 'completed', 'cancelled');
create type public.queue_status          as enum ('pending', 'waiting', 'called', 'in_service', 'completed',
                                                  'skipped', 'transferred', 'cancelled', 'not_needed', 'not_served');
create type public.queue_event_type      as enum ('join', 'call', 'recall', 'start_service', 'complete', 'skip', 'requeue',
                                                  'transfer', 'cancel', 'not_needed', 'not_served', 'correction');
create type public.station_kind          as enum ('vital_signs', 'assessment', 'consultation', 'pharmacy', 'other');
create type public.calendar_exception_type as enum ('holiday', 'closed', 'service_suspended', 'special_hours');
create type public.confirmation_status   as enum ('to_confirm', 'confirmed');

-- Clinical, analytics, governance
create type public.disruption_kind       as enum ('emergency', 'earthquake', 'fire', 'typhoon_or_flood', 'power_outage', 'system_down', 'staff_unavailable', 'other');
create type public.general_survey        as enum ('awake_and_alert', 'altered_sensorium');
create type public.ncd_risk_level        as enum ('lt_10', '10_to_lt_20', '20_to_lt_30', '30_to_lt_40', 'gte_40');
create type public.body_system           as enum ('heent', 'chest_breast_lungs', 'heart', 'abdomen', 'genitourinary',
                                                  'digital_rectal', 'skin_extremities', 'neurological');
create type public.vaccine_group         as enum ('children', 'adult', 'pregnant', 'elderly_immunocompromised');
create type public.simulated_dataset_kind as enum ('visits', 'weekly_counts');
create type public.forecast_method       as enum ('moving_average', 'linear_regression', 'exponential_smoothing');
create type public.privacy_request_type  as enum ('withdraw_consent', 'erase_data', 'correct_data', 'copy_of_data');
create type public.privacy_request_status as enum ('received', 'identity_verified', 'completed', 'rejected');
create type public.audit_action          as enum ('insert', 'update', 'delete', 'login', 'login_failed', 'access_denied', 'export', 'override');

-- The RHU works in Philippine time; "today" must not follow the server's UTC date.
create function private.rhu_today() returns date
language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Manila')::date $$;

-- One spelling per mobile number: 09171234567 and +639171234567 are the same login.
create function private.normalize_mobile(p text) returns text
language sql immutable set search_path = ''
as $$ select case when btrim(p) ~ '^09[0-9]{9}$' then '+63' || substr(btrim(p), 2) else nullif(btrim(p), '') end $$;
