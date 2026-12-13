-- LearnProof Phase 1 · 0001 identity, consent and shared helpers
-- Every table: uuid id, created_at, updated_at, RLS enabled (policies in 0005).

create extension if not exists pgcrypto;

create type public.user_role as enum ('student', 'parent', 'educator', 'admin');
create type public.consent_status as enum ('pending', 'granted', 'withdrawn');
create type public.link_status as enum ('pending', 'active', 'revoked');

create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- Rejects UPDATE and DELETE on append-only history tables.
create or replace function public.reject_mutation()
returns trigger language plpgsql as $$
begin
  raise exception '% is append-only', tg_table_name using errcode = '42501';
end $$;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role public.user_role not null,
  full_name text not null check (char_length(full_name) between 1 and 120),
  phone text check (phone is null or phone ~ '^\+?[0-9]{8,15}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.parents (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null unique references public.profiles (id) on delete cascade,
  -- Set when the parent attests to being an adult (DPDP Rule 10). Stronger
  -- verification (e.g. DigiLocker token) is planned before launch.
  adult_attested_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.students (
  id uuid primary key default gen_random_uuid(),
  -- Null until the child claims a login; a parent can create the record first.
  profile_id uuid unique references public.profiles (id) on delete set null,
  full_name text not null check (char_length(full_name) between 1 and 120),
  class_level smallint not null check (class_level between 5 and 12),
  date_of_birth date check (date_of_birth is null or date_of_birth > date '2000-01-01'),
  consent_status public.consent_status not null default 'pending',
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.student_parent_links (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  parent_id uuid not null references public.parents (id) on delete cascade,
  relationship text not null default 'parent'
    check (relationship in ('mother', 'father', 'guardian', 'parent')),
  status public.link_status not null default 'active',
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (student_id, parent_id)
);

-- Append-only record of every consent decision.
create table public.consent_records (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  parent_id uuid references public.parents (id) on delete set null,
  purpose text not null check (purpose in ('platform_use', 'institution_sharing', 'ai_evaluation')),
  policy_version text not null,
  decision text not null check (decision in ('granted', 'withdrawn')),
  method text not null check (method in ('parent_created_child', 'parent_invite_code', 'parent_settings')),
  context jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- One-time codes: a child claims a parent-created record, or a parent links to
-- a self-registered student.
create table public.link_invites (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('student_claim', 'parent_link')),
  code text not null unique,
  student_id uuid not null references public.students (id) on delete cascade,
  created_by uuid not null references public.profiles (id) on delete cascade,
  expires_at timestamptz not null default now() + interval '7 days',
  used_at timestamptz,
  used_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Who did what: admin reads of student data, consent changes, invites.
create table public.audit_events (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.profiles (id) on delete set null,
  action text not null,
  entity text not null,
  entity_id uuid,
  detail jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index students_created_by_idx on public.students (created_by);
create index spl_parent_idx on public.student_parent_links (parent_id) where status = 'active';
create index spl_student_idx on public.student_parent_links (student_id);
create index consent_student_idx on public.consent_records (student_id, created_at desc);
create index link_invites_student_idx on public.link_invites (student_id);
create index audit_entity_idx on public.audit_events (entity, entity_id, created_at desc);

create trigger profiles_updated before update on public.profiles for each row execute function public.set_updated_at();
create trigger parents_updated before update on public.parents for each row execute function public.set_updated_at();
create trigger students_updated before update on public.students for each row execute function public.set_updated_at();
create trigger spl_updated before update on public.student_parent_links for each row execute function public.set_updated_at();
create trigger link_invites_updated before update on public.link_invites for each row execute function public.set_updated_at();
create trigger consent_append_only before update or delete on public.consent_records for each row execute function public.reject_mutation();
create trigger audit_append_only before update or delete on public.audit_events for each row execute function public.reject_mutation();

-- Role is fixed at sign-up. Only the service role may change it (e.g. to make an admin).
create or replace function public.protect_profile_role()
returns trigger language plpgsql as $$
begin
  if new.role is distinct from old.role and coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'role cannot be changed' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger profiles_role_guard before update on public.profiles for each row execute function public.protect_profile_role();

-- Creates the profile when Supabase Auth creates a user. Role comes from sign-up
-- metadata and may never be 'admin'.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_role public.user_role;
  v_name text;
begin
  v_role := case new.raw_user_meta_data ->> 'role'
    when 'parent' then 'parent'::public.user_role
    when 'educator' then 'educator'::public.user_role
    when 'student' then 'student'::public.user_role
    else null end;
  if v_role is null then
    raise exception 'sign-up role must be student, parent or educator';
  end if;
  v_name := nullif(trim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), '');
  insert into public.profiles (id, role, full_name)
  values (new.id, v_role, coalesce(v_name, split_part(coalesce(new.email, 'user'), '@', 1)));
  if v_role = 'parent' then
    insert into public.parents (profile_id, adult_attested_at)
    values (new.id, case when (new.raw_user_meta_data ->> 'adult_attested') = 'true' then now() end);
  end if;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();
