-- M8: Form B and repeat checks.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('fb_p@test', '{"role":"parent","full_name":"Fb Parent","adult_attested":"true"}'),
  ('fb_q@test', '{"role":"parent","full_name":"Fb Other","adult_attested":"true"}');
select id as rp from auth.users where email = 'fb_p@test' \gset
select id as rq from auth.users where email = 'fb_q@test' \gset
select id as topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select current_policy_version() as pv \gset
select set_config('request.jwt.claim.role', '', false);

create temp table ans as
  select sr.question_id, jsonb_object_agg(s->>'id', coalesce(s->'answer'->>'correct', s->'answer'->'accepted'->>0)) as answers
  from public.scoring_rubrics sr, jsonb_array_elements(sr.steps) s group by sr.question_id;
grant select on ans to authenticated;

-- The two forms measure the same things with different questions.
select id as fa from assessment_blueprints where name like 'Class 7 Maths%Form A%' \gset
select id as fb from assessment_blueprints where name like '%Form B%' \gset
select t.ok((select count(*) = 10 and sum(q.max_marks) = 25 from assessment_question_mappings m join questions q on q.id = m.question_id where m.blueprint_id = :'fb'), 'Form B has ten questions and 25 marks');
select t.ok((select count(*) = 0 from assessment_question_mappings a join assessment_question_mappings b on a.question_id = b.question_id where a.blueprint_id = :'fa' and b.blueprint_id = :'fb'), 'the forms share no question');
select t.ok((select bool_and(va.w1 = vb.w1 and va.w2 = vb.w2 and va.w3 = vb.w3 and va.w4 = vb.w4 and va.w5 = vb.w5 and va.w6 = vb.w6)
    from assessment_question_mappings ma join assessment_question_mappings mb on mb.position = ma.position and mb.blueprint_id = :'fb'
    join question_weight_vectors_current va on va.question_id = ma.question_id join question_weight_vectors_current vb on vb.question_id = mb.question_id
    where ma.blueprint_id = :'fa'), 'same weight vector at every position');
select t.ok((select bool_and(s.total = q.max_marks) from assessment_question_mappings m join questions q on q.id = m.question_id
    join (select question_id, sum((e->>'marks')::numeric) total from scoring_rubrics, jsonb_array_elements(steps) e group by question_id) s on s.question_id = q.id
    where m.blueprint_id = :'fb'), 'Form B rubric marks add up');

select set_config('request.jwt.claim.sub', :'rp', false);
set role authenticated;
select public.create_child('Fb Kid', 7::smallint, null, 'mother', :'pv') as child \gset
select public.register_topic(:'child', :'topic', 'tuition', current_date - 2, 3::smallint);
select public.cog_start(:'child', :'topic') as a1 \gset
select set_config('app.asmt', :'a1', false);
do $$
declare q uuid; a uuid := current_setting('app.asmt')::uuid;
begin
  for q in select unnest(blueprint) from public.assessments where id = a loop
    perform public.cog_submit(a, q, (select answers from ans where question_id = q));
  end loop;
end $$;
select public.cog_finish(:'a1') as r1 \gset
select t.ok(public.cog_compare_latest(:'r1') is null, 'first result has nothing to compare with');

select public.cog_start(:'child', :'topic') as a2 \gset
select t.ok(:'a2' <> :'a1', 'a second check is a new assessment');
reset role;
select t.ok((select count(*) = 10 from (select unnest(blueprint) q from public.assessments where id = :'a1') z) and (select count(*) = 0 from (select unnest(blueprint) q from public.assessments where id = :'a1' intersect select unnest(blueprint) from public.assessments where id = :'a2') z), 'the second check uses different questions (Form B)');
select set_config('request.jwt.claim.sub', :'rp', false);
set role authenticated;
select set_config('app.asmt', :'a2', false);
do $$
declare q uuid; a uuid := current_setting('app.asmt')::uuid;
begin
  for q in select unnest(blueprint) from public.assessments where id = a loop
    perform public.cog_submit(a, q, (select answers from ans where question_id = q));
  end loop;
end $$;
select public.cog_finish(:'a2') as r2 \gset
select public.cog_compare_latest(:'r2') as cmp \gset
select t.ok((:'cmp'::jsonb->>'comparable')::boolean, 'the two forms are comparable');
select t.ok((:'cmp'::jsonb->>'coverage_match')::numeric = 1, 'identical coverage');
select t.ok((select bool_and(value->>'status' = 'steady') from jsonb_each(:'cmp'::jsonb->'changes')), 'full marks both times: every parameter steady');

-- A third start returns to the form seen least, which is Form A again.
select public.cog_start(:'child', :'topic') as a3 \gset
reset role;
select t.ok((select blueprint = (select array_agg(m.question_id order by m.position) from assessment_question_mappings m where m.blueprint_id = :'fa') from assessments where id = :'a3'), 'third check cycles back to Form A');
select set_config('request.jwt.claim.sub', :'rq', false);
set role authenticated;
select t.fails(format($$select public.cog_compare_latest(%L)$$, :'r2'), 'another family cannot trigger a comparison');
reset role;
