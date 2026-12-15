-- M3: playing workouts. Server-side marking, hint credit, gating, no answer leaks, no profile change.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('wk_p@test', '{"role":"parent","full_name":"Wk Parent","adult_attested":"true"}'),
  ('wk_q@test', '{"role":"parent","full_name":"Wk Other","adult_attested":"true"}');
select id as wp from auth.users where email = 'wk_p@test' \gset
select id as wq from auth.users where email = 'wk_q@test' \gset
select id as topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select current_policy_version() as pv \gset
select content_id as sn from content_versions where fingerprint = 'seed-sniper-1' \gset
select content_id as lad from content_versions where fingerprint = 'seed-ladder-1' \gset
select set_config('request.jwt.claim.role', '', false);

select t.ok((select count(*) >= 3 from content_items where topic_id = :'topic' and status = 'draft'), 'three pilot drafts seeded');

select set_config('request.jwt.claim.sub', :'wp', false);
set role authenticated;
select public.create_child('Wk Kid', 7::smallint, null, 'mother', :'pv') as child \gset
select t.ok(jsonb_array_length(public.wk_available(:'child')) = 0, 'nothing playable before the topic is registered');
select public.register_topic(:'child', :'topic', 'tuition', current_date - 2, 3::smallint);
select t.ok(jsonb_array_length(public.wk_available(:'child')) >= 3, 'workouts playable after registering');

-- Another parent cannot touch this child.
select set_config('request.jwt.claim.sub', :'wq', false);
select t.fails(format($$select public.wk_available(%L)$$, :'child'), 'other family cannot list');
select t.fails(format($$select public.wk_start(%L, %L)$$, :'child', :'sn'), 'other family cannot start');
select set_config('request.jwt.claim.sub', :'wp', false);

-- Sniper: gating, no leaks, marking.
select public.wk_start(:'child', :'sn') as a1 \gset
select t.ok(public.wk_start(:'child', :'sn') = :'a1'::uuid, 'starting again resumes');
select t.ok(public.wk_view(:'a1')::text !~ '"correct"\s*:\s*\[' and public.wk_view(:'a1')::text not like '%expected_answer%' and public.wk_view(:'a1')::text not like '%1/2%',
  'view carries no answer key');
select t.ok((select x->>'state' from jsonb_array_elements(public.wk_view(:'a1')->'steps') x where x->>'id' = 'solve') = 'locked', 'solve step is locked at first');
select t.fails(format($$select public.wk_answer(%L, 'solve', '{"v":"1/2"}')$$, :'a1'), 'cannot answer a locked step');
select t.ok(not (public.wk_answer(:'a1', 'read', '{"idx":[3,5],"unit":"cups"}')->>'correct')::boolean, 'missing a noise part is wrong');
select t.ok(not (public.wk_answer(:'a1', 'read', '{"idx":[3,5,7],"unit":"litres"}')->>'correct')::boolean, 'wrong unit is wrong');
select t.ok((public.wk_answer(:'a1', 'read', '{"idx":[7,3,5],"unit":"cups"}')->>'correct')::boolean, 'right set and unit is correct');
reset role;
select t.ok((select marks = 0 from workout_responses where attempt_id = :'a1' and try_no = 1 and step_id = 'read'), 'only the first try earns marks');
set role authenticated;
select t.fails(format($$select public.wk_finish(%L)$$, :'a1'), 'cannot finish with steps open');
select t.fails(format($$select public.wk_hint(%L, 'solve')$$, :'a1'), 'no hint where the author wrote none');
select t.ok((public.wk_answer(:'a1', 'solve', '{"v":"2/4"}')->>'correct')::boolean, 'equal fraction accepted');
select t.fails(format($$select public.wk_answer(%L, 'solve', '{"v":"1/2"}')$$, :'a1'), 'cannot answer a resolved step again');
select public.wk_finish(:'a1') as sum1 \gset
select t.ok((:'sum1'::jsonb->>'marks')::numeric = 2 and (:'sum1'::jsonb->>'max_marks')::numeric = 4, 'sniper: 2 of 4, first read was wrong');
select t.fails(format($$select public.wk_answer(%L, 'solve', '{"v":"1/2"}')$$, :'a1'), 'finished attempt is closed');

-- Ladder: solving alone gets the full mark; guided steps are hidden then.
select public.wk_start(:'child', :'lad') as a2 \gset
select t.ok((select count(*) = 1 from jsonb_array_elements(public.wk_view(:'a2')->'steps')), 'only the unscaffolded step is shown at first');
select t.ok((public.wk_answer(:'a2', 'final', '{"v":"2/5"}')->>'correct')::boolean, 'solved alone');
select t.ok((public.wk_finish(:'a2')->>'independent_percent')::numeric = 100, 'independence 100% when solved alone');

-- Ladder: wrong, then guided steps appear; hints cost credit.
select public.wk_start(:'child', :'lad') as a3 \gset
select t.ok(not (public.wk_answer(:'a3', 'final', '{"v":"3/5"}')->>'correct')::boolean, 'wrong final answer');
select t.ok((select count(*) = 4 from jsonb_array_elements(public.wk_view(:'a3')->'steps')), 'guided steps now shown');
select t.fails(format($$select public.wk_answer(%L, 'b', '{"v":"4/15"}')$$, :'a3'), 'step b locked until a');
select t.ok((public.wk_hint(:'a3', 'a')->>'level')::int = 1, 'first hint opens');
select t.ok(public.wk_view(:'a3')::text not like '%2/3%', 'hint text does not reveal the answer');
select public.wk_hint(:'a3', 'a');
select t.fails(format($$select public.wk_hint(%L, 'a')$$, :'a3'), 'no hints beyond the ladder');
select t.ok((public.wk_answer(:'a3', 'a', '{"v":"2/3"}')->>'correct')::boolean, 'a correct');
reset role;
select t.ok((select marks = 0.25 and hints_used = 2 from workout_responses where attempt_id = :'a3' and step_id = 'a' and try_no = 1), 'two hints leave a quarter of the credit');
set role authenticated;
select public.wk_answer(:'a3', 'b', '{"v":"4/15"}');
select public.wk_answer(:'a3', 'c', '{"v":"2/5"}');
select public.wk_finish(:'a3') as sum3 \gset
select t.ok((:'sum3'::jsonb->>'independent_percent')::numeric = 0 and (:'sum3'::jsonb->>'hints_used')::int = 2, 'guided help never counts as independent');

-- Practice does not touch the diagnostic profile.
reset role;
select t.ok((select count(*) = 0 from assessment_results where student_id = :'child'), 'no diagnostic result was created');
select t.ok((select count(*) = 3 from workout_assignments where student_id = :'child' and status = 'done'), 'assignments marked done');
set role authenticated;
select t.ok((select count(*) = 0 from workout_responses), 'families cannot read raw responses');
reset role;
