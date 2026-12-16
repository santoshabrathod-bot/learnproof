-- Phase C: batch heatmap, teacher notes, notice board, question flags.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('pc_par@test', '{"role":"parent","full_name":"PC Parent","adult_attested":"true"}'),
  ('pc_par2@test', '{"role":"parent","full_name":"PC Other Parent","adult_attested":"true"}'),
  ('pc_own@test', '{"role":"educator","full_name":"PC Owner"}'),
  ('pc_t1@test', '{"role":"educator","full_name":"PC Teacher One"}'),
  ('pc_t2@test', '{"role":"educator","full_name":"PC Teacher Two"}'),
  ('pc_adm@test', '{"role":"educator","full_name":"PC Admin"}');
select id as par from auth.users where email = 'pc_par@test' \gset
select id as par2 from auth.users where email = 'pc_par2@test' \gset
select id as own from auth.users where email = 'pc_own@test' \gset
select id as t1 from auth.users where email = 'pc_t1@test' \gset
select id as t2 from auth.users where email = 'pc_t2@test' \gset
select id as adm from auth.users where email = 'pc_adm@test' \gset
select id as topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select current_policy_version() as pv \gset
select set_config('request.jwt.claim.role', 'service_role', false);
update profiles set role = 'admin' where id = :'adm';
select set_config('request.jwt.claim.role', '', false);

set role authenticated;
select set_config('request.jwt.claim.sub', :'par', false);
select create_child('K1', 7::smallint, null, 'mother', :'pv') as k1 \gset
select create_child('K2', 7::smallint, null, 'mother', :'pv') as k2 \gset
select create_child('K3', 7::smallint, null, 'mother', :'pv') as k3 \gset
select create_child('K4', 7::smallint, null, 'mother', :'pv') as k4 \gset
select create_child('K5', 7::smallint, null, 'mother', :'pv') as k5 \gset
select create_child('K6', 7::smallint, null, 'mother', :'pv') as k6 \gset
reset role;
set role authenticated;
select set_config('request.jwt.claim.sub', :'own', false);
select create_institution('PC Centre', 'Pune') as inst \gset
insert into batches (institution_id, name, class_level) values (:'inst', 'PC A', 7);
select id as ba from batches where name = 'PC A' \gset
select create_institution_invite(:'inst', 'teacher') as tc1 \gset
select create_institution_invite(:'inst', 'teacher') as tc2 \gset
select create_institution_invite(:'inst', 'student', :'ba', 30) as sa \gset
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated; select redeem_teacher_invite(:'tc1'); reset role;
select set_config('request.jwt.claim.sub', :'t2', false);
set role authenticated; select redeem_teacher_invite(:'tc2'); reset role;
-- Only teacher one is assigned to the batch.
select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated;
select assign_batch_teacher(:'ba', :'t1');
reset role;
select set_config('request.jwt.claim.sub', :'par', false);
set role authenticated;
select redeem_student_invite(:'sa', :'k1', :'pv');
select redeem_student_invite(:'sa', :'k2', :'pv');
select redeem_student_invite(:'sa', :'k3', :'pv');
select redeem_student_invite(:'sa', :'k4', :'pv');
select redeem_student_invite(:'sa', :'k5', :'pv');
reset role;

-- Results for four children first (below the group size of 5).
create function pg_temp.seed_result(p_student uuid, p_score numeric) returns void language plpgsql as $$
declare a uuid; r uuid; code text;
begin
  insert into public.assessments (student_id, topic_id, status, blueprint, uses_unreviewed, completed_at)
    values (p_student, (select id from public.topics where title = 'Multiplying two fractions' and is_custom = false), 'completed', '{}', false, now()) returning id into a;
  insert into public.assessment_results (assessment_id, student_id, topic_id, items_answered, evidence, dimension_scores, misconceptions, uses_unreviewed, config_versions, scoring_version)
    values (a, p_student, (select topic_id from public.assessments where id = a), 10, 'initial', '{}', '[]', false, '{}', 'cognitive-v1') returning id into r;
  for code in select unnest(array['P1','P2','P3','P4','P5','P6']) loop
    insert into public.parameter_scores (result_id, parameter_code, status, raw_score, adjusted_score, final_score, band_code)
      values (r, code, 'scored', p_score, p_score, p_score, public.cog_band(p_score));
  end loop;
end $$;
select pg_temp.seed_result(:'k1', 90);
select pg_temp.seed_result(:'k2', 70);
select pg_temp.seed_result(:'k3', 50);
select pg_temp.seed_result(:'k4', 30);

-- ===== heatmap =====
select set_config('request.jwt.claim.sub', :'t2', false);
set role authenticated;
select t.fails(format($$select public.batch_heatmap(%L)$$, :'ba'), 'a teacher who does not teach the batch cannot see its heatmap');
select set_config('request.jwt.claim.sub', :'par', false);
select t.fails(format($$select public.batch_heatmap(%L)$$, :'ba'), 'a parent cannot see a batch heatmap');
select set_config('request.jwt.claim.sub', :'t1', false);
select public.batch_heatmap(:'ba') as hm \gset
select t.ok((:'hm'::jsonb->>'with_results')::int = 4 and (select bool_and(not (x->>'shown')::boolean and x->'bands' = 'null'::jsonb) from jsonb_array_elements(:'hm'::jsonb->'parameters') x), 'four students: counts are hidden');
reset role;
select pg_temp.seed_result(:'k5', 95);
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select public.batch_heatmap(:'ba') as hm \gset
select t.ok((:'hm'::jsonb->>'with_results')::int = 5 and (select bool_and((x->>'shown')::boolean) from jsonb_array_elements(:'hm'::jsonb->'parameters') x), 'five students: counts are shown');
select t.ok((select (x->'bands'->>'mastered')::int = 2 from jsonb_array_elements(:'hm'::jsonb->'parameters') x where x->>'code' = 'P3'), 'two students are in the mastered band');
select t.ok(:'hm'::text !~* 'K1|K2|name":"K', 'no student names in the heatmap');
select set_config('request.jwt.claim.sub', :'own', false);
select t.ok((public.batch_heatmap(:'ba')->>'with_results')::int = 5, 'the owner can see it too');
reset role;

-- ===== teacher notes =====
select set_config('request.jwt.claim.sub', :'t2', false);
set role authenticated;
select t.fails(format($$select public.teacher_note_add(%L, 'Hello')$$, :'k1'), 'a teacher outside the batch cannot write a note');
select set_config('request.jwt.claim.sub', :'t1', false);
select public.teacher_note_add(:'k1', 'K1 has been steady with practice this week.') as n1 \gset
select public.teacher_note_add(:'k1', 'Second note.');
select public.teacher_note_add(:'k1', 'Third note.');
select t.fails(format($$select public.teacher_note_add(%L, 'Fourth note.')$$, :'k1'), 'a fourth note in a day is refused');
select t.fails(format($$select public.teacher_note_add(%L, 'Not enrolled.')$$, :'k6'), 'cannot write about a child who is not enrolled');
select t.ok((public.teacher_notes_sent(:'inst')->0->>'seen')::boolean = false, 'the teacher sees the note is not read yet');
select set_config('request.jwt.claim.sub', :'par2', false);
select t.fails(format($$select public.teacher_notes_for_parent(%L)$$, :'k1'), 'another parent cannot read the notes');
select set_config('request.jwt.claim.sub', :'par', false);
select t.ok(jsonb_array_length(public.teacher_notes_for_parent(:'k1')) = 3, 'the parent reads the notes');
select t.fails($$select * from public.teacher_notes$$, 'notes are not directly readable');
select t.fails(format($$select public.teacher_notes_for_student(%L)$$, :'k1'), 'a parent account is not the child account');
select t.ok(jsonb_array_length(public.teacher_notes_for_parent(:'k1')) = 3 and not (public.teacher_notes_for_parent(:'k1')->0->>'released')::boolean, 'nothing is released to the child yet');
select public.teacher_note_release(:'n1');
reset role;
update public.students set profile_id = :'par2' where id = :'k1';
select set_config('request.jwt.claim.sub', :'par2', false);
set role authenticated;
select t.ok(jsonb_array_length(public.teacher_notes_for_student(:'k1')) = 1, 'the child sees only the released note');
select set_config('request.jwt.claim.sub', :'t1', false);
select t.ok((public.teacher_notes_sent(:'inst')->0->>'seen')::boolean, 'the teacher sees it was read');
reset role;

-- ===== notice board =====
select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated;
select public.notice_post(:'inst', null, 'Holiday', 'Closed on Friday.') as nt1 \gset
select public.notice_post(:'inst', :'ba', 'Test day', 'Unit test on Monday.');
select set_config('request.jwt.claim.sub', :'t1', false);
select public.notice_post(:'inst', :'ba', 'Homework', 'Page 12 to 14.');
select t.fails(format($$select public.notice_post(%L, null, 'Everyone', 'x')$$, :'inst'), 'a teacher cannot post to the whole centre');
select set_config('request.jwt.claim.sub', :'t2', false);
select t.fails(format($$select public.notice_post(%L, %L, 'Sneaky', 'x')$$, :'inst', :'ba'), 'a teacher cannot post to a batch they do not teach');
select t.ok(jsonb_array_length(public.notices_for_centre(:'inst')) = 1, 'that teacher sees only the centre-wide notice');
select set_config('request.jwt.claim.sub', :'t1', false);
select t.ok(jsonb_array_length(public.notices_for_centre(:'inst')) = 3, 'the batch teacher sees all three');
select set_config('request.jwt.claim.sub', :'par', false);
select t.ok(jsonb_array_length(public.notices_for_parent(:'k1')) = 3, 'a parent sees the notices for the child''s batch');
select t.ok(public.notices_for_parent(:'k6') = '[]'::jsonb, 'a child with no centre sees no notices');
select set_config('request.jwt.claim.sub', :'par2', false);
select t.fails(format($$select public.notices_for_parent(%L)$$, :'k2'), 'another family cannot read them');
select set_config('request.jwt.claim.sub', :'t1', false);
select t.fails(format($$select public.notice_remove(%L)$$, :'nt1'), 'a teacher cannot remove the owner''s notice');
select set_config('request.jwt.claim.sub', :'own', false);
select public.notice_remove(:'nt1');
select t.ok(jsonb_array_length(public.notices_for_centre(:'inst')) = 2, 'a removed notice disappears');
select t.fails($$select * from public.notices$$, 'notices are not directly readable');
reset role;

-- ===== question flags =====
select set_config('request.jwt.claim.sub', :'par', false);
set role authenticated;
select t.fails($$select public.question_flags()$$, 'a parent cannot read question flags');
select set_config('request.jwt.claim.sub', :'adm', false);
select t.ok(public.question_flags() = '[]'::jsonb, 'no flags below 30 attempts');
reset role;
