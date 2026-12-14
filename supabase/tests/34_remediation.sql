-- Cognitive framework Phase 5: remediation library, selection, assignments and outcomes.
\set ON_ERROR_STOP 1

select t.ok((select count(*) = 12 from public.remediation_templates), 'twelve templates, two per parameter');
select t.ok((select bool_and(n = 2) from (select count(*) n from public.remediation_templates group by parameter_code) x), 'two templates for each parameter');
select t.ok((select bool_and(review_status = 'draft' and 'success_criterion' = any(draft_fields)) from public.remediation_templates), 'drafted fields are flagged for expert review');

create function pg_temp.pure(p_k int, p_marks numeric) returns jsonb language sql as $$
  select jsonb_build_object('question_id', 'X' || p_k, 'marks', p_marks, 'max_marks', 5,
    'vector', (select jsonb_agg(case when g = p_k then 1 else 0 end order by g) from generate_series(1, 6) g)) $$;
create function pg_temp.scores(p1 numeric, p2 numeric, p3 numeric, p4 numeric, p5 numeric, p6 numeric) returns jsonb language sql as $$
  select public.cog_compute(jsonb_build_array(pg_temp.pure(1, p1), pg_temp.pure(2, p2), pg_temp.pure(3, p3),
    pg_temp.pure(4, p4), pg_temp.pure(5, p5), pg_temp.pure(6, p6))) $$;

-- Selection. 2/5 = 40 on P1, 4/5 = 80 elsewhere.
create temp table s1 as select public.cog_select_remediation(pg_temp.scores(2, 4, 4, 4, 4, 4), '[]') as r;
select t.ok((select jsonb_array_length(r) = 2 and bool_and(e->>'parameter_code' = 'P1' and e->>'reason' = 'below_trigger')
             from s1, jsonb_array_elements(r) e group by jsonb_array_length(r)), 'a parameter under 50 gets its two activities');
-- Exactly 50 is not under the trigger.
select t.ok(public.cog_select_remediation(pg_temp.scores(2.5, 4, 4, 4, 4, 4), '[]') = '[]'::jsonb, 'a score of exactly 50 is not selected');
-- A firing rule adds its parameter even above the trigger.
select t.ok((select count(*) = 2 and bool_and(e->>'reason' = 'R3' and e->>'parameter_code' = 'P4')
             from jsonb_array_elements(public.cog_select_remediation(pg_temp.scores(4, 4, 4, 3, 4, 4),
               '[{"rule_code":"R3","remediation_parameters":["P4"]}]')) e), 'a firing rule adds its parameter');
-- Insufficient evidence is never targeted.
select t.ok(public.cog_select_remediation('{"parameters":{"P1":{"status":"insufficient","final":null}}}',
  '[{"rule_code":"R1","remediation_parameters":["P1"]}]') = '[]'::jsonb, 'unscored parameters are never targeted');
-- Lowest score first.
select t.ok((select e->>'parameter_code' = 'P3' from jsonb_array_elements(public.cog_select_remediation(pg_temp.scores(2, 4, 1, 4, 4, 4), '[]')) e limit 1), 'lowest score first');

-- Assignments, using the two results the assessment tests created for one student.
select id as r1, student_id as stu, topic_id as tpc from public.assessment_results order by created_at limit 1 \gset
select id as r2 from public.assessment_results where student_id = :'stu' and id <> :'r1' order by created_at limit 1 \gset
select public.cog_save(:'r1', pg_temp.scores(2, 4, 4, 4, 4, 4));
select public.cog_save(:'r2', pg_temp.scores(4, 4, 4, 4, 4, 4));
select t.ok(public.cog_assign_remediation(:'r1', pg_temp.scores(2, 4, 4, 4, 4, 4), '[]', date '2026-12-20') = 2, 'two assignments created');
select t.ok((select count(*) = 2 and bool_and(reassess_on = assigned_on + 14) and bool_and(baseline_score = 40) from public.remediation_assignments where result_id = :'r1'), 'reassessment date follows the activity length');
select t.ok(public.cog_assign_remediation(:'r1', pg_temp.scores(2, 4, 4, 4, 4, 4), '[]') >= 0
        and (select count(*) = 2 from public.remediation_assignments where result_id = :'r1'), 'assigning twice does not duplicate');
select id as asg from public.remediation_assignments where result_id = :'r1' and template_code = 'p1_active_blurting' \gset

-- Who can see and update them.
select id as pa from auth.users where email = 'ap@test' \gset
select id as po from auth.users where email = 'ao@test' \gset
select set_config('request.jwt.claim.sub', :'pa', false);
set role authenticated;
select t.ok((select count(*) = 2 from public.remediation_assignments), 'the child''s parent sees the assignments');
select public.set_assignment_status(:'asg', 'in_progress');
select public.set_assignment_status(:'asg', 'completed');
select t.ok((select status = 'completed' and completed_at is not null from public.remediation_assignments where id = :'asg'), 'parent records completion');
reset role;
select t.ok((select count(*) = 0 from public.intervention_outcomes), 'completing an activity creates no outcome and claims no improvement');
select set_config('request.jwt.claim.sub', :'pa', false);
set role authenticated;
do $$ begin
  begin perform public.set_assignment_status((select id from public.remediation_assignments where status = 'completed' limit 1), 'in_progress'); raise exception 'reopened';
  exception when others then if sqlerrm = 'reopened' then raise; end if; end;
end $$;
reset role;
select set_config('request.jwt.claim.sub', :'po', false);
set role authenticated;
select t.ok((select count(*) = 0 from public.remediation_assignments), 'an unrelated parent sees nothing');
do $$ begin
  begin perform public.set_assignment_status((select id from public.remediation_assignments limit 1), 'dropped'); raise exception 'allowed';
  exception when others then if sqlerrm = 'allowed' then raise; end if; end;
end $$;
reset role;
select t.ok(true, 'closed assignments stay closed and strangers cannot update');

-- Outcomes: only a comparable result with enough evidence can say met or not met.
select t.ok(public.cog_evaluate_outcome(:'asg', :'r2', true) = 'met', 'a comparable gain of 40 points meets the criterion');
select t.ok((select change = 40 and baseline_score = 40 and followup_score = 80 from public.intervention_outcomes limit 1), 'outcome stores both scores');
select id as asg2 from public.remediation_assignments where result_id = :'r1' and template_code = 'p1_spaced_flashcards' \gset
select t.ok(public.cog_evaluate_outcome(:'asg2', :'r2', false) = 'not_comparable', 'incomparable results make no claim');
