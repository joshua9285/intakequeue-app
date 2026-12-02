-- 04 Accounts. Passwords, sessions and reset links live in Supabase Auth (auth.users); none are stored here.

create table public.user_profiles (
  user_id        uuid primary key references auth.users (id) on delete cascade,
  account_type   public.account_type not null default 'patient',
  username       text check (username ~ '^[A-Za-z][A-Za-z0-9._-]{2,29}$'),
  mobile_number  text check (mobile_number ~ '^\+639[0-9]{9}$'),
  is_active      boolean not null default true,
  deactivated_at timestamptz,
  deactivation_reason text,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  check (is_active or deactivated_at is not null)
);
comment on table public.user_profiles is 'One row per login (patient or staff). Log in by email, mobile number or username.';
comment on column public.user_profiles.username is 'Login name, unique in any letter case. Starts with a letter, so it can never look like a mobile number. Required for staff.';
create unique index user_profiles_username_key on public.user_profiles (lower(username));
create unique index user_profiles_mobile_key on public.user_profiles (mobile_number);
comment on column public.user_profiles.mobile_number is 'Login number, saved as +639. One login per number: a family that shares a phone shares one login and adds members under it. patients.contact_number may repeat.';

create table public.staff_profiles (
  user_id            uuid primary key references public.user_profiles (user_id) on delete restrict,
  full_name          text not null check (btrim(full_name) <> ''),
  requested_position text not null,
  role               public.staff_role,
  approval_status    public.staff_approval_status not null default 'pending',
  can_enter_diagnosis  boolean not null default false,
  must_change_password boolean not null default false,
  created_by         uuid references public.staff_profiles (user_id),
  reviewed_by        uuid references public.staff_profiles (user_id),
  reviewed_at        timestamptz,
  review_note        text,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  check (approval_status <> 'approved' or role is not null)
);
comment on table public.staff_profiles is 'GUI Fig. 10. Pending staff have no access until an admin approves and sets the role.';
comment on column public.staff_profiles.can_enter_diagnosis is 'Set by an admin for doctors and other professionals allowed to record consultations and diagnosis categories.';
comment on column public.staff_profiles.must_change_password is 'True after an admin creates or resets the account; cleared when the password changes.';
comment on column public.staff_profiles.created_by is 'Admin who created the account; empty for self sign-up.';
comment on column public.staff_profiles.requested_position is 'What the applicant typed. Never used for permissions; role is.';

create table public.staff_station_assignments (
  id          bigint generated always as identity primary key,
  staff_id    uuid not null references public.staff_profiles (user_id),
  station_id  text not null references public.stations (station_id),
  assigned_at timestamptz not null default now(),
  ended_at    timestamptz,
  assigned_by uuid references public.staff_profiles (user_id),
  check (ended_at is null or ended_at >= assigned_at)
);
create unique index staff_station_assignments_current_key on public.staff_station_assignments (staff_id, station_id) where ended_at is null;
comment on table public.staff_station_assignments is 'Which station queue each health staff member may see (flowchart 7.8). History is kept.';

alter table public.calendar_exceptions add foreign key (recorded_by) references public.user_profiles (user_id) on delete set null;
alter table public.slot_overrides      add foreign key (recorded_by) references public.user_profiles (user_id) on delete set null;
alter table public.system_settings     add foreign key (updated_by)  references public.user_profiles (user_id) on delete set null;

-- Helpers used by RLS policies. SECURITY DEFINER so a policy never recurses; each one checks the caller only.
create function private.staff_role() returns public.staff_role
language sql stable security definer set search_path = '' as $$
  select s.role from public.staff_profiles s join public.user_profiles u using (user_id)
  where s.user_id = (select auth.uid()) and s.approval_status = 'approved' and u.is_active
$$;
create function private.is_staff() returns boolean
language sql stable set search_path = '' as $$ select private.staff_role() is not null $$;
create function private.has_role(variadic roles public.staff_role[]) returns boolean
language sql stable set search_path = '' as $$ select coalesce(private.staff_role() = any (roles), false) $$;
create function private.is_active_user() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.user_profiles where user_id = (select auth.uid()) and is_active)
$$;
create function private.can_diagnose() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(private.staff_role() = 'health_staff', false)
     and exists (select 1 from public.staff_profiles where user_id = (select auth.uid()) and can_enter_diagnosis)
$$;
create function private.at_station(p_station_id text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.staff_station_assignments
                 where staff_id = (select auth.uid()) and station_id = p_station_id and ended_at is null)
$$;

-- Sign-up. Metadata is user-editable, so it may only choose patient or PENDING staff; it never sets a role.
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  t public.account_type := case when m ->> 'account_type' = 'staff' then 'staff' else 'patient' end::public.account_type;
begin
  insert into public.user_profiles (user_id, account_type, username, mobile_number)
  values (new.id, t, nullif(btrim(m ->> 'username'), ''), private.normalize_mobile(m ->> 'mobile_number'));
  if t = 'staff' then
    insert into public.staff_profiles (user_id, full_name, requested_position)
    values (new.id, m ->> 'full_name', m ->> 'requested_position');
    if nullif(btrim(m ->> 'username'), '') is null then raise exception 'Staff need a username' using errcode = 'check_violation'; end if;
  end if;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

create function private.handle_password_change() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.staff_profiles set must_change_password = false where user_id = new.id and must_change_password;
  return new;
end $$;
create trigger on_auth_password_changed after update of encrypted_password on auth.users
  for each row when (old.encrypted_password is distinct from new.encrypted_password) execute function private.handle_password_change();
