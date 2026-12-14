-- Cognitive framework Phase 5: remediation library, selection, assignments, outcomes.
-- Activities come from the blueprint. Durations, frequencies and success criteria are Claude drafts
-- (draft_fields) and must be reviewed by a subject expert before the library is called approved.
-- Selection is deterministic. Completing an activity never counts as improvement: only a comparable
-- reassessment can mark a criterion as met.

create table public.remediation_templates (
  id uuid primary key default gen_random_uuid(),
  code text not null check (code ~ '^[a-z0-9_]+$'),
  version integer not null check (version > 0),
  parameter_code text not null references public.cognitive_parameters (code),
  title text not null,
  instructions text not null,
  root_cause text not null,
  duration_days smallint not null check (duration_days between 1 and 90),
  frequency text not null,
  success_criterion jsonb not null,
  parent_text text not null,
  student_text text not null,
  source text not null default 'blueprint' check (source in ('blueprint', 'claude_draft')),
  draft_fields text[] not null default '{}',
  review_status text not null default 'draft' check (review_status in ('draft', 'approved', 'retired')),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (code, version),
  check (success_criterion ? 'metric' and success_criterion ? 'min_gain')
);
alter table public.remediation_templates enable row level security;
create policy remediation_templates_read on public.remediation_templates for select to authenticated using (true);
create trigger remediation_templates_append_only before update or delete on public.remediation_templates
  for each row execute function public.reject_mutation();

insert into public.remediation_templates
  (code, version, parameter_code, title, instructions, root_cause, duration_days, frequency, success_criterion, parent_text, student_text, draft_fields) values
  ('p1_active_blurting', 1, 'P1', 'Active blurting',
   'Read one NCERT sub-heading, close the book, write all recalled facts on a blank page, and check them in red pen.',
   'Passive re-reading without active retrieval; weak memory encoding.', 14, '10 minutes, 4 days a week',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Short daily recall drills at home will build this base.', 'Close your NCERT book after one page, write down everything you remember, and check what you missed.',
   '{duration_days,frequency,success_criterion}'),
  ('p1_spaced_flashcards', 1, 'P1', 'Spaced flashcards',
   'Turn NCERT bold terms, equations, dates and formulas into flashcards and revise them on Day 1, Day 3 and Day 7.',
   'Passive re-reading without active retrieval; weak memory encoding.', 14, '10 minutes on Day 1, 3 and 7, repeated',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Flashcards on a Day 1, Day 3, Day 7 schedule help facts stay in memory.', 'Make cards for key terms and formulas and test yourself on Day 1, Day 3 and Day 7.',
   '{duration_days,frequency,success_criterion}'),
  ('p2_feynman', 1, 'P2', 'Feynman simplification',
   'Explain one NCERT concept as if teaching a Class 4 child, without textbook jargon.',
   'Memorising definitions or steps without a mental model of the concept.', 14, 'One concept, 3 days a week',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Ask your child to explain a topic in simple words, as if to a younger child.', 'Before solving exercises, ask: how would I explain this in simple words, without jargon?',
   '{duration_days,frequency,success_criterion}'),
  ('p2_ncert_in_text', 1, 'P2', 'NCERT in-text and Exemplar drills',
   'Work through the NCERT Think and Discuss boxes and the conceptual MCQs in the Exemplar for the chapter.',
   'Memorising definitions or steps without a mental model of the concept.', 14, '15 minutes, 4 days a week',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Focus on the Think and Discuss activity boxes and Exemplar concept questions, not extra worksheets.', 'Do the Think and Discuss boxes and the Exemplar concept questions for this chapter.',
   '{duration_days,frequency,success_criterion}'),
  ('p3_if_then_flowcharts', 1, 'P3', 'If-then flowcharting',
   'Map a Science or Social Science process as Cause, Mechanism, Effect arrow chains instead of paragraphs.',
   'Jumping to conclusions; not tracing multi-step cause-and-effect chains.', 14, 'One chart, 3 days a week',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Practising If-Then flowcharts will give your child more structured thinking.', 'Map topics with Cause, Mechanism, Effect arrows so you see every middle step.',
   '{duration_days,frequency,success_criterion}'),
  ('p3_assertion_reason', 1, 'P3', 'Assertion-reason reverse engineering',
   'For each assertion-reason item, write one sentence explaining how the Reason proves or contradicts the Assertion.',
   'Jumping to conclusions; not tracing multi-step cause-and-effect chains.', 14, '3 items, 3 days a week',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Writing a one-line link between Reason and Assertion builds careful reasoning.', 'Write one sentence that bridges the Reason and the Assertion before you choose an option.',
   '{duration_days,frequency,success_criterion}'),
  ('p4_real_world_mapping', 1, 'P4', 'Textbook-to-real-world mapping',
   'Pick 3 everyday situations for each chapter and name the NCERT law or rule that governs each.',
   'Treating chapters as textbook exercises instead of rules that work in real life.', 21, 'One chapter a week',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Ask your child where the rule from a chapter shows up at home or outside.', 'After every chapter, ask: where does this rule show up in everyday life?',
   '{duration_days,frequency,success_criterion}'),
  ('p4_unseen_cases', 1, 'P4', 'Unseen case-based passages',
   'Solve 2 CBSE competency passages a week and name the chapter behind each before reading the sub-questions.',
   'Treating chapters as textbook exercises instead of rules that work in real life.', 21, '2 passages a week',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Two unseen case passages a week prepares your child for case-study questions.', 'Find the chapter behind a passage before you read its questions.',
   '{duration_days,frequency,success_criterion}'),
  ('p5_cubes_no_solving', 1, 'P5', 'CUBES no-solving drill',
   'On 5 NCERT word problems, do not solve. Circle the numbers, Underline the question, Box the action words, Eliminate distractors and State the target units.',
   'Overload or rushing into calculation as soon as numbers appear.', 14, '5 problems, 3 days a week',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Slowing down to mark up the question first prevents marks lost to rushing.', 'Use the No-Solving Rule: circle useful numbers, cross out distractors, write what is asked in one line.',
   '{duration_days,frequency,success_criterion}'),
  ('p5_one_line_paraphrase', 1, 'P5', 'One-line paraphrasing',
   'Rewrite each 3-mark and 5-mark question in one plain sentence before answering it.',
   'Overload or rushing into calculation as soon as numbers appear.', 14, 'Every practice question',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Rewriting the question in one line first helps your child read it properly.', 'Before answering, rewrite the question as one short sentence.',
   '{duration_days,frequency,success_criterion}'),
  ('p6_faded_examples', 1, 'P6', 'Faded worked examples',
   'Practise NCERT Exemplar problems with Step 1 shown and the later steps blank, then remove Step 1 as well.',
   'Depending on a tutor or solved examples to start the first step.', 21, '2 problems, 3 days a week',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Gradually removing the first step helps your child start problems alone.', 'Start with Step 1 given, then try with nothing given.',
   '{duration_days,frequency,success_criterion}'),
  ('p6_stuck_protocol', 1, 'P6', '10-minute stuck protocol',
   'Do not look at the solution for 10 minutes. List the formulas that might fit and test one yourself.',
   'Depending on a tutor or solved examples to start the first step.', 21, 'Every hard problem',
   '{"metric":"parameter_score","min_gain":10,"measured_by":"comparable_reassessment"}',
   'Ten minutes of trying alone before checking the answer builds independence.', 'Follow the 10-minute stuck rule: list formulas that might fit and test one before checking.',
   '{duration_days,frequency,success_criterion}');

-- Assignments are the only mutable table here, and only status and its dates move.
create table public.remediation_assignments (
  id uuid primary key default gen_random_uuid(),
  result_id uuid not null references public.assessment_results (id) on delete cascade,
  student_id uuid not null references public.students (id) on delete cascade,
  topic_id uuid not null references public.topics (id) on delete restrict,
  parameter_code text not null references public.cognitive_parameters (code),
  template_code text not null,
  template_version integer not null,
  reason text not null,
  baseline_score numeric(5, 2),
  status text not null default 'assigned' check (status in ('assigned', 'in_progress', 'completed', 'dropped')),
  assigned_on date not null default current_date,
  reassess_on date not null,
  started_at timestamptz,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  foreign key (template_code, template_version) references public.remediation_templates (code, version),
  unique (result_id, template_code)
);
create index remediation_assignments_student on public.remediation_assignments (student_id, assigned_on desc);
alter table public.remediation_assignments enable row level security;
create policy remediation_assignments_read on public.remediation_assignments for select to authenticated
  using (public.can_view_student(student_id, public.topic_subject(topic_id)));

create table public.intervention_outcomes (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.remediation_assignments (id) on delete cascade,
  followup_result_id uuid not null references public.assessment_results (id) on delete cascade,
  parameter_code text not null references public.cognitive_parameters (code),
  baseline_score numeric(5, 2),
  followup_score numeric(5, 2),
  change numeric(5, 2),
  comparable boolean not null,
  verdict text not null check (verdict in ('met', 'not_met', 'not_comparable', 'insufficient_evidence')),
  created_at timestamptz not null default now(),
  unique (assignment_id, followup_result_id)
);
alter table public.intervention_outcomes enable row level security;
create policy intervention_outcomes_read on public.intervention_outcomes for select to authenticated using (
  exists (select 1 from public.remediation_assignments a where a.id = assignment_id
          and public.can_view_student(a.student_id, public.topic_subject(a.topic_id))));
create trigger intervention_outcomes_append_only before update or delete on public.intervention_outcomes
  for each row execute function public.reject_mutation();

-- Deterministic selection: every scored parameter under the trigger, plus the parameters named by firing rules,
-- lowest score first, with every template for that parameter. AI plays no part here.
create function public.cog_select_remediation(p_output jsonb, p_findings jsonb) returns jsonb
language sql stable set search_path = '' as $$
  with trig as (select (value #>> '{}')::numeric as below from public.app_config_current where key = 'scoring.remediation_trigger_below'),
  targets as (
    select p.key as parameter_code, (p.value->>'final')::numeric as score, 'below_trigger'::text as reason
    from jsonb_each(p_output->'parameters') p, trig
    where p.value->>'status' = 'scored' and (p.value->>'final')::numeric < trig.below
    union
    select rp, (p_output->'parameters'->rp->>'final')::numeric, f->>'rule_code'
    from jsonb_array_elements(coalesce(p_findings, '[]'::jsonb)) f,
         jsonb_array_elements_text(f->'remediation_parameters') rp
    where p_output->'parameters'->rp->>'status' = 'scored'),
  picked as (
    select distinct on (t.parameter_code, tpl.code) t.parameter_code, t.score, t.reason, tpl.code, tpl.version
    from targets t join public.remediation_templates tpl on tpl.parameter_code = t.parameter_code and tpl.active
    order by t.parameter_code, tpl.code, tpl.version desc, (t.reason = 'below_trigger') desc)
  select coalesce(jsonb_agg(jsonb_build_object('parameter_code', parameter_code, 'score', score,
           'reason', reason, 'template_code', code, 'template_version', version) order by score, parameter_code, code), '[]'::jsonb)
  from picked
$$;

create function public.cog_assign_remediation(p_result uuid, p_output jsonb, p_findings jsonb, p_start date default current_date)
returns integer language plpgsql security definer set search_path = '' as $$
declare r public.assessment_results; s jsonb; n integer := 0; d smallint;
begin
  select * into r from public.assessment_results where id = p_result;
  if not found then raise exception 'no such result'; end if;
  for s in select * from jsonb_array_elements(public.cog_select_remediation(p_output, p_findings)) loop
    select duration_days into d from public.remediation_templates
      where code = s->>'template_code' and version = (s->>'template_version')::integer;
    insert into public.remediation_assignments (result_id, student_id, topic_id, parameter_code, template_code, template_version,
      reason, baseline_score, assigned_on, reassess_on)
    values (p_result, r.student_id, r.topic_id, s->>'parameter_code', s->>'template_code', (s->>'template_version')::integer,
      s->>'reason', (s->>'score')::numeric, p_start, p_start + d)
    on conflict (result_id, template_code) do nothing;
    n := n + 1;
  end loop;
  return n;
end $$;

-- A parent or the student records progress on an activity. Only the status moves.
create function public.set_assignment_status(p_assignment uuid, p_status text) returns void
language plpgsql security definer set search_path = '' as $$
declare a public.remediation_assignments;
begin
  select * into a from public.remediation_assignments where id = p_assignment;
  if not found or not public.can_act_for_student(a.student_id) then raise exception 'not allowed'; end if;
  if p_status not in ('in_progress', 'completed', 'dropped') then raise exception 'invalid status'; end if;
  if a.status in ('completed', 'dropped') then raise exception 'assignment already closed'; end if;
  update public.remediation_assignments set status = p_status,
    started_at = case when p_status = 'in_progress' then coalesce(started_at, now()) else started_at end,
    completed_at = case when p_status in ('completed', 'dropped') then now() else completed_at end
  where id = p_assignment;
end $$;

-- Compares the baseline with a later result. p_comparable comes from the comparability rule (still to be approved).
-- Only a comparable result with enough evidence on both sides can say met or not met.
create function public.cog_evaluate_outcome(p_assignment uuid, p_followup uuid, p_comparable boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare a public.remediation_assignments; t public.remediation_templates; b numeric; f numeric; v text;
begin
  select * into a from public.remediation_assignments where id = p_assignment;
  select * into t from public.remediation_templates where code = a.template_code and version = a.template_version;
  select final_score into b from public.parameter_scores where result_id = a.result_id and parameter_code = a.parameter_code;
  select final_score into f from public.parameter_scores where result_id = p_followup and parameter_code = a.parameter_code;
  v := case when not p_comparable then 'not_comparable'
            when b is null or f is null then 'insufficient_evidence'
            when f - b >= (t.success_criterion->>'min_gain')::numeric then 'met' else 'not_met' end;
  insert into public.intervention_outcomes (assignment_id, followup_result_id, parameter_code, baseline_score, followup_score, change, comparable, verdict)
  values (p_assignment, p_followup, a.parameter_code, b, f, f - b, p_comparable, v);
  return v;
end $$;

revoke insert, update, delete on public.remediation_templates, public.remediation_assignments, public.intervention_outcomes from authenticated;
revoke all on public.remediation_templates, public.remediation_assignments, public.intervention_outcomes from anon;
revoke execute on function public.cog_select_remediation(jsonb, jsonb), public.cog_assign_remediation(uuid, jsonb, jsonb, date),
  public.set_assignment_status(uuid, text), public.cog_evaluate_outcome(uuid, uuid, boolean) from public, anon, authenticated;
grant execute on function public.set_assignment_status(uuid, text) to authenticated;
