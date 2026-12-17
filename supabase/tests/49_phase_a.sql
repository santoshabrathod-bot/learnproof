-- Phase A: organisation profile, teachers limited to their batches, consent log, activity log.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('pa_par@test', '{"role":"parent","full_name":"PA Parent","adult_attested":"true"}'),
  ('pa_par2@test', '{"role":"parent","full_name":"PA Parent Two","adult_attested":"true"}'),
  ('pa_own@test', '{"role":"educator","full_name":"PA Owner"}'),
  ('pa_t1@test', '{"role":"educator","full_name":"PA Teacher One"}'),
  ('pa_t2@test', '{"role":"educator","full_name":"PA Teacher Two"}');
select id as par from auth.users where email = 'pa_par@test' \gset
select id as par2 from auth.users where email = 'pa_par2@test' \gset
select id as own from auth.users where email = 'pa_own@test' \gset
select id as t1 from auth.users where email = 'pa_t1@test' \gset
select id as t2 from auth.users where email = 'pa_t2@test' \gset
select current_policy_version() as pv \gset

-- Parent creates two children, one per batch.
set role authenticated;
select set_config('request.jwt.claim.sub', :'par', false);
select create_child('Child A', 7::smallint, null, 'mother', :'pv') as ca \gset
select create_child('Child B', 7::smallint, null, 'mother', :'pv') as cb \gset
reset role;

-- Owner sets up a centre with two batches and two teachers.
set role authenticated;
select set_config('request.jwt.claim.sub', :'own', false);
select create_institution('PA Centre', 'Pune') as inst \gset
insert into batches (institution_id, name, class_level) values (:'inst', 'Batch A', 7);
insert into batches (institution_id, name, class_level) values (:'inst', 'Batch B', 7);
select id as ba from batches where name = 'Batch A' \gset
select id as bb from batches where name = 'Batch B' \gset
select create_institution_invite(:'inst', 'teacher') as tc1 \gset
select create_institution_invite(:'inst', 'teacher') as tc2 \gset
select create_institution_invite(:'inst', 'student', :'ba', 30) as sa \gset
select create_institution_invite(:'inst', 'student', :'bb', 30) as sb \gset
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated; select redeem_teacher_invite(:'tc1'); reset role;
select set_config('request.jwt.claim.sub', :'t2', false);
set role authenticated; select redeem_teacher_invite(:'tc2'); reset role;

-- Parent enrols each child in a different batch.
select set_config('request.jwt.claim.sub', :'par', false);
set role authenticated;
select redeem_student_invite(:'sa', :'ca', :'pv');
select redeem_student_invite(:'sb', :'cb', :'pv');
reset role;

-- ===== organisation profile =====
select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated;
select update_institution_profile(:'inst', 'PA Centre Renamed', 'Pune', 'school', 'Learning that lasts', '#0D9488');
select t.ok((select kind = 'school' and accent_color = '#0D9488' and name = 'PA Centre Renamed' from institutions where id = :'inst'), 'owner updates the profile');
select t.fails(format($$select update_institution_profile(%L, 'X', 'Y', 'school', null, 'red;}body{display:none')$$, :'inst'), 'a style trick is not accepted as a colour');
select t.fails(format($$select update_institution_profile(%L, 'X', 'Y', 'bank', null, null)$$, :'inst'), 'unknown kind is rejected');
with u as (update institutions set name = 'Direct' where id = :'inst' returning 1) select t.ok((select count(*) = 0 from u), 'profile cannot be edited directly');
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select t.fails(format($$select update_institution_profile(%L, 'Hijack', 'Y', 'school', null, null)$$, :'inst'), 'a teacher cannot change the profile');
reset role;

-- ===== teachers see only their batches =====
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select t.ok((select count(*) = 0 from students), 'unassigned teacher sees no students');
select t.ok((select count(*) = 0 from batches), 'unassigned teacher sees no batches');
select t.fails(format($$select assign_batch_teacher(%L, %L)$$, :'ba', :'t1'), 'a teacher cannot assign themselves');
reset role;
select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated;
select assign_batch_teacher(:'ba', :'t1');
select assign_batch_teacher(:'bb', :'t2');
select t.fails(format($$select assign_batch_teacher(%L, %L)$$, :'ba', :'par'), 'only centre members can be assigned');
select t.ok((select count(*) = 2 from students), 'owner sees every shared student in the centre');
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select t.ok((select count(*) = 1 and bool_and(id = :'ca') from students), 'teacher one sees only the student in their batch');
select t.ok((select count(*) = 1 from batches), 'teacher one sees only their batch');
select t.ok((select count(*) = 1 from student_enrollments where status = 'active' and institution_id = :'inst'), 'teacher one sees only that enrolment');
reset role;
select set_config('request.jwt.claim.sub', :'t2', false);
set role authenticated;
select t.ok((select count(*) = 1 and bool_and(id = :'cb') from students), 'teacher two sees only the other student');
reset role;
-- A teacher who creates a batch teaches it.
select set_config('request.jwt.claim.sub', :'t2', false);
set role authenticated;
insert into batches (institution_id, name) values (:'inst', 'Batch C');
select t.ok((select count(*) = 2 from batches), 'creator of a batch can see it');
reset role;
-- Removing the assignment removes access.
select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated;
select unassign_batch_teacher(:'ba', :'t1');
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select t.ok((select count(*) = 0 from students), 'removed teacher no longer sees the student');
reset role;

-- ===== consent log =====
select set_config('request.jwt.claim.sub', :'par', false);
set role authenticated;
-- consent_state is internal only (P0-04), so its answers are read as the server.
reset role;
select t.ok(consent_state(:'ca', 'ai_evaluation'), 'AI feedback consent is on from sign-up');
select t.ok(not consent_state(:'ca', 'report_link'), 'a new purpose is off until the parent turns it on');
set role authenticated;
select set_consent(:'ca', 'report_link', 'granted', :'pv');
reset role;
select t.ok(consent_state(:'ca', 'report_link'), 'parent turns a choice on');
set role authenticated;
select set_consent(:'ca', 'report_link', 'withdrawn', :'pv');
reset role;
select t.ok(not consent_state(:'ca', 'report_link'), 'withdrawal takes effect straight away');
set role authenticated;
select t.ok((select count(*) = 2 from consent_records where student_id = :'ca' and purpose = 'report_link'), 'both decisions stay in the log');
select t.fails(format($$select set_consent(%L, 'platform_use', 'withdrawn', %L)$$, :'ca', :'pv'), 'platform use is not changed here');
select t.fails(format($$select set_consent(%L, 'report_link', 'granted', 'old-version')$$, :'ca'), 'an out of date notice is rejected');
with u as (update consent_records set decision = 'granted' where student_id = :'ca' returning 1) select t.ok((select count(*) = 0 from u), 'the log cannot be edited');
reset role;
select set_config('request.jwt.claim.sub', :'par2', false);
set role authenticated;
select t.fails(format($$select set_consent(%L, 'report_link', 'granted', %L)$$, :'ca', :'pv'), 'another parent cannot write consent for this child');
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select t.ok((select count(*) = 0 from consent_records where purpose = 'report_link'), 'teachers cannot read consent records');
reset role;

-- ===== activity log =====
select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated;
select t.ok((select count(*) >= 5 from institution_activity(:'inst', 50)), 'owner sees the centre activity');
select t.ok((select bool_or(action = 'batch.teacher_assigned') from institution_activity(:'inst', 50)), 'teacher assignment is logged');
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select t.fails(format($$select * from institution_activity(%L, 10)$$, :'inst'), 'a teacher cannot read the activity log');
select t.ok((select count(*) = 0 from audit_events), 'audit events are not readable directly');
reset role;
