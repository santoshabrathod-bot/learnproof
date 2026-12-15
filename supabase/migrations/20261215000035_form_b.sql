-- M8: a second form (Form B) for the pilot topic, so a reassessment uses different questions.
-- Every position copies Form A's archetype, marks and weight vector, so the two forms measure the same things.
-- The questions are Claude drafts and need subject-expert review. Form A is renamed so the forms can be told apart.

update public.assessment_blueprints set name = 'Class 7 Maths: multiplying fractions (cognitive pilot, Form A, draft)'
  where name = 'Class 7 Maths: multiplying fractions (cognitive pilot, draft)';

do $formb$
declare
  v_a uuid; v_b uuid; v_topic uuid; d jsonb; i int := 0; v_qa public.questions; v_q uuid; v_section text;
  v_data jsonb := $data$[{"prompt": "Fill in the blanks. No options are given.", "explanation": "Multiply the numerators together and the denominators together: 3×1 = 3 and 4×5 = 20.", "steps": [{"id": "a", "text": "In a/b × c/d, the denominator of the product is found by ______ the two denominators.", "marks": 1, "answer": {"type": "text", "accepted": ["multiplying", "multiplication", "the product of", "multiply"]}}, {"id": "b", "text": "The product of 3/4 and 1/5 is ______.", "marks": 1, "answer": {"type": "fraction", "correct": "3/20"}}]}, {"prompt": "Arjun says: 'Multiplication always makes a number bigger, so 1/3 × 1/5 must be bigger than 1/3.' Answer the three parts.", "explanation": "Multiplying by a fraction smaller than 1 shrinks the number, so the product 1/15 is less than 1/3.", "steps": [{"id": "a", "text": "Is Arjun's reasoning correct?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Yes, because multiplying always makes a number bigger"}, {"id": "B", "text": "No, because multiplying by a fraction less than 1 gives a smaller number"}, {"id": "C", "text": "Yes, because 1/15 has a bigger denominator"}, {"id": "D", "text": "No, because the answer is 1/8"}], "correct": "B"}}, {"id": "b", "text": "What is 1/3 × 1/5?", "marks": 1, "answer": {"type": "fraction", "correct": "1/15"}}, {"id": "c", "text": "How does the product compare with 1/3?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "1/15 is less than 1/3"}, {"id": "B", "text": "1/15 is equal to 1/3"}, {"id": "C", "text": "1/15 is greater than 1/3"}], "correct": "A"}}]}, {"prompt": "Assertion (A): 2/3 × 3/4 is smaller than 3/4. Reason (R): Taking a part of a quantity gives less than the whole quantity.", "explanation": "Both statements are true and the reason explains the assertion. 2/3 × 3/4 = 6/12 = 1/2, smaller than 3/4.", "steps": [{"id": "a", "text": "Choose the correct option.", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Both A and R are true and R explains A"}, {"id": "B", "text": "Both A and R are true but R does not explain A"}, {"id": "C", "text": "A is true but R is false"}, {"id": "D", "text": "A is false but R is true"}], "correct": "A"}}, {"id": "b", "text": "Work out 2/3 × 3/4.", "marks": 1, "answer": {"type": "fraction", "correct": "1/2"}}]}, {"prompt": "A jug holds 5/6 litre of juice. A shop needs 3/5 of a jug for each order. The shop has 8 oranges and 4 straws. Do not solve it. Answer the two parts.", "explanation": "Only 5/6 litre and 3/5 of a jug matter. The juice for one order is 3/5 of 5/6, so we multiply.", "steps": [{"id": "a", "text": "Which given numbers are not needed to find the juice for one order?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "5/6 and 3/5"}, {"id": "B", "text": "8 oranges and 4 straws"}, {"id": "C", "text": "Only 4 straws"}, {"id": "D", "text": "Only 8 oranges"}], "correct": "B"}}, {"id": "b", "text": "Which operation finds the juice needed for one order?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Add 5/6 and 3/5"}, {"id": "B", "text": "Multiply 5/6 by 3/5"}, {"id": "C", "text": "Divide 5/6 by 3/5"}, {"id": "D", "text": "Subtract 3/5 from 5/6"}], "correct": "B"}}]}, {"prompt": "Let p = 3/4 × 2/5 and q = 3/4 × 3/5. Answer without calculating the products.", "explanation": "With the same first factor, the larger second factor gives the larger product. Multiplying by 1 changes nothing.", "steps": [{"id": "a", "text": "Which is larger?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "p"}, {"id": "B", "text": "q"}, {"id": "C", "text": "They are equal"}], "correct": "B"}}, {"id": "b", "text": "Why?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Both multiply 3/4, and 3/5 is larger than 2/5"}, {"id": "B", "text": "Because 3 is an odd number"}, {"id": "C", "text": "Because q has more digits"}], "correct": "A"}}, {"id": "c", "text": "Multiplying 4/5 by 1 makes the result:", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Smaller"}, {"id": "B", "text": "Equal"}, {"id": "C", "text": "Larger"}], "correct": "B"}}]}, {"prompt": "A field is divided so that 2/3 of it is a vegetable patch. 3/4 of the vegetable patch has tomatoes. Answer the two parts.", "explanation": "'Of' means multiply, and the vegetable patch (2/3 of the field) is the whole we take 3/4 of.", "steps": [{"id": "a", "text": "In '3/4 of the vegetable patch', what does 'of' mean?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "Add"}, {"id": "B", "text": "Subtract"}, {"id": "C", "text": "Multiply"}, {"id": "D", "text": "Divide"}], "correct": "C"}}, {"id": "b", "text": "Which fraction is the whole that we take 3/4 of?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "3/4"}, {"id": "B", "text": "2/3"}, {"id": "C", "text": "The whole field"}, {"id": "D", "text": "1/3"}], "correct": "B"}}]}, {"prompt": "A student thinks 1/3 of 1/3 should be 1/3. Answer the two parts.", "explanation": "A third of a third is one ninth. In the same way 1/4 of 1/2 = 1/4 × 1/2 = 1/8.", "steps": [{"id": "a", "text": "Which explanation shows why 1/3 of 1/3 is 1/9?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "A third of a third leaves one ninth of the whole"}, {"id": "B", "text": "Three thirds make one whole"}, {"id": "C", "text": "Thirds are bigger than ninths"}, {"id": "D", "text": "You add the denominators"}], "correct": "A"}}, {"id": "b", "text": "Using the same idea, what is 1/4 of 1/2?", "marks": 1, "answer": {"type": "fraction", "correct": "1/8"}}]}, {"prompt": "A rope is 3/8 m long. Dev cuts off 2/3 of it for a swing. Answer the two parts.", "explanation": "Length cut off = 3/8 × 2/3 = 6/24 = 1/4 m.", "steps": [{"id": "a", "text": "Which expression gives the length cut off?", "marks": 1, "answer": {"type": "mcq", "options": [{"id": "A", "text": "3/8 + 2/3"}, {"id": "B", "text": "3/8 × 2/3"}, {"id": "C", "text": "3/8 − 2/3"}, {"id": "D", "text": "3/8 ÷ 2/3"}], "correct": "B"}}, {"id": "b", "text": "How many metres of rope are cut off?", "marks": 2, "answer": {"type": "fraction", "correct": "1/4"}}]}, {"prompt": "Tara reads 1/5 of a book on Monday. On Tuesday she reads 3/8 of the pages that were left. Answer the three parts in order.", "explanation": "Left after Monday: 1 − 1/5 = 4/5. Tuesday: 3/8 × 4/5 = 12/40 = 3/10. Total: 1/5 + 3/10 = 2/10 + 3/10 = 1/2.", "steps": [{"id": "a", "text": "What fraction of the book was left after Monday?", "marks": 1, "answer": {"type": "fraction", "correct": "4/5"}}, {"id": "b", "text": "What fraction of the whole book did she read on Tuesday?", "marks": 1, "answer": {"type": "fraction", "correct": "3/10"}}, {"id": "c", "text": "What fraction of the whole book did she read in the two days?", "marks": 1, "answer": {"type": "fraction", "correct": "1/2"}}]}, {"prompt": "Meena spends 1/4 of her savings on a bag. She then spends 3/5 of what is left on a book. What fraction of her savings is still left? Give only your final answer.", "explanation": "After the bag: 3/4 is left. The book costs 3/5 × 3/4 = 9/20. Left: 3/4 − 9/20 = 15/20 − 9/20 = 6/20 = 3/10.", "steps": [{"id": "a", "text": "Fraction of her savings still left.", "marks": 3, "answer": {"type": "fraction", "correct": "3/10", "partial_credit": {"9/20": 1, "3/4": 1}}}]}]$data$::jsonb;
begin
  select id, topic_id into v_a, v_topic from public.assessment_blueprints where name like '%cognitive pilot, Form A, draft%';
  if v_a is null then return; end if;
  insert into public.assessment_blueprints (name, topic_id, version, status, total_marks, time_minutes)
  values ('Class 7 Maths: multiplying fractions (cognitive pilot, Form B, draft)', v_topic, 1, 'draft', 25, 30) returning id into v_b;
  for d in select x from jsonb_array_elements(v_data) x loop
    i := i + 1;
    select q.* into v_qa from public.questions q join public.assessment_question_mappings m on m.question_id = q.id
      where m.blueprint_id = v_a and m.position = i;
    select m.section into v_section from public.assessment_question_mappings m where m.blueprint_id = v_a and m.position = i;
    insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, status, authored_by, pool, archetype_code, max_marks, scaffold_role, pair_key)
    values (v_qa.topic_id, v_qa.dimension, v_qa.difficulty, 'multipart', d->>'prompt', null, 'draft', 'claude_draft', 'cognitive', v_qa.archetype_code, v_qa.max_marks,
            v_qa.scaffold_role, case when v_qa.pair_key is null then null else 'mul_pair_2' end) returning id into v_q;
    insert into public.question_keys (question_id, correct, wrong_answers, explanation) values (v_q, 'see rubric', '{}'::jsonb, d->>'explanation');
    insert into public.scoring_rubrics (question_id, version, steps, expected_solution) values (v_q, 1, d->'steps', d->>'explanation');
    insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6, note)
      select v_q, 1, w1, w2, w3, w4, w5, w6, 'Copied from Form A position ' || i from public.question_weight_vectors where question_id = v_qa.id and version = 1;
    insert into public.assessment_review_status (question_id, status, note) values (v_q, 'draft', 'Claude draft; needs subject-expert review');
    insert into public.assessment_question_mappings (blueprint_id, question_id, position, section) values (v_b, v_q, i, v_section);
  end loop;
end $formb$;

-- Start picks the form this student has seen least, so a reassessment gets fresh questions.
create or replace function public.cog_start(p_student uuid, p_topic uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_bp public.assessment_blueprints;
  v_allow boolean := coalesce((public.config_value('assessment.allow_unreviewed_questions'))::boolean, false);
  v_ids uuid[];
  v_id uuid;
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
    where student_id = p_student and topic_id = p_topic and kind = 'cognitive' and status = 'in_progress';
  if v_id is not null then return v_id; end if;
  select bp.* into v_bp from public.assessment_blueprints bp
    where bp.topic_id = p_topic and (bp.status = 'active' or (bp.status = 'draft' and v_allow))
    order by (bp.status = 'active') desc,
      (select count(*) from public.assessment_question_mappings m
        where m.blueprint_id = bp.id and m.question_id in (
          select unnest(x.blueprint) from public.assessments x
          where x.student_id = p_student and x.kind = 'cognitive' and x.status = 'completed')) asc,
      bp.version desc, bp.name asc
    limit 1;
  if not found then raise exception 'not enough questions for this topic yet' using errcode = '22023'; end if;
  select array_agg(m.question_id order by m.position) into v_ids
    from public.assessment_question_mappings m where m.blueprint_id = v_bp.id;
  insert into public.assessments (student_id, topic_id, blueprint, uses_unreviewed, started_by, kind)
  values (p_student, p_topic, v_ids, v_bp.status <> 'active', auth.uid(), 'cognitive')
  returning id into v_id;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'assessment.started', 'assessments', v_id);
  return v_id;
end $$;

-- After a repeat check, compares it with the previous framework result for the same topic. The comparison
-- itself decides whether the two are comparable; this only finds the pair.
create function public.cog_compare_latest(p_result uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r public.assessment_results; v_prev uuid;
begin
  select * into r from public.assessment_results where id = p_result;
  if not found or not public.can_act_for_student(r.student_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  select id into v_prev from public.assessment_results
    where student_id = r.student_id and topic_id = r.topic_id and scoring_version = r.scoring_version and created_at < r.created_at
    order by created_at desc limit 1;
  if v_prev is null then return null; end if;
  return public.cog_compare(v_prev, p_result);
end $$;
revoke execute on function public.cog_compare_latest(uuid) from public, anon;
grant execute on function public.cog_compare_latest(uuid) to authenticated;
