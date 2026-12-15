-- M9: dashboard data and who may read it.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('db_p@test', '{"role":"parent","full_name":"Db Parent","adult_attested":"true"}'),
  ('db_q@test', '{"role":"parent","full_name":"Db Other","adult_attested":"true"}'),
  ('db_e@test', '{"role":"educator","full_name":"Db Teacher"}'),
  ('db_x@test', '{"role":"educator","full_name":"Db Stranger"}'),
  ('db_a@test', '{"role":"educator","full_name":"Db Admin"}');
select id as dp from auth.users where email = 'db_p@test' \gset
select id as dq from auth.users where email = 'db_q@test' \gset
select id as de from auth.users where email = 'db_e@test' \gset
select id as dx from auth.users where email = 'db_x@test' \gset
select id as da from auth.users where email = 'db_a@test' \gset
select id as topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select current_policy_version() as pv \gset
select content_id as sn from content_versions where fingerprint = 'seed-sniper-1' \gset
select set_config('request.jwt.claim.role', 'service_role', false);
update profiles set role = 'admin' where id = :'da';
select set_config('request.jwt.claim.role', '', false);

select set_config('request.jwt.claim.sub', :'dp', false);
set role authenticated;
select public.create_child('Db Kid', 7::smallint, null, 'mother', :'pv') as child \gset
select public.register_topic(:'child', :'topic', 'tuition', current_date - 2, 3::smallint);
select t.ok((public.wk_digest(:'child')->>'workouts')::int = 0 and public.wk_digest(:'child')->>'last_practice' is null, 'empty digest before any practice');
select public.wk_start(:'child', :'sn') as a1 \gset
reset role;
update public.workout_attempts set status = 'completed', started_at = now() - interval '6 minutes', completed_at = now(),
  summary = '{"percent": 75, "independent_percent": 50, "hints_used": 2}' where id = :'a1';
select set_config('request.jwt.claim.sub', :'dp', false);
set role authenticated;
select public.wk_digest(:'child') as dg \gset
select t.ok((:'dg'::jsonb->>'workouts')::int = 1 and (:'dg'::jsonb->>'minutes')::int = 6 and (:'dg'::jsonb->>'hints_used')::int = 2
  and (:'dg'::jsonb->>'avg_independent_percent')::int = 50 and (:'dg'::jsonb->>'active_days')::int = 1, 'digest counts the finished workout');
select t.ok((select (x->>'workouts')::int = 1 from jsonb_array_elements(:'dg'::jsonb->'by_parameter') x where x->>'parameter' = 'P5')
  and jsonb_array_length(:'dg'::jsonb->'by_parameter') = 6, 'one workout on P5, six parameters listed');
select set_config('request.jwt.claim.sub', :'dq', false);
select t.fails(format($$select public.wk_digest(%L)$$, :'child'), 'another family cannot read the digest');
select t.ok(public.wk_educator_practice() = '[]'::jsonb, 'a parent has no educator view');
select t.fails($$select public.wk_content_analytics()$$, 'a parent cannot read content analytics');

-- Educator: sees the student only after the parent shares.
select set_config('request.jwt.claim.sub', :'de', false);
select public.create_institution('Digest Centre', 'Pune') as inst \gset
select public.create_institution_invite(:'inst', 'student') as code \gset
select t.ok(public.wk_educator_practice() = '[]'::jsonb, 'educator sees nobody before the parent shares');
reset role;
select set_config('request.jwt.claim.sub', :'dp', false);
set role authenticated;
select public.redeem_student_invite(:'code', :'child', :'pv') as enr \gset
select set_config('request.jwt.claim.sub', :'de', false);
select public.wk_educator_practice() as ep \gset
select t.ok(jsonb_array_length(:'ep'::jsonb) = 1 and (:'ep'::jsonb->0->>'workouts')::int = 1 and (:'ep'::jsonb->0->>'name') = 'Db Kid', 'educator sees the shared student and the practice');
select set_config('request.jwt.claim.sub', :'dx', false);
select t.ok(public.wk_educator_practice() = '[]'::jsonb, 'an unrelated educator sees nobody');
select set_config('request.jwt.claim.sub', :'dp', false);
select public.end_enrollment(:'enr');
select set_config('request.jwt.claim.sub', :'de', false);
select t.ok(public.wk_educator_practice() = '[]'::jsonb, 'access ends with the enrolment');

-- Admin analytics.
select set_config('request.jwt.claim.sub', :'da', false);
select public.wk_content_analytics() as ca \gset
select t.ok((select (x->>'started')::int >= 1 and (x->>'completed')::int >= 1 from jsonb_array_elements(:'ca'::jsonb) x where (x->>'content_id')::uuid = :'sn'), 'analytics counts attempts for the item');
select t.ok(jsonb_array_length(:'ca'::jsonb) >= 6, 'analytics lists every item');
reset role;
