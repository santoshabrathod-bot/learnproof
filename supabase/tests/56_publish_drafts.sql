-- Approved drafts given to a centre's own students.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('pb_par@test', '{"role":"parent","full_name":"PB Parent","adult_attested":"true"}'),
  ('pb_own@test', '{"role":"educator","full_name":"PB Owner"}'),
  ('pb_own2@test', '{"role":"educator","full_name":"PB Other Owner"}'),
  ('pb_t1@test', '{"role":"educator","full_name":"PB Teacher"}');
select id as par from auth.users where email = 'pb_par@test' \gset
select id as own from auth.users where email = 'pb_own@test' \gset
select id as own2 from auth.users where email = 'pb_own2@test' \gset
select id as t1 from auth.users where email = 'pb_t1@test' \gset
select current_policy_version() as pv \gset
set role authenticated;
select set_config('request.jwt.claim.sub', :'par', false);
select create_child('PB In', 7::smallint, null, 'mother', :'pv') as k1 \gset
select create_child('PB Out', 7::smallint, null, 'mother', :'pv') as k2 \gset
select set_config('request.jwt.claim.sub', :'own', false);
select create_institution('PB Centre', 'Pune') as inst \gset
insert into batches (institution_id, name, class_level) values (:'inst', 'PB A', 7);
select id as ba from batches where name = 'PB A' \gset
select create_institution_invite(:'inst', 'student', :'ba', 30) as sa \gset
select create_institution_invite(:'inst', 'teacher') as tc1 \gset
select set_config('request.jwt.claim.sub', :'own2', false);
select create_institution('PB Other', 'Pune') as inst2 \gset
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated; select redeem_teacher_invite(:'tc1'); reset role;
select set_config('request.jwt.claim.sub', :'par', false);
set role authenticated; select redeem_student_invite(:'sa', :'k1', :'pv'); reset role;
update students set consent_status = 'granted' where id in (:'k1', :'k2');

set role authenticated;
select set_config('request.jwt.claim.sub', :'own', false);
select material_add(:'inst', 7, null, 'Circuits', 'A closed circuit lets current flow through a bulb. An open circuit has a gap so the bulb stays off.') as m1 \gset
select material_submit(:'m1');
select material_decide(:'m1', true);
select set_institution_ai(:'inst', true);
select material_draft_add(:'m1', 'mythbuster', 'foundation', 'Gap myth', '{"play":{"parts":[{"t":"A"},{"t":"B","pick":true},{"t":"C"}]},"expected_answer":"x"}'::jsonb,
  '{"steps":[{"id":"phrase","text":"Tap the wrong part.","marks":1,"answer":{"type":"span","correct":1,"feedback":{"right":"Yes.","wrong":"No."}}}],"hint_ladder":[]}'::jsonb, 'test') as d1 \gset
select t.fails(format($$select material_draft_publish(%L, true)$$, :'d1'), 'a draft must be approved before it goes to students');
select material_draft_decide(:'d1', true, null);
select set_config('request.jwt.claim.sub', :'t1', false);
select t.fails(format($$select material_draft_publish(%L, true)$$, :'d1'), 'a teacher cannot give it to students');
select set_config('request.jwt.claim.sub', :'own2', false);
select t.fails(format($$select material_draft_publish(%L, true)$$, :'d1'), 'another centre cannot');
select set_config('request.jwt.claim.sub', :'own', false);
select material_draft_publish(:'d1', true) as c1 \gset
select t.ok((material_drafts_for(array[:'m1'::uuid])->0->>'with_students')::boolean, 'the draft shows as with students');
select set_config('request.jwt.claim.sub', :'par', false);
select t.ok(exists (select 1 from jsonb_array_elements(wk_available(:'k1')) x where x->>'content_id' = :'c1' and (x->>'from_centre')::boolean), 'the enrolled child sees it');
select t.ok(not exists (select 1 from jsonb_array_elements(wk_available(:'k2')) x where x->>'content_id' = :'c1'), 'a child not enrolled does not see it');
select t.fails(format($$select wk_start(%L, %L)$$, :'k2', :'c1'), 'a child not enrolled cannot start it');
select wk_start(:'k1', :'c1') as att \gset
select t.ok((wk_view(:'att')->>'title') = 'Gap myth', 'the enrolled child can play it');
select t.ok(wk_view(:'att')::text not like '%feedback%' and wk_view(:'att')::text not like '%expected_answer%', 'the play screen carries no answers or feedback');
select set_config('request.jwt.claim.sub', :'own', false);
select material_draft_publish(:'d1', false);
select set_config('request.jwt.claim.sub', :'par', false);
select t.ok(not exists (select 1 from jsonb_array_elements(wk_available(:'k1')) x where x->>'content_id' = :'c1'), 'taken back, it disappears');
reset role;
