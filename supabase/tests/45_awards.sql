-- M8: practice badges.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('aw_p@test', '{"role":"parent","full_name":"Aw Parent","adult_attested":"true"}'),
  ('aw_q@test', '{"role":"parent","full_name":"Aw Other","adult_attested":"true"}');
select id as ap from auth.users where email = 'aw_p@test' \gset
select id as aq from auth.users where email = 'aw_q@test' \gset
select id as topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select current_policy_version() as pv \gset
select content_id as sn from content_versions where fingerprint = 'seed-sniper-1' \gset
select content_id as lad from content_versions where fingerprint = 'seed-ladder-1' \gset
select set_config('request.jwt.claim.role', '', false);
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select public.create_child('Aw Kid', 7::smallint, null, 'mother', :'pv') as child \gset
select public.register_topic(:'child', :'topic', 'tuition', current_date - 2, 3::smallint);
select t.ok(jsonb_array_length(public.wk_awards(:'child')) = 5 and (select bool_and(not (x->>'earned')::boolean) from jsonb_array_elements(public.wk_awards(:'child')) x), 'five badges, none earned yet');
select set_config('request.jwt.claim.sub', :'aq', false);
select t.fails(format($$select public.wk_awards(%L)$$, :'child'), 'another family cannot check');
select set_config('request.jwt.claim.sub', :'ap', false);

-- Three good Sniper finishes earn Eagle Eye; two do not.
select public.wk_start(:'child', :'sn') as s1 \gset
reset role;
update public.workout_attempts set status = 'completed', completed_at = now(), summary = '{"percent": 90, "independent_percent": 50}' where id = :'s1';
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select public.wk_start(:'child', :'sn') as s2 \gset
reset role;
update public.workout_attempts set status = 'completed', completed_at = now(), summary = '{"percent": 90, "independent_percent": 50}' where id = :'s2';
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok(not (select (x->>'earned')::boolean from jsonb_array_elements(public.wk_awards(:'child')) x where x->>'code' = 'eagle_eye'), 'two good Sniper finishes are not enough');
select public.wk_start(:'child', :'sn') as s3 \gset
reset role;
update public.workout_attempts set status = 'completed', completed_at = now(), summary = '{"percent": 60, "independent_percent": 50}' where id = :'s3';
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok(not (select (x->>'earned')::boolean from jsonb_array_elements(public.wk_awards(:'child')) x where x->>'code' = 'eagle_eye'), 'a 60% finish does not count');
select public.wk_start(:'child', :'sn') as s4 \gset
reset role;
update public.workout_attempts set status = 'completed', completed_at = now(), summary = '{"percent": 100, "independent_percent": 50}' where id = :'s4';
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok((select (x->>'earned')::boolean from jsonb_array_elements(public.wk_awards(:'child')) x where x->>'code' = 'eagle_eye'), 'the third good finish earns Eagle Eye');
select t.ok((select count(*) = 1 from public.student_awards where student_id = :'child'), 'stored once');
select public.wk_awards(:'child');
select t.ok((select count(*) = 1 from public.student_awards where student_id = :'child'), 'checking again does not duplicate');

-- Solo Starter needs a fully independent ladder.
select public.wk_start(:'child', :'lad') as l1 \gset
reset role;
update public.workout_attempts set status = 'completed', completed_at = now(), summary = '{"percent": 100, "independent_percent": 50}' where id = :'l1';
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok(not (select (x->>'earned')::boolean from jsonb_array_elements(public.wk_awards(:'child')) x where x->>'code' = 'solo_starter'), 'a guided ladder does not earn Solo Starter');
select public.wk_start(:'child', :'lad') as l2 \gset
reset role;
update public.workout_attempts set status = 'completed', completed_at = now(), summary = '{"percent": 100, "independent_percent": 100}' where id = :'l2';
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok((select (x->>'earned')::boolean from jsonb_array_elements(public.wk_awards(:'child')) x where x->>'code' = 'solo_starter'), 'an independent ladder earns Solo Starter');

-- Families cannot write badges.
select t.fails(format($$insert into public.student_awards (student_id, code) values (%L, 'mythbuster')$$, :'child'), 'a family cannot grant itself a badge');
reset role;
