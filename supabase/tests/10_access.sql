-- RLS and RPC tests for Phase 1. Runs as postgres, switching to the
-- `authenticated` role with a JWT subject to act as each user.
\set ON_ERROR_STOP 1
create schema t;
grant usage on schema t to anon, authenticated;
create function t.ok(cond boolean, msg text) returns void language plpgsql as $$
begin
  if cond is not true then raise exception 'FAIL: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create function t.fails(stmt text, msg text) returns void language plpgsql as $$
begin
  begin
    execute stmt;
  exception when others then
    raise notice 'ok: % (%)', msg, sqlerrm;
    return;
  end;
  raise exception 'FAIL: expected an error: %', msg;
end $$;
grant execute on all functions in schema t to anon, authenticated;

-- Admin role cannot be chosen at sign-up.
select t.fails($$insert into auth.users (email, raw_user_meta_data) values ('x@test', '{"role":"admin"}')$$, 'sign-up as admin is rejected');

insert into auth.users (email, raw_user_meta_data) values
  ('parent@test', '{"role":"parent","full_name":"Asha Parent","adult_attested":"true"}'),
  ('parent2@test', '{"role":"parent","full_name":"Ravi Parent","adult_attested":"true"}'),
  ('parent3@test', '{"role":"parent","full_name":"Unattested Parent"}'),
  ('kid@test', '{"role":"student","full_name":"Meera"}'),
  ('selfstudent@test', '{"role":"student","full_name":"Arjun"}'),
  ('owner@test', '{"role":"educator","full_name":"Centre Owner"}'),
  ('teacher@test', '{"role":"educator","full_name":"Teacher One"}'),
  ('other@test', '{"role":"educator","full_name":"Other Centre"}'),
  ('admin@test', '{"role":"educator","full_name":"Admin"}');
select id as parent from auth.users where email = 'parent@test' \gset
select id as parent2 from auth.users where email = 'parent2@test' \gset
select id as parent3 from auth.users where email = 'parent3@test' \gset
select id as kid from auth.users where email = 'kid@test' \gset
select id as self from auth.users where email = 'selfstudent@test' \gset
select id as owner from auth.users where email = 'owner@test' \gset
select id as teacher from auth.users where email = 'teacher@test' \gset
select id as other from auth.users where email = 'other@test' \gset
select id as admin from auth.users where email = 'admin@test' \gset
select id as frac_topic from topics where title = 'Multiplying two fractions' \gset
select ch.id as frac_chapter from chapters ch join classes c on c.id = ch.class_id where c.level = 7 and ch.title = 'Working with Fractions' \gset
select current_policy_version() as pv \gset

-- Promote admin through the service role (the only way).
select set_config('request.jwt.claim.role', 'service_role', false);
update profiles set role = 'admin' where id = :'admin';
select set_config('request.jwt.claim.role', '', false);

-- ===== Test 1: parent registers and links a student =====
select set_config('request.jwt.claim.sub', :'parent3', false);
set role authenticated;
select t.fails($$select public.create_child('Child', 7::smallint, null, 'mother', public.current_policy_version())$$, 'unattested parent cannot create a child');
reset role;

select set_config('request.jwt.claim.sub', :'parent', false);
set role authenticated;
select t.fails($$select public.create_child('Child', 7::smallint, null, 'mother', 'old-version')$$, 'stale consent notice is rejected');
select public.create_child('Meera', 7::smallint, date '2014-05-01', 'mother', :'pv') as child \gset
select t.ok((select consent_status = 'granted' from students where id = :'child'), 'child created with consent granted');
select t.ok((select count(*) = 2 from consent_records where student_id = :'child'), 'two consent records written');
select public.create_student_claim_code(:'child') as claim \gset
reset role;

select set_config('request.jwt.claim.sub', :'kid', false);
set role authenticated;
select t.ok(public.claim_student_record(:'claim') = :'child', 'child claims the record with the code');
select t.ok((select count(*) = 1 from students), 'child sees only their own record');
select t.fails(format($$select public.claim_student_record(%L)$$, :'claim'), 'claim code is single-use');
reset role;

-- Self-registered student, linked later by a second parent.
select set_config('request.jwt.claim.sub', :'self', false);
set role authenticated;
select public.create_own_student_record(8::smallint, null) as selfstudent \gset
select t.ok((select consent_status = 'pending' from students where id = :'selfstudent'), 'self-registered student starts with consent pending');
select t.fails(format($$select public.register_topic(%L, %L, 'school', current_date, null)$$, :'selfstudent', :'frac_topic'), 'no topic registration before parental consent');
select public.create_parent_link_code() as plink \gset
reset role;

select set_config('request.jwt.claim.sub', :'parent2', false);
set role authenticated;
select t.ok(public.redeem_parent_link_code(:'plink', 'father', :'pv') = :'selfstudent', 'parent links with the student code');
select t.ok((select count(*) = 1 from students), 'second parent sees only their linked child');
select t.ok((select count(*) = 0 from students where id = :'child'), 'unrelated parent cannot see another child (Test 13)');
reset role;

-- ===== Test 2: Class 7 student registers Maths - Fractions, learned in tuition =====
select set_config('request.jwt.claim.sub', :'kid', false);
set role authenticated;
select public.register_topic(:'child', :'frac_topic', 'tuition', current_date - 3, 3::smallint) as st \gset
select t.ok((select learning_source = 'tuition' from student_topics where id = :'st'), 'topic registered with learning source tuition');
select t.fails(format($$select public.register_topic(%L, %L, 'tuition', current_date + 1, null)$$, :'child', :'frac_topic'), 'future learning date is rejected');
select t.fails(format($$insert into student_topics (student_id, topic_id, learning_source, learned_on) values (%L, %L, 'school', current_date)$$, :'child', :'frac_topic'), 'no direct inserts into student_topics');
select public.register_custom_topic(:'child', :'frac_chapter', 'Fractions with mixed numbers', 'school', current_date, null) as custom_st \gset
select t.ok((select t2.status = 'pending_review' from student_topics st join topics t2 on t2.id = st.topic_id where st.id = :'custom_st'), 'manual topic is saved for admin review');
reset role;
select set_config('request.jwt.claim.sub', :'parent2', false);
set role authenticated;
select t.ok((select count(*) = 0 from topics where title = 'Fractions with mixed numbers'), 'unreviewed custom topic hidden from unrelated users');
select t.fails(format($$select public.register_topic(%L, %L, 'school', current_date, null)$$, :'child', :'frac_topic'), 'unrelated parent cannot register topics for another child');
reset role;

-- ===== Centre, teacher, enrolment with parent consent =====
select set_config('request.jwt.claim.sub', :'owner', false);
set role authenticated;
select public.create_institution('Bright Tuition', 'Pune') as inst \gset
insert into batches (institution_id, name, class_level) values (:'inst', 'Class 7 Maths', 7) returning id as batch \gset
select public.create_institution_invite(:'inst', 'teacher') as tcode \gset
select public.create_institution_invite(:'inst', 'student', :'batch', 30) as scode \gset
select t.ok((select count(*) = 0 from students), 'centre sees no students before a parent enrols one');
reset role;

select set_config('request.jwt.claim.sub', :'teacher', false);
set role authenticated;
select t.ok(public.redeem_teacher_invite(:'tcode') = :'inst', 'teacher joins with invite');
select t.fails(format($$select public.create_institution_invite(%L, 'teacher')$$, :'inst'), 'teacher cannot invite teachers');
reset role;
-- Since Phase A the owner assigns a teacher to the batch before the teacher sees its students.
select set_config('request.jwt.claim.sub', :'owner', false);
set role authenticated;
select public.assign_batch_teacher(:'batch', :'teacher');
reset role;

select set_config('request.jwt.claim.sub', :'kid', false);
set role authenticated;
select t.fails(format($$select public.redeem_student_invite(%L, %L, %L)$$, :'scode', :'child', :'pv'), 'a student cannot share their own record with a centre');
reset role;

select set_config('request.jwt.claim.sub', :'parent', false);
set role authenticated;
select public.redeem_student_invite(:'scode', :'child', :'pv') as enr \gset
select t.ok((select count(*) = 1 from consent_records where student_id = :'child' and purpose = 'institution_sharing'), 'sharing consent recorded');
reset role;

-- ===== Test 12: authorised teacher sees shared results =====
select set_config('request.jwt.claim.sub', :'teacher', false);
set role authenticated;
select t.ok((select count(*) = 1 from students where id = :'child'), 'teacher sees the enrolled student');
select t.ok((select count(*) = 2 from student_topics where student_id = :'child'), 'teacher sees the student''s registered topics');
select t.ok((select count(*) = 0 from students where id = :'selfstudent'), 'teacher cannot see students not enrolled');
select t.fails(format($$update student_enrollments set status = 'ended' where id = %L$$, :'enr'), 'teacher cannot change enrolment status directly');
with u as (update students set full_name = 'X' where id = :'child' returning 1) select t.ok((select count(*) = 0 from u), 'teacher cannot edit the student record');
reset role;

-- ===== Test 13: unauthorised users =====
select set_config('request.jwt.claim.sub', :'other', false);
set role authenticated;
select t.ok((select count(*) = 0 from students), 'other centre sees no students');
select t.ok((select count(*) = 0 from student_topics), 'other centre sees no topics');
select t.ok((select count(*) = 0 from consent_records), 'other centre sees no consent records');
select t.ok((select count(*) = 0 from institution_members where institution_id = :'inst'), 'other centre cannot list Bright Tuition staff');
select t.fails($$update profiles set role = 'admin' where id = auth.uid()$$, 'users cannot change their own role');
reset role;

set role anon;
select set_config('request.jwt.claim.sub', '', false);
select t.fails($$select count(*) from students$$, 'anonymous visitors cannot read students');
reset role;

-- ===== Internal functions are not callable by signed-in users =====
select set_config('request.jwt.claim.sub', :'parent', false);
set role authenticated;
select t.fails(format($$select public.grant_platform_consent(%L, null, 'parent_settings', 'x')$$, :'child'), 'internal consent function is not callable directly');
reset role;

-- ===== Moving centres keeps history =====
select set_config('request.jwt.claim.sub', :'parent', false);
set role authenticated;
select public.end_enrollment(:'enr');
reset role;
select set_config('request.jwt.claim.sub', :'teacher', false);
set role authenticated;
select t.ok((select count(*) = 0 from students where id = :'child'), 'access ends when the parent ends the enrolment');
reset role;
select set_config('request.jwt.claim.sub', :'parent', false);
set role authenticated;
select t.ok((select count(*) = 2 from student_topics where student_id = :'child'), 'parent keeps the full learning history');
with u as (update consent_records set decision = 'granted' where student_id = :'child' returning 1) select t.ok((select count(*) = 0 from u), 'consent history cannot be edited by a parent');
reset role;

select set_config('request.jwt.claim.sub', :'admin', false);
set role authenticated;
select t.ok((select count(*) = 2 from students), 'admin sees all students');
reset role;
select t.fails($$update consent_records set decision = 'granted'$$, 'consent history is append-only even for the database owner');
reset role;
