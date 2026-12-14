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
-- Review: frozen when the report is generated.
select t.ok((select jsonb_array_length(items) = 12 from assessment_reviews where assessment_id = :'a'), 'review holds all 12 questions');
select t.ok((select array_agg((i->>'question_id')::uuid order by (i->>'n')::int) = x.blueprint
             from assessment_reviews v, jsonb_array_elements(v.items) i, assessments x
             where v.assessment_id = :'a' and x.id = v.assessment_id group by x.blueprint), 'review keeps the original question order');
select t.ok((select count(*) filter (where i->>'status' = 'correct') = 9 and count(*) filter (where i->>'status' = 'incorrect') = 3
             from assessment_reviews v, jsonb_array_elements(v.items) i where v.assessment_id = :'a'), '9 correct and 3 incorrect are recorded');
select t.ok((select bool_and(i->>'correct_answer' is not null and jsonb_array_length(i->'steps') > 0)
             from assessment_reviews v, jsonb_array_elements(v.items) i where v.assessment_id = :'a'), 'every question has a correct answer and worked steps');
select t.ok((select count(*) = 4 from assessment_reviews v, jsonb_array_elements(v.items) i where v.assessment_id = :'a' and i->>'validation' = 'validated'), 'the four calculation questions are validated by the engine');
select t.ok((select count(*) = 8 from assessment_reviews v, jsonb_array_elements(v.items) i where v.assessment_id = :'a' and i->>'validation' = 'authored'), 'the other eight carry authored solutions awaiting teacher review');
select t.ok((select exists (select 1 from assessment_reviews v, jsonb_array_elements(v.items) i
             where v.assessment_id = :'a' and i->>'student_answer' = '5/12' and i->>'mistake' like '%adding the tops%'
               and i->'steps'->0->>'text' = '2 × 3 = 6')), 'a wrong typed answer gets a mistake explanation and the worked steps');
select t.ok((select review_unlocked_at is not null from assessments where id = :'a'), 'review access is persisted on the assessment');
reset role;

-- The engine itself.
select t.ok(public.fraction_product_steps('2/3', '3/4')->>'answer' = '1/2', '2/3 x 3/4 = 1/2');
select t.ok(public.fraction_product_steps('1/2', '1/3')->>'answer' = '1/6', '1/2 x 1/3 = 1/6');
select t.ok(public.fraction_product_steps('3/4', '8/9')->>'answer' = '2/3', '3/4 x 8/9 = 2/3');
select t.ok(jsonb_array_length(public.fraction_product_steps('1/2', '1/2')->'steps') = 4 and public.fraction_product_steps('1/2', '1/2')->>'answer' = '1/4', 'no-simplify case still has 4 steps');
select t.ok(public.fraction_product_steps('1/0', '1/2') is null, 'a zero denominator is refused');

-- A solution that disagrees with the approved answer is not shown as fact.
with q as (
  insert into questions (topic_id, dimension, difficulty, qtype, prompt, status, authored_by)
  values (:'frac_topic', 'application', 2, 'fraction', 'Broken test question about 2/3 x 3/5 ?', 'retired', 'admin') returning id)
insert into question_keys (question_id, correct, solution_spec)
  select id, '1/2', '{"kind":"fraction_product","operands":["2/3","3/5"]}' from q;
select id as broken from questions where prompt like 'Broken test question%' \gset
insert into assessments (student_id, topic_id, status, blueprint, uses_unreviewed, completed_at)
  values (:'child', :'frac_topic', 'completed', array[:'broken'::uuid], false, now()) returning id as broken_a \gset
insert into assessment_responses (assessment_id, question_id, answer, is_correct) values (:'broken_a', :'broken', '1/2', true);
select t.ok((select i->>'validation' = 'needs_review' and jsonb_array_length(i->'steps') = 0
             from jsonb_array_elements(public.build_review(:'broken_a')) i), 'a solution that fails the check is flagged for manual review and hidden');

-- Review rows are append-only.
select t.fails($$update assessment_reviews set items = '[]'$$, 'reviews are append-only');
select t.fails($$delete from assessment_reviews$$, 'reviews cannot be deleted');

-- Who can read a review.
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok((select count(*) = 1 from assessment_reviews where assessment_id = :'a'), 'linked parent can read the review');
reset role;
select set_config('request.jwt.claim.sub', :'ao', false);
set role authenticated;
select t.ok((select count(*) = 0 from assessment_reviews), 'unrelated parent cannot read any review');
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

-- During an active assessment nothing about answers or solutions is readable.
insert into app_config (key, version, value) select 'assessment.allow_unreviewed_questions', max(version) + 1, 'true' from app_config where key = 'assessment.allow_unreviewed_questions';
select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select public.start_assessment(:'child', :'frac_topic') as live \gset
select t.ok((select count(*) = 0 from assessment_reviews where assessment_id = :'live'), 'no review exists while the assessment is active');
select t.ok((select count(*) = 0 from question_keys), 'student cannot read answer keys during an assessment');
select t.ok(not (public.next_question(:'live')::text ~* 'correct|solution|steps|explanation'), 'the question payload carries no answer or solution');
select t.fails(format($$select public.finish_assessment(%L)$$, :'live'), 'cannot finish before answering everything, so no review can be forced');
reset role;
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok((select count(*) = 0 from assessment_reviews where assessment_id = :'live'), 'parent also sees no review for an active assessment');
reset role;

-- ===== Teacher access to the report and review (through an enrolment the parent agreed to) =====
insert into auth.users (email, raw_user_meta_data) values
  ('ao2@test', '{"role":"educator","full_name":"Report Owner"}'),
  ('ot2@test', '{"role":"educator","full_name":"Other Educator"}');
select id as eo from auth.users where email = 'ao2@test' \gset
select id as eother from auth.users where email = 'ot2@test' \gset
select set_config('request.jwt.claim.sub', :'eo', false);
set role authenticated;
select public.create_institution('Report Centre', 'Pune') as inst2 \gset
select public.create_institution_invite(:'inst2', 'student') as scode2 \gset
select t.ok((select count(*) = 0 from assessment_results), 'centre sees no report before the parent shares');
reset role;
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select public.redeem_student_invite(:'scode2', :'child', :'pv') as enr2 \gset
reset role;
select set_config('request.jwt.claim.sub', :'eo', false);
set role authenticated;
select t.ok((select count(*) = 1 from assessment_results), 'teacher sees the report after the parent shares');
select t.ok((select count(*) = 1 from assessment_reviews), 'teacher sees the question review');
reset role;
select set_config('request.jwt.claim.sub', :'eother', false);
set role authenticated;
select t.ok((select count(*) = 0 from assessment_results) and (select count(*) = 0 from assessment_reviews), 'an unrelated educator sees neither');
reset role;
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select public.end_enrollment(:'enr2');
reset role;
select set_config('request.jwt.claim.sub', :'eo', false);
set role authenticated;
select t.ok((select count(*) = 0 from assessment_results) and (select count(*) = 0 from assessment_reviews), 'teacher access ends when the parent ends the enrolment');
reset role;

-- ===== Written feedback =====
select set_config('request.jwt.claim.sub', :'ao', false);
set role authenticated;
select t.fails(format($$select public.save_review_feedback(%L, '[]'::jsonb, 'm', 'p')$$, :'a'), 'unrelated parent cannot save feedback');
reset role;
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select public.save_review_feedback(:'a', '[{"n":1,"question_id":"x","text":"t","status":"validated"}]'::jsonb, 'model-x', 'fb-v1');
select public.save_review_feedback(:'a', '[{"n":2,"question_id":"y","text":"t","status":"needs_review"}]'::jsonb, 'model-y', 'fb-v1');
select t.ok((select count(*) = 1 and bool_and(model = 'model-x') from review_feedback), 'feedback is saved once and the second save is ignored');
select t.fails($$update review_feedback set model = 'z'$$, 'feedback is append-only');
select t.fails($$insert into review_feedback (assessment_id, student_id, topic_id, items, model, prompt_version, validation_status) select assessment_id, student_id, topic_id, items, 'm', 'p', 'validated' from review_feedback$$, 'feedback cannot be written directly');
reset role;
select set_config('request.jwt.claim.sub', :'ao', false);
set role authenticated;
select t.ok((select count(*) = 0 from review_feedback), 'unrelated parent cannot read feedback');
reset role;

-- ===== Follow-up pool never joins the first assessment =====
select t.ok((select count(*) = 12 from questions where pool = 'followup'), 'twelve follow-up questions exist');
select t.ok((select count(*) = 12 from questions where pool = 'core' and authored_by = 'claude_draft' and topic_id = :'frac_topic'), 'core pool for the topic is still twelve questions');
select t.ok((select bool_and(pool = 'core') from questions where id = any (select unnest(blueprint) from assessments where id = :'a')), 'the first assessment used only core questions');
select t.ok((select count(*) = 0 from question_keys k join questions q on q.id = k.question_id where q.pool = 'followup' and jsonb_array_length(k.solution_steps) = 0 and k.solution_spec is null), 'every follow-up question has a solution');
select t.ok((select bool_and(public.frac_eq(public.fraction_product_steps(k.solution_spec->'operands'->>0, k.solution_spec->'operands'->>1)->>'answer', coalesce((select (regexp_match(o->>'text', '^\s*(-?\d+\s*/\s*\d+)'))[1] from jsonb_array_elements(q.options) o where o->>'id' = k.correct), k.correct))) from question_keys k join questions q on q.id = k.question_id where q.pool = 'followup' and k.solution_spec is not null), 'every follow-up calculation matches its approved answer');

-- ===== Follow-up check =====
insert into app_config (key, version, value) select 'assessment.allow_unreviewed_questions', max(version) + 1, 'true' from app_config where key = 'assessment.allow_unreviewed_questions';
select id as src_result from assessment_results where assessment_id = :'a' \gset
select set_config('request.jwt.claim.sub', :'ao', false);
set role authenticated;
select t.fails(format($$select public.start_followup(%L)$$, :'src_result'), 'unrelated parent cannot start a follow-up');
reset role;
select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select public.start_followup(:'src_result') as f \gset
select t.ok(public.start_followup(:'src_result') = :'f'::uuid, 'starting a follow-up again resumes it');
select t.ok((select array_length(blueprint, 1) between 2 and 6 from assessments where id = :'f'), 'follow-up has between 2 and 6 questions');
reset role;
select t.ok((select bool_and(q.pool = 'followup') from assessments x, unnest(x.blueprint) b(id) join questions q on q.id = b.id where x.id = :'f'), 'follow-up uses only follow-up questions');
select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select t.fails(format($$select public.finish_followup(%L)$$, :'f'), 'cannot finish a follow-up before answering');
select t.fails(format($$select public.finish_assessment(%L)$$, :'f'), 'the normal finish refuses a follow-up');
reset role;
-- Answer each follow-up question with a known wrong answer.
create temp table ans as
  select b.id as qid, (select w.key from jsonb_each_text(k.wrong_answers) w limit 1) as wrong
  from assessments x, unnest(x.blueprint) b(id) join question_keys k on k.question_id = b.id where x.id = :'f';
grant select on ans to authenticated;
select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select count(*) as submitted from (select public.submit_answer(:'f'::uuid, a.qid, a.wrong) from ans a) s;
select public.finish_followup(:'f');
select t.ok((select count(*) = 1 from followup_results where assessment_id = :'f'), 'follow-up result is saved');
select t.ok((select bool_and((g->>'again')::int > 0 and (g->>'correct')::int = 0) from followup_results r, jsonb_array_elements(r.gaps) g), 'wrong answers show the pattern again and no gap is marked correct');
select t.fails($$update followup_results set uses_unreviewed = false$$, 'follow-up results are append-only');
reset role;
select t.ok((select count(*) = 1 from assessment_results where id = :'src_result'), 'the original report is untouched');
select t.ok((select count(*) = 1 from assessment_reviews where assessment_id = :'a'), 'the original review is untouched');
select set_config('request.jwt.claim.sub', :'ap', false);
set role authenticated;
select t.ok((select count(*) = 1 from followup_results), 'parent can read the follow-up result');
reset role;
select set_config('request.jwt.claim.sub', :'ao', false);
set role authenticated;
select t.ok((select count(*) = 0 from followup_results), 'unrelated parent cannot read the follow-up result');
reset role;
-- ===== Reassessment =====
-- A repeat assessment starts as a normal (initial) assessment, draws on every pool and prefers unseen questions.
select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select public.start_assessment(:'child', :'frac_topic') as a2 \gset
select t.ok((select kind = 'initial' from assessments where id = :'a2'), 'a repeat assessment starts as initial');
select t.ok((select array_length(blueprint, 1) = 12 from assessments where id = :'a2'), 'the repeat assessment has the same length as the first');
reset role;
select t.ok((select count(*) >= 6 from assessments x, unnest(x.blueprint) b(id)
             where x.id = :'a2' and not exists (select 1 from assessment_responses r join assessments y on y.id = r.assessment_id where y.student_id = x.student_id and r.question_id = b.id)),
            'at least half of the repeat questions are new to the student');
create temp table ans2 as
  select b.id as qid, k.correct from assessments x, unnest(x.blueprint) b(id) join question_keys k on k.question_id = b.id where x.id = :'a2';
grant select on ans2 to authenticated;
select set_config('request.jwt.claim.sub', :'ak', false);
set role authenticated;
select count(*) as submitted2 from (select public.submit_answer(:'a2'::uuid, a.qid, a.correct) from ans2 a) s;
select public.finish_assessment(:'a2') as r2 \gset
reset role;
select t.ok((select attempt_no = 2 and previous_result = :'src_result'::uuid from assessment_results where id = :'r2'), 'the second result is attempt 2 and points at the first');
select t.ok((select attempt_no = 1 and previous_result is null from assessment_results where id = :'src_result'), 'the first result is attempt 1');
select t.ok((select overall_score = 100 from assessment_results where id = :'r2'), 'all correct answers give a full score');
select set_config('request.jwt.claim.sub', :'ao', false);
set role authenticated;
select t.ok((select count(*) = 0 from assessment_results where id = :'r2'), 'unrelated parent cannot read the new result');
reset role;
