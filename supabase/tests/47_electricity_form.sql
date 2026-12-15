-- Science pilot form for Class 7 Electricity: same shape as the Maths form.
\set ON_ERROR_STOP 1
select id as bp from public.assessment_blueprints where name like 'Class 7 Science: electric circuits%Form A%' \gset
select set_config('app.bp', :'bp', false);
do $$
declare
  v_n int; v_marks numeric; v_bad int; v_mismatch int; v_retired int;
begin
  select count(*), sum(q.max_marks) into v_n, v_marks
    from public.assessment_question_mappings m join public.questions q on q.id = m.question_id where m.blueprint_id = current_setting('app.bp')::uuid;
  if v_n <> 10 or v_marks <> 25 then raise exception 'form should be 10 questions and 25 marks, got % and %', v_n, v_marks; end if;
  -- every question's step marks add up to its marks, and its weight vector adds up to 1
  select count(*) into v_bad from public.assessment_question_mappings m
    join public.questions q on q.id = m.question_id
    join public.scoring_rubrics r on r.question_id = q.id
    join public.question_weight_vectors w on w.question_id = q.id
   where m.blueprint_id = current_setting('app.bp')::uuid
     and ((select sum((s->>'marks')::numeric) from jsonb_array_elements(r.steps) s) <> q.max_marks
          or abs(w.w1+w.w2+w.w3+w.w4+w.w5+w.w6 - 1) > 0.001);
  if v_bad <> 0 then raise exception '% questions have bad marks or vectors', v_bad; end if;
  -- every mcq answer key is one of its options
  select count(*) into v_mismatch from public.assessment_question_mappings m
    join public.scoring_rubrics r on r.question_id = m.question_id, jsonb_array_elements(r.steps) s
   where m.blueprint_id = current_setting('app.bp')::uuid and s->'answer'->>'type' = 'mcq'
     and not exists (select 1 from jsonb_array_elements(s->'answer'->'options') o where o->>'id' = s->'answer'->>'correct');
  if v_mismatch <> 0 then raise exception '% mcq keys are not among their options', v_mismatch; end if;
  -- the old single-skill prototype questions are retired
  select count(*) into v_retired from public.questions q join public.topics t on t.id = q.topic_id
   where t.title = 'Electric circuits and their components' and q.pool = 'core' and q.status <> 'retired';
  if v_retired <> 0 then raise exception 'old prototype questions are still active'; end if;
end $$;
select 'ok: electricity form shape' as result;
