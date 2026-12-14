-- Cognitive framework Phase 2: question archetypes, weight vectors, rubrics, blueprints, review status.
-- Data structure only. The scoring engine (Phase 3) will read it; existing assessments are unchanged.

create function public.vector_total(p_v numeric[]) returns numeric
language sql immutable set search_path = '' as $$ select coalesce(sum(x), 0) from unnest(p_v) x $$;

create table public.question_archetypes (
  code text primary key check (code ~ '^[a-z0-9_]+$'),
  name text not null,
  primary_parameter text not null references public.cognitive_parameters (code),
  default_vector numeric[] not null check (
    array_length(default_vector, 1) = 6 and abs(public.vector_total(default_vector) - 1) < 0.0001),
  design_rules text not null,
  marking_mode text not null check (marking_mode in ('machine', 'rubric')),
  sort_order smallint not null default 0
);
alter table public.question_archetypes enable row level security;
create policy question_archetypes_admin on public.question_archetypes for select to authenticated using (public.is_admin());

-- Default vectors are from the blueprint tables (4.1) and its sample test; admins may set other vectors per question.
insert into public.question_archetypes (code, name, primary_parameter, default_vector, design_rules, marking_mode, sort_order) values
  ('pure_recall', 'Pure recall', 'P1', '{1,0,0,0,0,0}', 'Unprompted retrieval: no word bank, no recognition-only MCQ. Definitions, fill in the blanks, labelling.', 'rubric', 1),
  ('conceptual_trap', 'Conceptual trap (why is X false)', 'P2', '{0,0.8,0.2,0,0,0}', 'Give a flawed statement or common misconception; ask why it is wrong, in plain words.', 'rubric', 2),
  ('assertion_reasoning', 'Assertion and reasoning', 'P3', '{0,0.3,0.7,0,0,0}', 'Assertion and reason to evaluate; if X changes, what happens to Y and Z, with little arithmetic.', 'rubric', 3),
  ('case_transfer', 'Case-based transfer', 'P4', '{0.2,0,0,0.5,0.3,0}', 'A taught concept placed in a real-life situation not in the textbook; may include distractor numbers.', 'rubric', 4),
  ('noise_filtering', 'Noise-filtering prompt', 'P5', '{0,0,0,0.2,0.8,0}', 'Information-dense prompt with distractors; ask what is given and asked, without solving.', 'rubric', 5),
  ('scaffolded_multistep', 'Scaffolded multi-step problem', 'P4', '{0,0,0,0.6,0.1,0.3}', 'Same-difficulty partner of an unscaffolded problem, split into guided steps.', 'rubric', 6),
  ('unscaffolded_synthesis', 'Unscaffolded multi-concept synthesis', 'P6', '{0,0.2,0,0.2,0,0.6}', 'Combines two or more chapters with no hints and no sub-parts.', 'rubric', 7),
  ('legacy_single_dimension', 'Prototype single-dimension item', 'P1', '{1,0,0,0,0,0}', 'Prototype questions from before the framework; vector set per question from its old dimension.', 'machine', 99);

alter table public.questions
  add column archetype_code text references public.question_archetypes (code),
  add column max_marks numeric(5, 2) not null default 1 check (max_marks > 0),
  add column learning_outcome_id uuid references public.learning_outcomes (id) on delete set null,
  add column scaffold_role text check (scaffold_role in ('scaffolded', 'unscaffolded')),
  add column pair_key text check (pair_key is null or pair_key ~ '^[a-z0-9_-]+$'),
  add column passage_key text check (passage_key is null or passage_key ~ '^[a-z0-9_-]+$'),
  add column passage_text text,
  add column peel_position smallint check (peel_position between 1 and 4),
  add check ((scaffold_role is null) = (pair_key is null));
create index questions_pair_idx on public.questions (pair_key) where pair_key is not null;
create index questions_passage_idx on public.questions (passage_key) where passage_key is not null;

-- Weight vector per question, versioned and append-only; the newest version is the one in force.
create table public.question_weight_vectors (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions (id) on delete cascade,
  version integer not null check (version > 0),
  w1 numeric(4, 3) not null check (w1 between 0 and 1),
  w2 numeric(4, 3) not null check (w2 between 0 and 1),
  w3 numeric(4, 3) not null check (w3 between 0 and 1),
  w4 numeric(4, 3) not null check (w4 between 0 and 1),
  w5 numeric(4, 3) not null check (w5 between 0 and 1),
  w6 numeric(4, 3) not null check (w6 between 0 and 1),
  note text,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (question_id, version),
  check (abs(w1 + w2 + w3 + w4 + w5 + w6 - 1) < 0.0001)
);
alter table public.question_weight_vectors enable row level security;
create policy question_weight_vectors_admin on public.question_weight_vectors for select to authenticated using (public.is_admin());
create trigger question_weight_vectors_append_only before update or delete on public.question_weight_vectors
  for each row execute function public.reject_mutation();

create view public.question_weight_vectors_current with (security_invoker = true) as
  select distinct on (question_id) question_id, version, w1, w2, w3, w4, w5, w6
  from public.question_weight_vectors order by question_id, version desc;

-- Step-level marking scheme. Each step carries marks and the parameter it evidences.
create table public.scoring_rubrics (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions (id) on delete cascade,
  version integer not null check (version > 0),
  steps jsonb not null check (jsonb_typeof(steps) = 'array' and jsonb_array_length(steps) >= 1),
  expected_solution text,
  common_misconceptions jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  unique (question_id, version)
);
alter table public.scoring_rubrics enable row level security;
create policy scoring_rubrics_admin on public.scoring_rubrics for select to authenticated using (public.is_admin());
create trigger scoring_rubrics_append_only before update or delete on public.scoring_rubrics
  for each row execute function public.reject_mutation();

-- A blueprint is a named, versioned form: which questions, in what order and section.
create table public.assessment_blueprints (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  topic_id uuid not null references public.topics (id) on delete restrict,
  version integer not null default 1 check (version > 0),
  status text not null default 'draft' check (status in ('draft', 'active', 'retired')),
  total_marks numeric(6, 2),
  time_minutes smallint,
  created_at timestamptz not null default now(),
  unique (topic_id, name, version)
);
alter table public.assessment_blueprints enable row level security;
create policy assessment_blueprints_admin on public.assessment_blueprints for select to authenticated using (public.is_admin());

create table public.assessment_question_mappings (
  blueprint_id uuid not null references public.assessment_blueprints (id) on delete cascade,
  question_id uuid not null references public.questions (id) on delete restrict,
  position smallint not null check (position > 0),
  section text,
  primary key (blueprint_id, question_id),
  unique (blueprint_id, position)
);
alter table public.assessment_question_mappings enable row level security;
create policy assessment_question_mappings_admin on public.assessment_question_mappings for select to authenticated using (public.is_admin());

-- Review history: each row is one decision about one question. The newest row is the current status.
create table public.assessment_review_status (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions (id) on delete cascade,
  status text not null check (status in ('draft', 'in_review', 'approved', 'rejected', 'retired')),
  reviewer_role text check (reviewer_role in ('subject_expert', 'teacher', 'admin')),
  reviewer_id uuid references public.profiles (id) on delete set null,
  note text,
  created_at timestamptz not null default now()
);
create index assessment_review_status_q on public.assessment_review_status (question_id, created_at desc);
alter table public.assessment_review_status enable row level security;
create policy assessment_review_status_admin on public.assessment_review_status for select to authenticated using (public.is_admin());
create trigger assessment_review_status_append_only before update or delete on public.assessment_review_status
  for each row execute function public.reject_mutation();

create view public.assessment_review_status_current with (security_invoker = true) as
  select distinct on (question_id) question_id, status, reviewer_role, reviewer_id, note, created_at
  from public.assessment_review_status order by question_id, created_at desc;

-- Is a question complete enough for the new engine? Returns the missing pieces, empty when ready.
create function public.question_framework_gaps(p_question uuid) returns text[]
language sql stable set search_path = '' as $$
  select array_remove(array[
    case when q.archetype_code is null then 'archetype' end,
    case when not exists (select 1 from public.question_weight_vectors v where v.question_id = q.id) then 'weight_vector' end,
    case when q.learning_outcome_id is null then 'learning_outcome' end,
    case when not exists (select 1 from public.scoring_rubrics r where r.question_id = q.id) then 'rubric' end,
    case when not exists (select 1 from public.question_keys k where k.question_id = q.id) then 'expected_solution' end,
    case when coalesce((select s.status from public.assessment_review_status_current s where s.question_id = q.id), 'draft') <> 'approved' then 'expert_review' end
  ], null)
  from public.questions q where q.id = p_question
$$;

-- Backfill the 24 prototype questions: one dimension each, one mark, vector 1.0 on that parameter.
update public.questions set archetype_code = 'legacy_single_dimension';
insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
select q.id, 1,
  (p.code = 'P1')::int, (p.code = 'P2')::int, (p.code = 'P3')::int,
  (p.code = 'P4')::int, (p.code = 'P5')::int, (p.code = 'P6')::int,
  'Backfilled from prototype dimension'
from public.questions q join public.cognitive_parameters p on p.legacy_key = q.dimension;
insert into public.assessment_review_status (question_id, status, reviewer_role, note)
select id, case status when 'approved' then 'approved' when 'retired' then 'retired' else 'draft' end,
       null, 'Backfilled from prototype status'
from public.questions;

revoke insert, update, delete on public.question_archetypes, public.question_weight_vectors, public.scoring_rubrics,
  public.assessment_blueprints, public.assessment_question_mappings, public.assessment_review_status from authenticated;
revoke all on public.question_archetypes, public.question_weight_vectors, public.scoring_rubrics, public.assessment_blueprints,
  public.assessment_question_mappings, public.assessment_review_status,
  public.question_weight_vectors_current, public.assessment_review_status_current from anon;
revoke execute on function public.question_framework_gaps(uuid), public.vector_total(numeric[]) from public, anon, authenticated;
