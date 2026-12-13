-- LearnProof Phase 1 · 0003 tuition centres, teachers, batches, enrolments.
-- The student record never belongs to a centre: centres see it only through an
-- active enrolment that a parent approved.

create table public.institutions (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 120),
  city text check (city is null or char_length(city) <= 80),
  created_by uuid not null references public.profiles (id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.institution_members (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  role text not null check (role in ('owner', 'teacher')),
  status text not null default 'active' check (status in ('active', 'inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (institution_id, profile_id)
);

create table public.batches (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  class_level smallint check (class_level between 5 and 12),
  subject_id uuid references public.subjects (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (institution_id, name)
);

create table public.student_enrollments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  institution_id uuid not null references public.institutions (id) on delete cascade,
  batch_id uuid references public.batches (id) on delete set null,
  status text not null default 'active' check (status in ('active', 'ended')),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  approved_by_parent_id uuid references public.parents (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index enrollments_one_active on public.student_enrollments (student_id, institution_id) where status = 'active';

-- What the parent agreed to share with the centre. subject_id null = all subjects.
create table public.enrollment_share_grants (
  id uuid primary key default gen_random_uuid(),
  enrollment_id uuid not null references public.student_enrollments (id) on delete cascade,
  subject_id uuid references public.subjects (id) on delete cascade,
  granted_by_parent_id uuid not null references public.parents (id) on delete cascade,
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.institution_invites (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions (id) on delete cascade,
  kind text not null check (kind in ('teacher', 'student')),
  code text not null unique,
  batch_id uuid references public.batches (id) on delete set null,
  created_by uuid not null references public.profiles (id) on delete cascade,
  expires_at timestamptz not null default now() + interval '14 days',
  max_uses integer not null default 1 check (max_uses between 1 and 500),
  use_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index members_profile_idx on public.institution_members (profile_id) where status = 'active';
create index batches_institution_idx on public.batches (institution_id);
create index enrollments_institution_idx on public.student_enrollments (institution_id, batch_id) where status = 'active';
create index enrollments_student_idx on public.student_enrollments (student_id);
create index share_grants_enrollment_idx on public.enrollment_share_grants (enrollment_id) where revoked_at is null;
create index institution_invites_inst_idx on public.institution_invites (institution_id);

create trigger institutions_updated before update on public.institutions for each row execute function public.set_updated_at();
create trigger institution_members_updated before update on public.institution_members for each row execute function public.set_updated_at();
create trigger batches_updated before update on public.batches for each row execute function public.set_updated_at();
create trigger student_enrollments_updated before update on public.student_enrollments for each row execute function public.set_updated_at();
create trigger share_grants_updated before update on public.enrollment_share_grants for each row execute function public.set_updated_at();
create trigger institution_invites_updated before update on public.institution_invites for each row execute function public.set_updated_at();
