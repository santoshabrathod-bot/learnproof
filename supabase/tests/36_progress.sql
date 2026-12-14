-- Cognitive framework Phase 7: comparisons, verified progress and the retention schedule.
\set ON_ERROR_STOP 1
select id as r1, student_id as stu, topic_id as tpc from public.assessment_results order by created_at limit 1 \gset
select id as r2 from public.assessment_results where student_id = :'stu' and id <> :'r1' order by created_at limit 1 \gset
select id as pa from auth.users where email = 'ap@test' \gset
select id as po from auth.users where email = 'ao@test' \gset

-- Without stored items on both sides we cannot show the questions differ, so no claim is made.
select t.ok((public.cog_compare(:'r1', :'r2')->>'comparable')::boolean = false
        and public.cog_compare(:'r1', :'r2')->'reasons' ? 'items_missing', 'results without stored items are not comparable');

-- Different questions, same coverage: comparable.
select public.cog_save_items(:'r2', '[
  {"archetype_code":"pure_recall","prompt":"Another recall question","max_marks":2,"marks":2,"vector":[1,0,0,0,0,0]},
  {"archetype_code":"scaffolded_multistep","prompt":"Another guided problem","max_marks":3,"marks":3,"vector":[0,0,0,0.6,0.1,0.3],"scaffold_role":"scaffolded"},
  {"archetype_code":"unscaffolded_synthesis","prompt":"Another unguided problem","max_marks":3,"marks":3,"vector":[0,0.2,0,0.2,0,0.6],"scaffold_role":"unscaffolded"}]');
create temp table cmp as select public.cog_compare(:'r1', :'r2') as r;
select t.ok((select (r->>'comparable')::boolean and (r->>'coverage_match')::numeric = 1 and (r->>'shared_fraction')::numeric = 0 from cmp), 'different questions with equal coverage are comparable');
select t.ok((select r->'changes'->'P1'->>'status' = 'improved' and (r->'changes'->'P1'->>'change')::numeric = 40 from cmp), 'P1 rose 40 points and counts as improved');
select t.ok((select r->'changes'->'P2'->>'status' = 'steady' and (r->'changes'->'P2'->>'change')::numeric = 0 from cmp), 'an unchanged parameter is steady');

-- Shared questions break comparability: put one identical question in both results.
select id as shared_q from public.questions limit 1 \gset
insert into public.result_items (result_id, position, question_id, prompt, max_marks, marks, vector)
  values (:'r1', 4, :'shared_q', 'Same question', 1, 1, '{1,0,0,0,0,0}'), (:'r2', 4, :'shared_q', 'Same question', 1, 1, '{1,0,0,0,0,0}');
select t.ok((public.cog_compare(:'r1', :'r2')->>'comparable')::boolean = false and public.cog_compare(:'r1', :'r2')->'reasons' ? 'shared_questions', 'a repeated question makes the results not comparable');
select t.ok(public.cog_compare(:'r1', :'r2')->'changes'->'P1'->>'status' = 'not_comparable', 'no improvement is claimed when not comparable');

-- Who may read it.
select set_config('request.jwt.claim.sub', :'pa', false);
set role authenticated;
select t.ok(public.cog_comparison(:'r2') is not null and public.cog_comparison(:'r2')->>'days_between' is not null, 'the parent reads the comparison');
select t.ok(jsonb_array_length(public.cog_progress(:'stu', :'tpc')->'timeline') = 2, 'timeline has both results');
select t.ok(public.cog_progress(:'stu', :'tpc')->'timeline'->0->>'stage' = 'initial' and public.cog_progress(:'stu', :'tpc')->'timeline'->1->>'stage' = 'reassessment', 'stages: initial then reassessment');
select t.ok(jsonb_array_length(public.cog_progress(:'stu', :'tpc')->'retention_due') = 3, 'three retention checks scheduled');
reset role;
select set_config('request.jwt.claim.sub', :'po', false);
set role authenticated;
select t.ok(public.cog_comparison(:'r2') is null and public.cog_progress(:'stu', :'tpc') is null, 'an unrelated parent sees nothing');
select t.ok((select count(*) = 0 from public.assessment_comparisons), 'no comparison rows for an unrelated parent');
reset role;
