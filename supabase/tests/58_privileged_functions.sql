-- P0-04: the 13 owner-rights functions from Phase A are locked down.
-- Signed-out visitors (anon) can call none of them; signed-in users keep only
-- what the app and access policies need; triggers and internal callers still work.
\set ON_ERROR_STOP 1

-- ===== 1. privilege table =====
create temp table pf (sig text, anon_ok bool, auth_ok bool);
insert into pf values
  ('public.consent_state(uuid, text)',                               false, false),
  ('public.ai_allowed_for_assessment(uuid)',                         false, true),
  ('public.assign_batch_teacher(uuid, uuid)',                        false, true),
  ('public.unassign_batch_teacher(uuid, uuid)',                      false, true),
  ('public.batch_institution(uuid)',                                 false, true),
  ('public.can_see_batch(uuid)',                                     false, false),
  ('public.teaches_batch(uuid)',                                     false, true),
  ('public.institution_activity(uuid, integer)',                     false, true),
  ('public.set_consent(uuid, text, text, text)',                     false, true),
  ('public.update_institution_profile(uuid, text, text, text, text, text)', false, true),
  ('public.on_batch_created()',                                      false, false),
  ('public.on_enrollment_started()',                                 false, false),
  ('public.on_member_joined()',                                      false, false);
grant select on pf to anon, authenticated;

select t.ok((select count(*) = 13 from pf), 'all 13 functions are listed');
select t.ok((select bool_and(has_function_privilege('anon', sig, 'execute') = anon_ok) from pf),
  'signed-out visitors can call none of the 13');
select t.ok((select bool_and(has_function_privilege('authenticated', sig, 'execute') = auth_ok) from pf),
  'signed-in users keep only the functions the app or a policy needs');
select t.ok((select bool_and(has_function_privilege('service_role', sig, 'execute')) from pf),
  'the server-side role keeps access');
select t.ok((select count(*) = 0 from pf p
              join pg_proc f on f.oid = p.sig::regprocedure
              cross join lateral aclexplode(f.proacl) a
             where a.grantee = 0),
  'no function is executable by PUBLIC');
select t.ok((select bool_and(f.prosecdef and f.proconfig @> array['search_path=""'])
               from pf p join pg_proc f on f.oid = p.sig::regprocedure),
  'function bodies and settings are unchanged (owner rights, empty search path)');

-- ===== 2. people =====
insert into auth.users (email, raw_user_meta_data) values
  ('pf_par@test', '{"role":"parent","full_name":"PF Parent","adult_attested":"true"}'),
  ('pf_own@test', '{"role":"educator","full_name":"PF Owner"}'),
  ('pf_t1@test',  '{"role":"educator","full_name":"PF Teacher"}');
select id as par from auth.users where email = 'pf_par@test' \gset
select id as own from auth.users where email = 'pf_own@test' \gset
select id as t1  from auth.users where email = 'pf_t1@test' \gset
select current_policy_version() as pv \gset
select count(*) as audit0 from audit_events \gset

set role authenticated;
select set_config('request.jwt.claim.sub', :'par', false);
select create_child('PF Child', 7::smallint, null, 'mother', :'pv') as ch \gset
reset role;

-- ===== 3. signed-out visitors are refused =====
set role anon;
select set_config('request.jwt.claim.sub', '', false);
select t.fails(format($$select consent_state(%L, 'ai_evaluation')$$, :'ch'), 'anon cannot read a child''s consent answers');
select t.fails(format($$select set_consent(%L, 'report_link', 'granted', %L)$$, :'ch', :'pv'), 'anon cannot write consent');
select t.fails(format($$select ai_allowed_for_assessment(%L)$$, gen_random_uuid()), 'anon cannot ask about AI permission');
select t.fails(format($$select batch_institution(%L)$$, gen_random_uuid()), 'anon cannot look up a batch''s centre');
select t.fails(format($$select teaches_batch(%L)$$, gen_random_uuid()), 'anon cannot call teaches_batch');
select t.fails(format($$select can_see_batch(%L)$$, gen_random_uuid()), 'anon cannot call can_see_batch');
select t.fails(format($$select assign_batch_teacher(%L, %L)$$, gen_random_uuid(), gen_random_uuid()), 'anon cannot assign teachers');
select t.fails(format($$select unassign_batch_teacher(%L, %L)$$, gen_random_uuid(), gen_random_uuid()), 'anon cannot remove teachers');
select t.fails(format($$select * from institution_activity(%L)$$, gen_random_uuid()), 'anon cannot read activity logs');
select t.fails(format($$select update_institution_profile(%L, 'x', 'y', 'school', null, null)$$, gen_random_uuid()), 'anon cannot edit a centre');
select t.fails('select on_batch_created()', 'anon cannot call a trigger function');
reset role;

-- ===== 4. signed-in users: internal-only functions are refused =====
set role authenticated;
select set_config('request.jwt.claim.sub', :'par', false);
select t.fails(format($$select consent_state(%L, 'ai_evaluation')$$, :'ch'), 'even the parent cannot call consent_state directly');
select t.fails(format($$select can_see_batch(%L)$$, gen_random_uuid()), 'can_see_batch is internal only');
select t.fails('select on_member_joined()', 'trigger functions cannot be called directly');
-- the app path still works: parent records a choice, and the AI check answers
select set_consent(:'ch', 'report_link', 'granted', :'pv');
select t.ok((select ai_allowed_for_assessment(gen_random_uuid()) is null), 'ai_allowed_for_assessment still answers (nothing for an unknown test)');
reset role;
select t.ok(consent_state(:'ch', 'report_link'), 'the parent''s choice was saved and is readable by the server');

-- ===== 5. centre flow: triggers and policies still work =====
set role authenticated;
select set_config('request.jwt.claim.sub', :'own', false);
select create_institution('PF Centre', 'Pune') as inst \gset
insert into batches (institution_id, name, class_level) values (:'inst', 'PF Batch', 7);
select id as b1 from batches where name = 'PF Batch' \gset
select create_institution_invite(:'inst', 'teacher') as tc \gset
select create_institution_invite(:'inst', 'student', :'b1', 30) as sc \gset
select update_institution_profile(:'inst', 'PF Centre', 'Pune', 'school', null, null);
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated; select redeem_teacher_invite(:'tc'); reset role;
select set_config('request.jwt.claim.sub', :'par', false);
set role authenticated; select redeem_student_invite(:'sc', :'ch', :'pv'); reset role;

select t.ok((select count(*) = 1 from audit_events where action = 'batch.created' and entity_id = :'b1'), 'batch trigger still fires for a signed-in owner');
select t.ok((select count(*) >= 1 from audit_events where action = 'member.joined' and detail->>'institution_id' = :'inst'), 'member trigger still fires');
select t.ok((select count(*) = 1 from audit_events where action = 'enrollment.started' and detail->>'institution_id' = :'inst'), 'enrolment trigger still fires');

select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated;
select assign_batch_teacher(:'b1', :'t1');
select t.ok((select count(*) >= 1 from institution_activity(:'inst', 50)), 'owner still reads the activity log');
reset role;

select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select t.ok((select count(*) = 1 from batches where id = :'b1'), 'assigned teacher sees the batch (policy uses teaches_batch)');
select t.ok((select count(*) >= 1 from batch_teachers where batch_id = :'b1'), 'batch teacher list readable (policy uses batch_institution)');
select t.ok((select count(*) = 1 from student_enrollments where institution_id = :'inst'), 'assigned teacher sees the enrolment');
select t.fails(format($$select assign_batch_teacher(%L, %L)$$, :'b1', :'t1'), 'a teacher still cannot assign teachers');
reset role;

select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated;
select unassign_batch_teacher(:'b1', :'t1');
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated;
select t.ok((select count(*) = 0 from batches where id = :'b1'), 'removed teacher no longer sees the batch');
reset role;
