-- Delivery and marking of the multi-part pilot form.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('cp@test', '{"role":"parent","full_name":"Cog Parent","adult_attested":"true"}'),
  ('cq@test', '{"role":"parent","full_name":"Cog Other","adult_attested":"true"}');
select id as cp from auth.users where email = 'cp@test' \gset
select id as cq from auth.users where email = 'cq@test' \gset
select id as frac_topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select current_policy_version() as pv \gset
select set_config('request.jwt.claim.role', '', false);

-- Marking rules, tested directly.
select t.ok(public.cog_mark_step('{"marks":2,"answer":{"type":"fraction","correct":"1/2"}}', ' 2/4 ') = 2, 'an equal fraction gets full marks');
select t.ok(public.cog_mark_step('{"marks":3,"answer":{"type":"fraction","correct":"2/5","partial_credit":{"4/15":1,"2/3":1}}}', '4/15') = 1, 'listed partial credit is given');
select t.ok(public.cog_mark_step('{"marks":3,"answer":{"type":"fraction","correct":"2/5","partial_credit":{"4/15":1}}}', 'abc') = 0, 'an unreadable fraction gets 0');
select t.ok(public.cog_mark_step('{"marks":1,"answer":{"type":"mcq","correct":"B"}}', 'B') = 1 and public.cog_mark_step('{"marks":1,"answer":{"type":"mcq","correct":"B"}}', 'C') = 0, 'multiple choice is all or nothing');
select t.ok(public.cog_mark_step('{"marks":1,"answer":{"type":"text","accepted":["multiplying"]}}', ' Multiplying ') = 1 and public.cog_mark_step('{"marks":1,"answer":{"type":"text","accepted":["multiplying"]}}', 'adding') = 0, 'text must match a listed answer');

-- Correct answers for each part, kept outside the user's reach.
create temp table ans as
  select m.question_id, m.position,
         jsonb_object_agg(s->>'id', coalesce(s->'answer'->>'correct', s->'answer'->'accepted'->>0)) as answers
  from public.assessment_question_mappings m join public.assessment_blueprints bp on bp.id = m.blueprint_id and bp.name like 'Class 7 Maths%Form A%'
  join public.scoring_rubrics sr on sr.question_id = m.question_id, jsonb_array_elements(sr.steps) s
  group by m.question_id, m.position;
grant select on ans to authenticated;

select set_config('request.jwt.claim.sub', :'cp', false);
set role authenticated;
select public.create_child('Dev', 7::smallint, null, 'mother', :'pv') as child \gset
select t.ok(:'frac_topic'::uuid = any (public.cog_topics_ready(array[:'frac_topic'::uuid])), 'the pilot topic shows a form is ready');
select t.fails(format($$select public.cog_start(%L, %L)$$, :'child', :'frac_topic'), 'topic must be registered first');
select public.register_topic(:'child', :'frac_topic', 'tuition', current_date - 2, 3::smallint);
select public.cog_start(:'child', :'frac_topic') as asmt \gset
select t.ok(public.cog_start(:'child', :'frac_topic') = :'asmt'::uuid, 'starting again returns the open assessment');

-- The question carries parts but never the key.
select t.ok((select (public.cog_next(:'asmt'))::text not like '%correct%' and (public.cog_next(:'asmt'))::text not like '%accepted%'
        and jsonb_array_length(public.cog_next(:'asmt')->'question'->'steps') = 2), 'first question shows two parts and no answers');

-- Another family cannot see or answer it.
reset role;
select set_config('request.jwt.claim.sub', :'cq', false);
set role authenticated;
select t.fails(format($$select public.cog_next(%L)$$, :'asmt'), 'another parent cannot open the assessment');
reset role;
select set_config('request.jwt.claim.sub', :'cp', false);
set role authenticated;

-- Answer nine questions, try to finish early, then answer the tenth.
select set_config('app.asmt', :'asmt', false);
do $$
declare r record; a uuid := current_setting('app.asmt')::uuid;
begin
  for r in select * from ans where position <= 9 order by position loop
    perform public.cog_submit(a, r.question_id, r.answers);
  end loop;
end $$;
select t.fails(format($$select public.cog_finish(%L)$$, :'asmt'), 'cannot finish with a question unanswered');
select t.ok((public.cog_next(:'asmt')->>'answered')::int = 9 and (public.cog_next(:'asmt')->'question'->>'section') like 'C:%', 'tenth question is next');
select t.fails(format($$select public.cog_submit(%L, %L, '{}')$$, :'asmt', (select question_id from ans where position = 1)), 'a question cannot be answered twice');
select public.cog_submit(:'asmt', (select question_id from ans where position = 10), (select answers from ans where position = 10));
select public.cog_finish(:'asmt') as result \gset
select t.fails(format($$select public.cog_finish(%L)$$, :'asmt'), 'cannot finish twice');
select t.ok((public.cog_report(:'result')->'parameters') is not null, 'the family can open the report');
reset role;

select t.ok((select scoring_version = 'cognitive-v1' and overall_score is null and items_answered = 10 and uses_unreviewed from public.assessment_results where id = :'result'), 'result is a framework result');
select t.ok((select count(*) = 6 and bool_and(final_score = 100) from public.parameter_scores where result_id = :'result'), 'full marks give 100 on every parameter');
select t.ok((select count(*) = 10 from public.result_items where result_id = :'result'), 'ten items saved for the report');
select t.ok((select count(*) = 1 and min(rule_code) = 'R7' from public.diagnostic_findings where result_id = :'result'), 'full marks give only the all-round strength finding');
select t.ok((select status = 'completed' from public.assessments where id = :'asmt'), 'assessment is completed');
select t.ok((select sum(marks) = 25 from public.cog_step_responses where assessment_id = :'asmt'), 'all 25 marks recorded');

-- Students and parents cannot read marks directly.
select set_config('request.jwt.claim.sub', :'cp', false);
set role authenticated;
select t.ok((select count(*) = 0 from public.cog_step_responses), 'marks per part are not readable by the family');
reset role;
