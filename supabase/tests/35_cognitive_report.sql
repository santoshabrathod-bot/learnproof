-- Cognitive framework Phase 6: the stored report card document.
\set ON_ERROR_STOP 1
select id as r1, student_id as stu from public.assessment_results order by created_at limit 1 \gset
select id as pa from auth.users where email = 'ap@test' \gset
select id as po from auth.users where email = 'ao@test' \gset

-- The earlier phases saved scores and assignments for r1; add items and findings.
select public.cog_save_items(:'r1', '[
  {"question_id":"","archetype_code":"pure_recall","prompt":"State Ohm''s law.","max_marks":2,"marks":2,"vector":[1,0,0,0,0,0],"expected_solution":"V = IR"},
  {"archetype_code":"scaffolded_multistep","prompt":"Guided wire problem","max_marks":3,"marks":3,"vector":[0,0,0,0.6,0.1,0.3],"scaffold_role":"scaffolded"},
  {"archetype_code":"unscaffolded_synthesis","prompt":"Unguided recast problem","max_marks":3,"marks":0,"vector":[0,0.2,0,0.2,0,0.6],"scaffold_role":"unscaffolded"}]');
select public.cog_save_findings(:'r1', '[{"rule_code":"R1","rule_version":1,"inputs":{"P1":40,"P2":40}}]');

-- The child's parent opens it.
select set_config('request.jwt.claim.sub', :'pa', false);
set role authenticated;
select t.ok(public.cog_report(:'r1') ->> 'identity' is not null, 'report builds for a result with scores');
select t.ok(jsonb_array_length(public.cog_report(:'r1')->'parameters') = 6, 'six parameters in canonical order');
select t.ok((select string_agg(p->>'code', ',') = 'P1,P2,P3,P4,P5,P6' from jsonb_array_elements(public.cog_report(:'r1')->'parameters') p), 'P1 to P6 order');
select t.ok(jsonb_array_length(public.cog_report(:'r1')->'items') = 3 and jsonb_array_length(public.cog_report(:'r1')->'plan') = 2, 'items and plan included');
select t.ok((public.cog_report(:'r1')->'independence'->>'gap')::numeric = 100, 'independence gap shown');
select t.ok((public.cog_report(:'r1')->'findings'->0->>'name') = 'Foundation priority', 'finding carries rule name');

select set_config('request.jwt.claim.sub', :'pa', false);
set role authenticated;
select t.ok(public.cog_report(:'r1') is not null, 'the child''s parent can open the report');
select t.ok((select count(*) = 3 from public.result_items), 'parent can read the items');
reset role;
select set_config('request.jwt.claim.sub', :'po', false);
set role authenticated;
select t.ok(public.cog_report(:'r1') is null, 'an unrelated parent gets nothing');
select t.ok((select count(*) = 0 from public.result_items), 'unrelated parent sees no items');
reset role;
