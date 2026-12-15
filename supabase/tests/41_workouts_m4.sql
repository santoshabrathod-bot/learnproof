-- M4: order, recall and branching workouts.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('w4_p@test', '{"role":"parent","full_name":"W4 Parent","adult_attested":"true"}');
select id as wp from auth.users where email = 'w4_p@test' \gset
select id as topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select current_policy_version() as pv \gset
select content_id as dom from content_versions where fingerprint = 'seed-domino-1' \gset
select content_id as dump from content_versions where fingerprint = 'seed-dump-1' \gset
select content_id as mis from content_versions where fingerprint = 'seed-mission-1' \gset
select set_config('request.jwt.claim.role', '', false);
select set_config('request.jwt.claim.sub', :'wp', false);
set role authenticated;
select public.create_child('W4 Kid', 7::smallint, null, 'mother', :'pv') as child \gset
select public.register_topic(:'child', :'topic', 'tuition', current_date - 2, 3::smallint);

-- Domino chain
select public.wk_start(:'child', :'dom') as d \gset
select t.ok(public.wk_view(:'d')::text not like '%"correct": ["t1"%' and jsonb_array_length(public.wk_view(:'d')->'steps'->0->'options') = 5, 'tiles shown shuffled, order not given away');
select t.ok(not (public.wk_answer(:'d', 'chain', '{"order":["t1","t3","t2","t4","t5"]}')->>'correct')::boolean, 'wrong order is not correct');
select t.ok((public.wk_answer(:'d', 'chain', '{"order":["t1","t2","t3","t4","t5"]}')->>'correct')::boolean, 'right order is correct');
select t.ok((public.wk_answer(:'d', 'why', '{"v":"a"}')->>'correct')::boolean, 'why answered');
select public.wk_finish(:'d') as ds \gset
select t.ok((:'ds'::jsonb->>'marks')::numeric = 2.8, 'only the first try earns marks (1.8 for the chain, 1 for why)');
reset role;
select t.ok((select marks = 1.8 from workout_responses where attempt_id = :'d' and step_id = 'chain' and try_no = 1), 'partial credit: 3 of 5 tiles in place on the first try');
set role authenticated;

-- Brain dump
select public.wk_start(:'child', :'dump') as b \gset
select t.ok((public.wk_answer(:'b', 'dump', '{"v":"Numerator, denominator, product, simplify"}')->'detail'->>'matched')::int = 4, 'recall matches term groups, case-insensitively');
select public.wk_finish(:'b') as bs \gset
select t.ok((:'bs'::jsonb->>'marks')::numeric = 2.667, 'recall marks are proportional (4 of 6 of 4 marks)');

-- Mission: good branch
select public.wk_start(:'child', :'mis') as m \gset
select t.ok((select count(*) = 1 from jsonb_array_elements(public.wk_view(:'m')->'steps')), 'only the first decision shows at first');
select t.ok(public.wk_view(:'m')::text not like '%consequence%' and public.wk_view(:'m')::text not like '%"credit"%', 'no credits leaked');
select t.ok(public.wk_answer(:'m', 'plan', '{"v":"b"}')->>'feedback' like 'Right%', 'consequence shown after the choice');
select t.ok((select array_agg(x->>'id') = array['plan','calc'] from jsonb_array_elements(public.wk_view(:'m')->'steps') x), 'good branch opens the calculation');
select public.wk_answer(:'m', 'calc', '{"v":"1/2"}');
select t.ok((public.wk_finish(:'m')->>'marks')::numeric = 4, 'good branch scores 4 of 4');

-- Mission: other branch
select public.wk_start(:'child', :'mis') as m2 \gset
select public.wk_answer(:'m2', 'plan', '{"v":"a"}');
select t.ok((select array_agg(x->>'id') = array['plan','sense','calc2'] from jsonb_array_elements(public.wk_view(:'m2')->'steps') x), 'wrong choice opens the sense check and recalculation, not the first calculation');
select t.fails(format($$select public.wk_answer(%L, 'calc', '{"v":"1/2"}')$$, :'m2'), 'the other branch is closed');
select public.wk_answer(:'m2', 'sense', '{"v":"y"}');
select public.wk_answer(:'m2', 'sense', '{"v":"x"}');
select public.wk_answer(:'m2', 'calc2', '{"v":"1/2"}');
select public.wk_finish(:'m2') as ms \gset
select t.ok((:'ms'::jsonb->>'max_marks')::numeric = 4 and (:'ms'::jsonb->>'marks')::numeric = 1, 'other branch: max counts the path taken, only first-try marks earned');
reset role;
