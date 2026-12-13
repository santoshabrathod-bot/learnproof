-- LearnProof Phase 1 · 0002 curriculum
-- Board -> academic year -> class -> subject -> chapter -> topic -> learning outcome.
-- Curriculum is data: updates never need a code change.

create table public.curriculum_boards (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.academic_years (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references public.curriculum_boards (id) on delete restrict,
  label text not null check (label ~ '^[0-9]{4}-[0-9]{2}$'),
  starts_on date not null,
  ends_on date not null check (ends_on > starts_on),
  is_current boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (board_id, label)
);
create unique index academic_years_one_current on public.academic_years (board_id) where is_current;

create table public.curriculum_versions (
  id uuid primary key default gen_random_uuid(),
  academic_year_id uuid not null references public.academic_years (id) on delete restrict,
  label text not null,
  source_note text not null,
  status text not null default 'draft' check (status in ('draft', 'published', 'retired')),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (academic_year_id, label)
);

create table public.classes (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references public.curriculum_boards (id) on delete restrict,
  level smallint not null check (level between 1 and 12),
  name text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (board_id, level)
);

create table public.subjects (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[A-Z_]{2,16}$'),
  name text not null,
  -- True only once blueprints, rubrics and reviewed items exist (Phase 2).
  assessment_ready boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.class_subjects (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes (id) on delete cascade,
  subject_id uuid not null references public.subjects (id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (class_id, subject_id)
);

create table public.chapters (
  id uuid primary key default gen_random_uuid(),
  curriculum_version_id uuid not null references public.curriculum_versions (id) on delete restrict,
  class_id uuid not null references public.classes (id) on delete restrict,
  subject_id uuid not null references public.subjects (id) on delete restrict,
  number smallint not null check (number > 0),
  title text not null,
  textbook text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (curriculum_version_id, class_id, subject_id, number)
);

create table public.topics (
  id uuid primary key default gen_random_uuid(),
  chapter_id uuid not null references public.chapters (id) on delete restrict,
  title text not null check (char_length(title) between 2 and 160),
  sort_order smallint not null default 0,
  -- Student-entered topics wait for admin review before others see them.
  is_custom boolean not null default false,
  status text not null default 'active' check (status in ('active', 'pending_review', 'retired')),
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.learning_outcomes (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.topics (id) on delete cascade,
  code text not null,
  description text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (topic_id, code)
);

create index chapters_class_subject_idx on public.chapters (class_id, subject_id, number);
create index topics_chapter_idx on public.topics (chapter_id, sort_order);
create index topics_title_search_idx on public.topics using gin (to_tsvector('simple', title));
create index chapters_title_search_idx on public.chapters using gin (to_tsvector('simple', title));

create trigger curriculum_boards_updated before update on public.curriculum_boards for each row execute function public.set_updated_at();
create trigger academic_years_updated before update on public.academic_years for each row execute function public.set_updated_at();
create trigger curriculum_versions_updated before update on public.curriculum_versions for each row execute function public.set_updated_at();
create trigger classes_updated before update on public.classes for each row execute function public.set_updated_at();
create trigger subjects_updated before update on public.subjects for each row execute function public.set_updated_at();
create trigger chapters_updated before update on public.chapters for each row execute function public.set_updated_at();
create trigger topics_updated before update on public.topics for each row execute function public.set_updated_at();
create trigger learning_outcomes_updated before update on public.learning_outcomes for each row execute function public.set_updated_at();

-- A student's registered topic: what they learned elsewhere, where and when.
create type public.learning_source as enum ('school', 'tuition', 'self_study', 'other');

create table public.student_topics (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  topic_id uuid not null references public.topics (id) on delete restrict,
  learning_source public.learning_source not null,
  learned_on date not null,
  confidence smallint check (confidence between 1 and 5),
  registered_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (student_id, topic_id)
);
create index student_topics_student_idx on public.student_topics (student_id, created_at desc);
create index student_topics_topic_idx on public.student_topics (topic_id);
create trigger student_topics_updated before update on public.student_topics for each row execute function public.set_updated_at();
