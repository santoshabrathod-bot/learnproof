-- Cognitive framework Phase 8: question-bank structure and a draft Class 7 pilot form in the blueprint's shape.
-- The ten questions are Claude drafts. They sit in their own pool, so no current assessment can pick them up.
-- Delivery and marking of multi-part questions is a later step; this migration stores the content, marks,
-- weight vectors and answer keys so a teacher can review them first.

alter table public.questions drop constraint questions_qtype_check;
alter table public.questions drop constraint questions_check;
alter table public.questions drop constraint questions_pool_check;
alter table public.questions add constraint questions_qtype_check check (qtype in ('mcq', 'fraction', 'multipart'));
alter table public.questions add constraint questions_check check (
  (qtype = 'mcq' and jsonb_typeof(options) = 'array' and jsonb_array_length(options) between 2 and 6)
  or (qtype in ('fraction', 'multipart') and options is null));
alter table public.questions add constraint questions_pool_check check (pool in ('core', 'followup', 'cognitive'));

-- A repeat assessment still draws from the core and follow-up pools only; the cognitive pool is kept apart.
create or replace function public.start_assessment(p_student uuid, p_topic uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_len jsonb := public.config_value('assessment.length');
  v_min int := (v_len->>'min_items')::int;
  v_max int := (v_len->>'max_items')::int;
  v_allow boolean := coalesce((public.config_value('assessment.allow_unreviewed_questions'))::boolean, false);
  v_ids uuid[];
  v_unreviewed boolean;
  v_id uuid;
  v_prev_len int;
  v_per_dim int;
begin
  if not public.can_act_for_student(p_student) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.students where id = p_student and consent_status = 'granted') then
    raise exception 'a parent must link and give consent before an assessment can start' using errcode = '42501';
  end if;
  if not exists (select 1 from public.student_topics where student_id = p_student and topic_id = p_topic) then
    raise exception 'register this topic first' using errcode = '22023';
  end if;
  select id into v_id from public.assessments
    where student_id = p_student and topic_id = p_topic and kind = 'initial' and status = 'in_progress';
  if v_id is not null then return v_id; end if;

  -- A repeat assessment draws from every pool and prefers questions this student has not seen,
  -- so a change in result is not just memory of the same twelve questions.
  select array_length(x.blueprint, 1) into v_prev_len
    from public.assessment_results r join public.assessments x on x.id = r.assessment_id
    where r.student_id = p_student and r.topic_id = p_topic order by r.created_at desc limit 1;
  v_per_dim := case when v_prev_len is null then ceil(v_max::numeric / 6)::int else ceil(v_prev_len::numeric / 6)::int end;

  with seen as (
    select r.question_id, count(*) as n
    from public.assessment_responses r join public.assessments x on x.id = r.assessment_id
    where x.student_id = p_student group by r.question_id
  ), eligible as (
    select q.id, q.status,
           row_number() over (partition by q.dimension order by coalesce(s.n, 0), q.difficulty, random()) as rn
    from public.questions q left join seen s on s.question_id = q.id
    where q.topic_id = p_topic
      and (case when v_prev_len is not null then q.pool in ('core', 'followup') else q.pool = 'core' end)
      and (q.status = 'approved' or (v_allow and q.status = 'draft'))
  ), picked as (
    select id, status, rn, row_number() over (order by rn, random()) as pos
    from eligible
    where rn <= v_per_dim
  )
  select array_agg(id order by pos), bool_or(status = 'draft')
    into v_ids, v_unreviewed
  from picked where pos <= v_max;

  if v_ids is null or array_length(v_ids, 1) < v_min then
    raise exception 'there are not enough questions for this topic yet' using errcode = '22023';
  end if;
  insert into public.assessments (student_id, topic_id, blueprint, uses_unreviewed, started_by)
  values (p_student, p_topic, v_ids, coalesce(v_unreviewed, false), auth.uid())
  returning id into v_id;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'assessment.started', 'assessments', v_id);
  return v_id;
end $$;

create temp table pilot_topic as
  select t.id from public.topics t join public.chapters c on c.id = t.chapter_id join public.classes cl on cl.id = c.class_id
  where t.title = 'Multiplying two fractions' and t.is_custom = false and cl.level = 7 limit 1;

create temp table pilot_blueprint as
  with b as (
    insert into public.assessment_blueprints (name, topic_id, version, status, total_marks, time_minutes)
    select 'Class 7 Maths: multiplying fractions (cognitive pilot, draft)', id, 1, 'draft', 25, 30 from pilot_topic
    returning id)
  select id from b;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'recall', 1, 'multipart', $p$Fill in the blanks. No options are given.$p$, null, 'draft', 'claude_draft', 'cognitive', 'pure_recall', 2,
         null, null
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$Multiply numerators together and denominators together: 2×1 = 2 and 5×3 = 15.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "In a/b × c/d, the numerator of the product is found by ______ the two numerators.", "marks": 1, "answer": {"type": "text", "accepted": ["multiplying", "multiplication", "the product of", "multiply"]}}, {"id": "b", "text": "The product of 2/5 and 1/3 is ______.", "marks": 1, "answer": {"type": "fraction", "correct": "2/15"}}]$j$::jsonb, $e$Multiply numerators together and denominators together: 2×1 = 2 and 5×3 = 15.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 1, 0, 0, 0, 0, 0, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 1, 'A: Foundation' from pilot_blueprint;
end $pilot$;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'concept_clarity', 2, 'multipart', $p$Riya says: 'Multiplication makes numbers bigger, so 1/2 × 1/4 must be bigger than 1/2.' Answer the three parts.$p$, null, 'draft', 'claude_draft', 'cognitive', 'conceptual_trap', 3,
         null, null
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$Multiplying by a fraction smaller than 1 shrinks the number, so the product 1/8 is less than 1/2.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "Is Riya's reasoning correct?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Yes, because multiplying always makes a number bigger"}, {"id": "B", "text": "No, because multiplying by a fraction less than 1 gives a smaller number"}, {"id": "C", "text": "Yes, because 1/8 has a bigger denominator"}, {"id": "D", "text": "No, because the answer is 1/6"}], "correct": "B"}}, {"id": "b", "text": "Write 1/2 × 1/4 as a single fraction.", "marks": 1, "answer": {"type": "fraction", "correct": "1/8"}}, {"id": "c", "text": "Compare 1/8 with 1/2.", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "1/8 is less than 1/2"}, {"id": "B", "text": "1/8 is equal to 1/2"}, {"id": "C", "text": "1/8 is greater than 1/2"}], "correct": "A"}}]$j$::jsonb, $e$Multiplying by a fraction smaller than 1 shrinks the number, so the product 1/8 is less than 1/2.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 0, 0.8, 0.2, 0, 0, 0, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 2, 'A: Foundation' from pilot_blueprint;
end $pilot$;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'reasoning', 2, 'multipart', $p$Assertion (A): The product of two proper fractions is smaller than each of them. Reason (R): Multiplying by a number less than 1 makes a quantity smaller.$p$, null, 'draft', 'claude_draft', 'cognitive', 'assertion_reasoning', 2,
         null, null
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$Both statements are true and the reason explains the assertion. 3/4 × 2/3 = 6/12 = 1/2, smaller than both.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "Choose the correct option.", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Both A and R are true and R explains A"}, {"id": "B", "text": "Both A and R are true but R does not explain A"}, {"id": "C", "text": "A is true but R is false"}, {"id": "D", "text": "A is false but R is true"}], "correct": "A"}}, {"id": "b", "text": "Check A for 3/4 and 2/3: write their product.", "marks": 1, "answer": {"type": "fraction", "correct": "1/2"}}]$j$::jsonb, $e$Both statements are true and the reason explains the assertion. 3/4 × 2/3 = 6/12 = 1/2, smaller than both.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 0, 0.3, 0.7, 0, 0, 0, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 3, 'A: Foundation' from pilot_blueprint;
end $pilot$;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'comprehension', 2, 'multipart', $p$A recipe needs 3/4 cup of milk for one batch. Meera has 5 cups of milk and 12 eggs. She wants to make 2/3 of a batch. Do not solve it. Answer the two parts.$p$, null, 'draft', 'claude_draft', 'cognitive', 'noise_filtering', 2,
         null, null
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$Only 3/4 cup and 2/3 of a batch matter. The milk needed is 2/3 of 3/4, so we multiply.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "Which given numbers are not needed to find the milk required?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "3/4 and 2/3"}, {"id": "B", "text": "5 cups and 12 eggs"}, {"id": "C", "text": "Only 12 eggs"}, {"id": "D", "text": "Only 5 cups"}], "correct": "B"}}, {"id": "b", "text": "Which operation finds the milk required?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Add 3/4 and 2/3"}, {"id": "B", "text": "Multiply 3/4 by 2/3"}, {"id": "C", "text": "Divide 3/4 by 2/3"}, {"id": "D", "text": "Subtract 2/3 from 3/4"}], "correct": "B"}}]$j$::jsonb, $e$Only 3/4 cup and 2/3 of a batch matter. The milk needed is 2/3 of 3/4, so we multiply.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 0, 0, 0, 0.2, 0.8, 0, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 4, 'B: Reading and reasoning' from pilot_blueprint;
end $pilot$;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'reasoning', 2, 'multipart', $p$Let x = 2/3 × 3/5 and y = 2/3 × 4/5. Answer without calculating the products.$p$, null, 'draft', 'claude_draft', 'cognitive', 'assertion_reasoning', 3,
         null, null
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$With the same first factor, the larger second factor gives the larger product. Multiplying by 1 changes nothing.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "Which is larger?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "x"}, {"id": "B", "text": "y"}, {"id": "C", "text": "They are equal"}], "correct": "B"}}, {"id": "b", "text": "Why?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Both multiply 2/3, and 4/5 is larger than 3/5"}, {"id": "B", "text": "Because 4 is an even number"}, {"id": "C", "text": "Because y has more digits"}], "correct": "A"}}, {"id": "c", "text": "What is 2/3 × 1 compared with 2/3?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Smaller"}, {"id": "B", "text": "Equal"}, {"id": "C", "text": "Larger"}], "correct": "B"}}]$j$::jsonb, $e$With the same first factor, the larger second factor gives the larger product. Multiplying by 1 changes nothing.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 0, 0.2, 0.6, 0.2, 0, 0, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 5, 'B: Reading and reasoning' from pilot_blueprint;
end $pilot$;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'comprehension', 1, 'multipart', $p$A plot is divided so that 3/4 of it is a garden. 1/3 of the garden has roses. Answer the two parts.$p$, null, 'draft', 'claude_draft', 'cognitive', 'case_transfer', 2,
         null, null
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$'Of' means multiply, and the garden (3/4 of the plot) is the whole we take 1/3 of.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "In '1/3 of the garden', what does 'of' mean?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Add"}, {"id": "B", "text": "Subtract"}, {"id": "C", "text": "Multiply"}, {"id": "D", "text": "Divide"}], "correct": "C"}}, {"id": "b", "text": "Which fraction is the whole that we take 1/3 of?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "1/3"}, {"id": "B", "text": "3/4"}, {"id": "C", "text": "The whole plot"}, {"id": "D", "text": "1/4"}], "correct": "B"}}]$j$::jsonb, $e$'Of' means multiply, and the garden (3/4 of the plot) is the whole we take 1/3 of.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 0.3, 0, 0, 0.2, 0.5, 0, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 6, 'B: Reading and reasoning' from pilot_blueprint;
end $pilot$;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'concept_clarity', 2, 'multipart', $p$A student thinks 1/2 of 1/2 should be 1. Answer the two parts.$p$, null, 'draft', 'claude_draft', 'cognitive', 'conceptual_trap', 2,
         null, null
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$Halving a half gives a quarter. In the same way 1/3 of 1/2 = 1/3 × 1/2 = 1/6.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "Which explanation shows why 1/2 of 1/2 is 1/4?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Half of a half leaves one quarter of the whole"}, {"id": "B", "text": "Two halves make one whole"}, {"id": "C", "text": "Halves are bigger than quarters"}, {"id": "D", "text": "You add the denominators"}], "correct": "A"}}, {"id": "b", "text": "What is 1/3 of 1/2?", "marks": 1, "answer": {"type": "fraction", "correct": "1/6"}}]$j$::jsonb, $e$Halving a half gives a quarter. In the same way 1/3 of 1/2 = 1/3 × 1/2 = 1/6.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 0, 0.7, 0.3, 0, 0, 0, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 7, 'B: Reading and reasoning' from pilot_blueprint;
end $pilot$;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'application', 2, 'multipart', $p$A ribbon is 5/6 m long. Anil uses 3/5 of it for a gift. Answer the two parts.$p$, null, 'draft', 'claude_draft', 'cognitive', 'case_transfer', 3,
         null, null
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$Length used = 5/6 × 3/5 = 15/30 = 1/2 m.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "Which expression gives the length used?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "5/6 + 3/5"}, {"id": "B", "text": "5/6 × 3/5"}, {"id": "C", "text": "5/6 − 3/5"}, {"id": "D", "text": "5/6 ÷ 3/5"}], "correct": "B"}}, {"id": "b", "text": "How many metres of ribbon did Anil use?", "marks": 2, "answer": {"type": "fraction", "correct": "1/2"}}]$j$::jsonb, $e$Length used = 5/6 × 3/5 = 15/30 = 1/2 m.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 0.2, 0, 0, 0.5, 0.3, 0, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 8, 'B: Reading and reasoning' from pilot_blueprint;
end $pilot$;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'application', 2, 'multipart', $p$Sita reads 2/5 of a book on Monday. On Tuesday she reads 3/4 of the pages that were left. Answer the three parts in order.$p$, null, 'draft', 'claude_draft', 'cognitive', 'scaffolded_multistep', 3,
         'scaffolded', 'mul_pair_1'
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$Left after Monday: 1 − 2/5 = 3/5. Tuesday: 3/4 × 3/5 = 9/20. Total: 2/5 + 9/20 = 8/20 + 9/20 = 17/20.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "What fraction of the book was left after Monday?", "marks": 1, "answer": {"type": "fraction", "correct": "3/5"}}, {"id": "b", "text": "What fraction of the whole book did she read on Tuesday?", "marks": 1, "answer": {"type": "fraction", "correct": "9/20"}}, {"id": "c", "text": "What fraction of the whole book did she read in the two days?", "marks": 1, "answer": {"type": "fraction", "correct": "17/20"}}]$j$::jsonb, $e$Left after Monday: 1 − 2/5 = 3/5. Tuesday: 3/4 × 3/5 = 9/20. Total: 2/5 + 9/20 = 8/20 + 9/20 = 17/20.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 0, 0, 0, 0.6, 0.1, 0.3, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 9, 'C: Scaffolding contrast' from pilot_blueprint;
end $pilot$;

do $pilot$
declare v_q uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
  select id, 'independent_execution', 2, 'multipart', $p$Ravi spends 1/3 of his savings on a book. He then spends 2/5 of what is left on a pen. What fraction of his savings is still left? Give only your final answer.$p$, null, 'draft', 'claude_draft', 'cognitive', 'unscaffolded_synthesis', 3,
         'unscaffolded', 'mul_pair_1'
  from pilot_topic returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, $e$After the book: 2/3 is left. The pen costs 2/5 × 2/3 = 4/15. Left: 2/3 − 4/15 = 10/15 − 4/15 = 6/15 = 2/5.$e$);
  insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, $j$[{"id": "a", "text": "Fraction of his savings still left.", "marks": 3, "answer": {"type": "fraction", "correct": "2/5", "partial_credit": {"4/15": 1, "2/3": 1}}}]$j$::jsonb, $e$After the book: 2/3 is left. The pen costs 2/5 × 2/3 = 4/15. Left: 2/3 − 4/15 = 10/15 − 4/15 = 6/15 = 2/5.$e$);
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
  values (v_q, 1, 0, 0.2, 0, 0.2, 0, 0.6, 'Vector from the blueprint archetype table and sample test');
  insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
  insert into public.assessment_question_mappings (blueprint_id, question_id, position, section)
  select id, v_q, 10, 'C: Scaffolding contrast' from pilot_blueprint;
end $pilot$;

drop table pilot_blueprint;
drop table pilot_topic;
