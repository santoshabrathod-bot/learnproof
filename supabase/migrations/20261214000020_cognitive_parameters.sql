-- Cognitive framework Phase 1: canonical P1-P6, grade-band weights, mastery bands, scoring config.
-- Nothing here changes how existing results are scored; it adds the data the new engine will read.

create table public.cognitive_parameters (
  code text primary key check (code ~ '^P[1-6]$'),
  sort_order smallint not null unique check (sort_order between 1 and 6),
  name text not null,
  short_name text not null,
  legacy_key public.assessment_dimension not null unique,
  mechanism text not null
);
alter table public.cognitive_parameters enable row level security;
create policy cognitive_parameters_read on public.cognitive_parameters for select to authenticated using (true);
create trigger cognitive_parameters_immutable before update or delete on public.cognitive_parameters
  for each row execute function public.reject_mutation();

insert into public.cognitive_parameters (code, sort_order, name, short_name, legacy_key, mechanism) values
  ('P1', 1, 'Remembering Information (Recall)', 'Recall', 'recall', 'Retrieval from long-term memory without contextual cues.'),
  ('P2', 2, 'Understanding of Concepts (Concept Clarity)', 'Concept Clarity', 'concept_clarity', 'Translating, summarising and distinguishing core principles from misconceptions.'),
  ('P3', 3, 'Logical Reasoning (Reasoning Strength)', 'Logical Reasoning', 'reasoning', 'Deductive and inductive inference, cause-and-effect chains, pattern recognition.'),
  ('P4', 4, 'Application of Knowledge (Transfer)', 'Application', 'application', 'Applying abstract rules to novel, real-world or unfamiliar contexts.'),
  ('P5', 5, 'Extent of Understanding Question (Comprehension)', 'Comprehension', 'comprehension', 'Decoding the prompt, identifying constraints, filtering noise, mapping data.'),
  ('P6', 6, 'Independent Problem Solving', 'Independent Solving', 'independent_execution', 'Multi-step planning, self-monitoring and combining concepts without scaffolding.');

-- Weights per grade band. Versioned and append-only; a version is only readable once it is valid.
-- Classes 5-7 give one shared weight to P4 and P6 (weight null, combined_group set); the split is an open decision.
create table public.grade_band_weightages (
  id uuid primary key default gen_random_uuid(),
  version integer not null check (version > 0),
  band_code text not null check (band_code in ('5-7', '8-10', '11-12')),
  parameter_code text not null references public.cognitive_parameters (code),
  weight numeric(5, 2) check (weight is null or (weight >= 0 and weight <= 100)),
  combined_group text check (combined_group is null or combined_group ~ '^[a-z0-9_]+$'),
  combined_weight numeric(5, 2) check (combined_weight is null or (combined_weight >= 0 and combined_weight <= 100)),
  created_at timestamptz not null default now(),
  unique (version, band_code, parameter_code),
  check ((weight is not null and combined_group is null and combined_weight is null)
      or (weight is null and combined_group is not null and combined_weight is not null))
);
alter table public.grade_band_weightages enable row level security;
create policy grade_band_weightages_read on public.grade_band_weightages for select to authenticated using (true);
create trigger grade_band_weightages_append_only before update or delete on public.grade_band_weightages
  for each row execute function public.reject_mutation();

-- Every band of a version must total 100; members of a combined group must agree on its weight.
create function public.grade_band_weights_valid(p_version integer) returns boolean
language sql stable set search_path = '' as $$
  with b as (
    select band_code,
           sum(coalesce(weight, 0)) as fixed,
           count(*) as n
    from public.grade_band_weightages where version = p_version group by band_code),
  g as (
    select band_code, combined_group, min(combined_weight) as lo, max(combined_weight) as hi
    from public.grade_band_weightages
    where version = p_version and combined_group is not null group by band_code, combined_group),
  gs as (select band_code, sum(lo) as total, bool_and(lo = hi) as agree from g group by band_code)
  select (select count(*) from b) = 3
    and not exists (select 1 from b where n <> 6)
    and not exists (
      select 1 from b left join gs using (band_code)
      where b.fixed + coalesce(gs.total, 0) <> 100 or coalesce(gs.agree, true) = false)
$$;

-- P-order per band from the blueprint: P1, P2, P3 reasoning, P4 application, P5 comprehension, P6 independent.
insert into public.grade_band_weightages (version, band_code, parameter_code, weight, combined_group, combined_weight) values
  (1, '5-7', 'P1', 30, null, null), (1, '5-7', 'P2', 30, null, null),
  (1, '5-7', 'P3', 15, null, null), (1, '5-7', 'P5', 15, null, null),
  (1, '5-7', 'P4', null, 'application_independent', 10), (1, '5-7', 'P6', null, 'application_independent', 10),
  (1, '8-10', 'P1', 15, null, null), (1, '8-10', 'P2', 25, null, null), (1, '8-10', 'P3', 20, null, null),
  (1, '8-10', 'P4', 15, null, null), (1, '8-10', 'P5', 15, null, null), (1, '8-10', 'P6', 10, null, null),
  (1, '11-12', 'P1', 10, null, null), (1, '11-12', 'P2', 20, null, null), (1, '11-12', 'P3', 20, null, null),
  (1, '11-12', 'P4', 20, null, null), (1, '11-12', 'P5', 15, null, null), (1, '11-12', 'P6', 15, null, null);

create function public.band_for_class(p_level integer) returns text
language sql immutable set search_path = '' as $$
  select case when p_level between 5 and 7 then '5-7' when p_level between 8 and 10 then '8-10'
              when p_level between 11 and 12 then '11-12' end
$$;

-- Scoring configuration (all editable data, versioned).
insert into public.app_config (key, version, value) values
  ('scoring.mastery_bands', 1, '[
    {"min":80,"max":100,"code":"mastered","label":"Mastered","colour":"emerald","meaning":"Consistent, reliable execution across both simple and complex items."},
    {"min":60,"max":79,"code":"developing","label":"Developing","colour":"teal","meaning":"Solid grasp on standard items; occasional slips under higher cognitive load."},
    {"min":40,"max":59,"code":"emerging","label":"Emerging","colour":"amber","meaning":"Inconsistent; succeeds when hints or familiar phrasing exist, falters on twists."},
    {"min":0,"max":39,"code":"priority_focus","label":"Priority Focus","colour":"coral","meaning":"Main bottleneck; needs targeted intervention."}]'::jsonb),
  ('scoring.composite_indices', 1, '{
    "foundation":{"label":"Foundation Index","weights":{"P1":0.45,"P2":0.55}},
    "competency":{"label":"CBSE Competency Index","weights":{"P3":0.25,"P4":0.30,"P5":0.20,"P6":0.25}}}'::jsonb),
  ('scoring.evidence_min_marks', 1, '2.5'::jsonb),
  ('scoring.independence_adjustment', 1, '{"gap_threshold":25,"penalty_factor":0.4}'::jsonb),
  ('scoring.remediation_trigger_below', 1, '50'::jsonb),
  ('scoring.grade_band_weights_version', 1, '1'::jsonb),
  ('scoring.framework_version', 1, '"cognitive-v1"'::jsonb);

-- Existing prototype results keep a label; new engine results will carry their own.
alter table public.assessment_results add column scoring_version text not null default 'prototype-v1';

revoke insert, update, delete on public.cognitive_parameters, public.grade_band_weightages from authenticated;
revoke all on public.cognitive_parameters, public.grade_band_weightages from anon;
revoke execute on function public.grade_band_weights_valid(integer), public.band_for_class(integer) from public, anon;
grant execute on function public.grade_band_weights_valid(integer), public.band_for_class(integer) to authenticated;
