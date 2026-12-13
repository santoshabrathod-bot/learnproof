-- Phase 2 tests: assessment engine access, answer secrecy and scoring.
\set ON_ERROR_STOP 1
create schema if not exists t;
select set_config('request.jwt.claim.role', '', false);

insert into auth.users (email, raw_user_meta_data) values
  ('ap@test', '{"role":"parent","full_name":"Assessment Parent","adult_attested":"true"}'),
  ('ak@test', '{"role":"student","full_name":"Assessment Kid"}'),
  ('ao@test', '{"role":"parent","full_name":"Other Parent","adult_attested":"true"}');
select id as ap from auth.users where email = 'ap@test' \gset
select id as ak from auth.users where email = 'ak@test' \gset
select id as ao from auth.users where email = 'ao@test' \gset
select id as frac_topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select id as other_topic from topics where title = 'Equivalent fractions' limit 1 \gset
select current_policy_version() as pv \gset

select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select public.create_child('Asha', 7::smallint, null, 'mother', :'pv') as child \gset
select public.create_student_claim_code(:'child') as claim \gset
reset role;
select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select public.claim_student_record(:'claim');
reset role;

-- Question bank is closed to students and parents.
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok((select count(*) = 0 from questions), 'parent cannot read the question bank');
select t.ok((select count(*) = 0 from question_keys), 'parent cannot read answer keys');
select t.fails($$select public.start_assessment('00000000-0000-0000-0000-000000000000', gen_random_uuid())$$, 'unknown student is rejected');
-- Topic must be registered first.
select t.fails(format($$select public.start_assessment(%L, %L)$$, :'child', :'frac_topic'), 'assessment needs a registered topic');
select public.register_topic(:'child', :'frac_topic', 'tuition', current_date - 2, 3::smallint);
-- A topic without questions cannot start.
select public.register_topic(:'child', :'other_topic', 'school', current_date - 2, 3::smallint);
select t.fails(format($$select public.start_assessment(%L, %L)$$, :'child', :'other_topic'), 'topic without enough questions cannot start');

select set_config('request.jwt.claim.sub', :'ao', false);
set role authenticated;
select t.fails(format($$select public.start_assessment(%L, %L)$$, :'child', :'frac_topic'), 'unrelated parent cannot start an assessment for another child');
reset role;

set role authenticated;
select t.ok(public.assessable_topics(array[:'frac_topic'::uuid, :'other_topic'::uuid]) = array[:'frac_topic'::uuid], 'only topics with enough questions are assessable');
reset role;

-- Student starts and answers.
select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select public.start_assessment(:'child', :'frac_topic') as a \gset
select t.ok(public.start_assessment(:'child', :'frac_topic') = :'a'::uuid, 'starting again resumes the open assessment');
select t.ok((select array_length(blueprint, 1) = 12 from assessments where id = :'a'), 'blueprint has 12 questions');
select t.ok((select count(*) = 0 from assessment_responses), 'student cannot read responses');
select t.ok(public.next_question(:'a') ? 'question' and not (public.next_question(:'a')->'question' ? 'correct'), 'next question carries no answer key');
select t.fails($$insert into assessment_responses (assessment_id, question_id, answer, is_correct) select id, blueprint[1], 'a', true from assessments$$, 'no direct writes to responses');
select t.fails($$update assessments set status = 'completed'$$, 'no direct updates to assessments');
reset role;

-- Answer every question as the student: correct for all but the multiply-makes-bigger and add-instead cases.
do $$
declare
  a uuid := (select id from public.assessments order by started_at desc limit 1);
  r jsonb; q record; ans text;
begin
  perform set_config('request.jwt.claim.sub', (select id::text from auth.users where email = 'ak@test'), false);
  set local role authenticated;
  loop
    r := public.next_question(a);
    exit when (r->>'done')::boolean;
    -- peek at the key as the owner to choose answers deterministically
    reset role;
    select k.correct, k.wrong_answers, qq.qtype, qq.dimension, qq.id into q
      from public.questions qq join public.question_keys k on k.question_id = qq.id
      where qq.id = (r->'question'->>'id')::uuid;
    if q.dimension = 'reasoning' then
      -- wrong on both reasoning questions, choosing the misconception option
      ans := (select key from jsonb_each_text(q.wrong_answers) limit 1);
    elsif q.dimension = 'independent_execution' and q.correct = '6/35' then
      ans := '5/12';
    else
      ans := q.correct;
    end if;
    set local role authenticated;
    perform public.submit_answer(a, q.id, ans);
  end loop;
  reset role;
end $$;

select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select t.fails(format($$select public.submit_answer(%L, (select blueprint[1] from assessments where id = %L), 'a')$$, :'a', :'a'), 'a question cannot be answered twice');
select public.finish_assessment(:'a') as res \gset
select t.fails(format($$select public.finish_assessment(%L)$$, :'a'), 'an assessment cannot be finished twice');
select t.ok((select status = 'completed' from assessments where id = :'a'), 'assessment is completed');
select t.ok((select (dimension_scores->'reasoning'->>'score')::numeric = 0 from assessment_results where id = :'res'), 'reasoning scored 0 of 2');
select t.ok((select (dimension_scores->'recall'->>'score')::numeric = 100 from assessment_results where id = :'res'), 'recall scored 2 of 2');
select t.ok((select (dimension_scores->'independent_execution'->>'score')::numeric = 50 from assessment_results where id = :'res'), 'independent execution scored 1 of 2');
-- Weighted: concept 20, recall 10, comprehension 15 all 100; reasoning 20 at 0; application 20 at 100; execution 15 at 50.
select t.ok((select overall_score = 72.5 from assessment_results where id = :'res'), 'overall score is the weighted mean (72.5)');
select t.ok((select band = 'Strong competency' from assessment_results where id = :'res'), 'band follows configured thresholds');
select t.ok((select overall_low < overall_score and overall_high > overall_score from assessment_results where id = :'res'), 'a range surrounds the point estimate');
select t.ok((select overall_high - overall_low between 20 and 40 from assessment_results where id = :'res'), 'with 12 items the range is honestly wide');
select t.ok((select band_low <> band_high from assessment_results where id = :'res'), 'report shows more than one possible band');
select t.ok((select evidence = 'initial' and uses_unreviewed from assessment_results where id = :'res'), 'result is flagged as using unreviewed questions');
select t.ok((select jsonb_array_length(misconceptions) = 2 from assessment_results where id = :'res'), 'two distinct misconceptions detected');
select t.ok((select exists (select 1 from jsonb_array_elements(misconceptions) m where m->>'code' = 'mf_multiply_makes_bigger' and (m->>'times')::int = 2) from assessment_results where id = :'res'), 'repeated misconception is counted twice');
reset role;

-- Results are append-only, even for the owner.
select t.fails($$update assessment_results set overall_score = 100$$, 'results are append-only');
select t.fails($$delete from assessment_responses$$, 'responses are append-only');

-- Who can read the result.
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok((select count(*) = 1 from assessment_results), 'linked parent can read the result');
reset role;
select set_config('request.jwt.claim.sub', :'ao', false);
set role authenticated;
select t.ok((select count(*) = 0 from assessment_results), 'unrelated parent cannot read the result');
select t.ok((select count(*) = 0 from assessments), 'unrelated parent cannot read assessments');
reset role;

-- Config is data: raising the pass bar to require reviewed questions blocks new drafts.
insert into app_config (key, version, value) values ('assessment.allow_unreviewed_questions', 2, 'false');
select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select t.fails(format($$select public.start_assessment(%L, %L)$$, :'child', :'frac_topic'), 'drafts are refused once unreviewed questions are switched off');
reset role;
-- The new function is not exposed to anonymous callers.
set role anon;
select t.fails($$select public.next_question(gen_random_uuid())$$, 'anonymous cannot call assessment functions');
reset role;
