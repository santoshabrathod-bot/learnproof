-- Phase D (first part): materials with review, conventional papers and marks, solved answers, AI switch.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('pd_par@test', '{"role":"parent","full_name":"PD Parent","adult_attested":"true"}'),
  ('pd_par2@test', '{"role":"parent","full_name":"PD Other Parent","adult_attested":"true"}'),
  ('pd_own@test', '{"role":"educator","full_name":"PD Owner"}'),
  ('pd_own2@test', '{"role":"educator","full_name":"PD Other Owner"}'),
  ('pd_t1@test', '{"role":"educator","full_name":"PD Teacher One"}'),
  ('pd_t2@test', '{"role":"educator","full_name":"PD Teacher Two"}'),
  ('pd_adm@test', '{"role":"educator","full_name":"PD Admin"}');
select id as par from auth.users where email = 'pd_par@test' \gset
select id as par2 from auth.users where email = 'pd_par2@test' \gset
select id as own from auth.users where email = 'pd_own@test' \gset
select id as own2 from auth.users where email = 'pd_own2@test' \gset
select id as t1 from auth.users where email = 'pd_t1@test' \gset
select id as t2 from auth.users where email = 'pd_t2@test' \gset
select id as adm from auth.users where email = 'pd_adm@test' \gset
select current_policy_version() as pv \gset
select set_config('request.jwt.claim.role', 'service_role', false);
update profiles set role = 'admin' where id = :'adm';
select set_config('request.jwt.claim.role', '', false);

set role authenticated;
select set_config('request.jwt.claim.sub', :'par', false);
select create_child('K1', 7::smallint, null, 'mother', :'pv') as k1 \gset
select create_child('K2', 7::smallint, null, 'mother', :'pv') as k2 \gset
select create_child('K3', 7::smallint, null, 'mother', :'pv') as k3 \gset
select set_config('request.jwt.claim.sub', :'own', false);
select create_institution('PD Centre', 'Pune') as inst \gset
insert into batches (institution_id, name, class_level) values (:'inst', 'PD A', 7);
select id as ba from batches where name = 'PD A' \gset
select create_institution_invite(:'inst', 'teacher') as tc1 \gset
select create_institution_invite(:'inst', 'teacher') as tc2 \gset
select create_institution_invite(:'inst', 'student', :'ba', 30) as sa \gset
select set_config('request.jwt.claim.sub', :'own2', false);
select create_institution('PD Other Centre', 'Pune') as inst2 \gset
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated; select redeem_teacher_invite(:'tc1'); reset role;
select set_config('request.jwt.claim.sub', :'t2', false);
set role authenticated; select redeem_teacher_invite(:'tc2'); reset role;
select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated; select assign_batch_teacher(:'ba', :'t1'); reset role;
select set_config('request.jwt.claim.sub', :'par', false);
set role authenticated;
select redeem_student_invite(:'sa', :'k1', :'pv');
select redeem_student_invite(:'sa', :'k2', :'pv');
reset role;

-- ===== AI switch =====
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select t.fails(format($$select set_institution_ai(%L, true)$$, :'inst'), 'a teacher cannot switch outside AI on');
select set_config('request.jwt.claim.sub', :'own', false);
select t.ok(not (select ai_material_ok from institutions where id = :'inst'), 'outside AI is off by default');

-- ===== materials =====
select set_config('request.jwt.claim.sub', :'t1', false);
select material_add(:'inst', 7, null, 'Electric circuits notes', 'A cell, a bulb and a switch joined by wires make a simple circuit. The circuit must be closed for the bulb to glow.') as m1 \gset
select t.fails(format($$select material_add(%L, 7, null, 'Sneaky', 'This is long enough to pass the length check ok.')$$, :'inst2'), 'a teacher cannot add material to another centre');
select t.fails(format($$select material_add(null, 7, null, 'Platform', 'This is long enough to pass the length check ok.')$$), 'only an admin adds LearnProof material');
select set_config('request.jwt.claim.sub', :'t2', false);
select t.ok(jsonb_array_length(materials_for_centre(:'inst')) = 0, 'another teacher does not see an unapproved draft');
select set_config('request.jwt.claim.sub', :'t1', false);
select material_submit(:'m1');
select t.fails(format($$select material_decide(%L, true)$$, :'m1'), 'a teacher cannot approve');
select set_config('request.jwt.claim.sub', :'own', false);
select t.ok((materials_for_centre(:'inst')->0->>'status') = 'in_review', 'the owner sees it waiting for review');
select material_decide(:'m1', true);
select set_config('request.jwt.claim.sub', :'t2', false);
select t.ok(jsonb_array_length(materials_for_centre(:'inst')) = 1, 'once approved the other teacher sees it');
select set_config('request.jwt.claim.sub', :'own2', false);
select t.ok(jsonb_array_length(materials_for_centre(:'inst2')) = 0, 'another centre does not see it');
select t.fails(format($$select materials_for_centre(%L)$$, :'inst'), 'another owner cannot list this centre');
select set_config('request.jwt.claim.sub', :'adm', false);
select material_add(null, 7, null, 'LearnProof circuits primer', 'Plain-language primer on conductors, insulators and complete circuits for Class 7.') as pm \gset
select material_submit(:'pm');
select t.fails(format($$select material_decide(%L, true)$$, :'pm'), 'an author cannot approve their own LearnProof material');
select set_config('request.jwt.claim.sub', :'own2', false);
select t.ok(jsonb_array_length(materials_for_centre(:'inst2')) = 0, 'unapproved LearnProof material is not shared');
reset role;
update study_materials set status = 'approved' where id = :'pm';
select set_config('request.jwt.claim.sub', :'own2', false);
set role authenticated;
select t.ok(jsonb_array_length(materials_for_centre(:'inst2')) = 1, 'approved LearnProof material reaches every centre');

-- ===== papers and conventional marks =====
select set_config('request.jwt.claim.sub', :'t2', false);
select t.fails(format($$select paper_create(%L, %L, 'Sneaky', 7, '[{"prompt":"Q one here","marks":2}]')$$, :'inst', :'ba'), 'a teacher cannot create a paper for a batch they do not teach');
select set_config('request.jwt.claim.sub', :'t1', false);
select paper_create(:'inst', :'ba', 'Unit test 1', 7, '[{"prompt":"Define a closed circuit.","marks":2},{"prompt":"Why does a rubber eraser stop current?","marks":3}]') as pp \gset
select (paper_summary(:'pp')->'questions'->0->>'id') as q1 \gset
select (paper_summary(:'pp')->'questions'->1->>'id') as q2 \gset
select paper_enter_marks(:'pp', :'k1', jsonb_build_object(:'q1', 2, :'q2', 1));
select paper_enter_marks(:'pp', :'k2', jsonb_build_object(:'q1', 1, :'q2', 0.5));
select t.fails(format($$select paper_enter_marks(%L, %L, jsonb_build_object(%L, 9))$$, :'pp', :'k1', :'q1'), 'marks above the maximum are refused');
select t.fails(format($$select paper_enter_marks(%L, %L, jsonb_build_object(%L, 1))$$, :'pp', :'k3', :'q1'), 'cannot enter marks for a child who is not enrolled');
select paper_summary(:'pp') as sm \gset
select t.ok((:'sm'::jsonb->'questions'->0->>'avg_percent')::int = 75 and (:'sm'::jsonb->'questions'->1->>'avg_percent')::int = 25, 'question averages are worked out (75% and 25%)');
select t.ok((select (x->>'marks')::numeric = 3 and (x->>'out_of')::numeric = 5 from jsonb_array_elements(:'sm'::jsonb->'students') x where x->>'name' = 'K1'), 'a child total is 3 out of 5');
select set_config('request.jwt.claim.sub', :'t2', false);
select t.fails(format($$select paper_summary(%L)$$, :'pp'), 'another teacher cannot read the paper');
select t.fails(format($$select paper_enter_marks(%L, %L, jsonb_build_object(%L, 1))$$, :'pp', :'k1', :'q1'), 'another teacher cannot enter marks');
select set_config('request.jwt.claim.sub', :'t1', false);
select t.fails(format($$select paper_for_ai(%L)$$, :'pp'), 'no question text leaves while outside AI is off');
select set_config('request.jwt.claim.sub', :'own', false);
select set_institution_ai(:'inst', true);
select set_config('request.jwt.claim.sub', :'t1', false);
select t.ok(paper_for_ai(:'pp')::text !~* 'K1|K2' and jsonb_array_length(paper_for_ai(:'pp')->'questions') = 2, 'only question wording is offered to AI, no names');

-- ===== solved answers =====
select paper_solution_set(:'q1', 'A circuit with no gaps, so current can flow round.', 'ai_draft', false);
select set_config('request.jwt.claim.sub', :'par', false);
select t.ok((papers_for_parent(:'k1')->0->'questions'->0->'solution') = 'null'::jsonb, 'a parent does not see an AI draft solution before review');
select t.ok((papers_for_parent(:'k1')->0->>'marks')::numeric = 3, 'the parent sees their child marks');
select set_config('request.jwt.claim.sub', :'par2', false);
select t.fails(format($$select papers_for_parent(%L)$$, :'k1'), 'another parent cannot see them');
select set_config('request.jwt.claim.sub', :'t1', false);
select paper_solution_approve(:'q1');
select paper_solution_set(:'q2', 'Rubber is an insulator, so it does not let current pass.', 'teacher', true);
select set_config('request.jwt.claim.sub', :'par', false);
select t.ok((papers_for_parent(:'k1')->0->'questions'->0->>'solution') like 'A circuit with no gaps%' and (papers_for_parent(:'k1')->0->'questions'->1->>'solution') like 'Rubber is%', 'reviewed solutions reach the parent');
select t.fails($$select * from public.centre_papers$$, 'papers are not directly readable');
select t.fails($$select * from public.study_materials$$, 'materials are not directly readable');
reset role;
