-- Cognitive framework Phase 8: the draft Class 7 pilot form.
\set ON_ERROR_STOP 1
select id as bp from public.assessment_blueprints where name like 'Class 7 Maths: multiplying fractions%Form A%' \gset

select t.ok((select total_marks = 25 and status = 'draft' from public.assessment_blueprints where id = :'bp'), 'blueprint of 25 marks, still a draft');
select t.ok((select count(*) = 10 from public.assessment_question_mappings where blueprint_id = :'bp'), 'ten questions mapped');
select t.ok((select sum(q.max_marks) = 25 from public.assessment_question_mappings m join public.questions q on q.id = m.question_id where m.blueprint_id = :'bp'), 'question marks total 25');
select t.ok((select bool_and(s.total = q.max_marks) from public.assessment_question_mappings m join public.questions q on q.id = m.question_id
              join (select question_id, sum((e->>'marks')::numeric) total from public.scoring_rubrics, jsonb_array_elements(steps) e group by question_id) s on s.question_id = q.id
              where m.blueprint_id = :'bp'), 'rubric step marks add up to each question''s marks');
select t.ok((select bool_and(q.status = 'draft' and q.authored_by = 'claude_draft' and q.pool = 'cognitive') from public.assessment_question_mappings m join public.questions q on q.id = m.question_id where m.blueprint_id = :'bp'), 'all drafts in the cognitive pool');
select t.ok((select count(*) = 1 and min(q.pair_key) = max(q.pair_key) from public.assessment_question_mappings m join public.questions q on q.id = m.question_id
              where m.blueprint_id = :'bp' and q.scaffold_role = 'scaffolded')
        and (select count(*) = 1 from public.assessment_question_mappings m join public.questions q on q.id = m.question_id
              where m.blueprint_id = :'bp' and q.scaffold_role = 'unscaffolded'), 'one scaffolded and one unscaffolded partner');
select t.ok((select bool_and(abs(w1 + w2 + w3 + w4 + w5 + w6 - 1) < 0.0001) from public.question_weight_vectors_current v join public.assessment_question_mappings m on m.question_id = v.question_id where m.blueprint_id = :'bp'), 'vectors total 1');

-- Full marks through the real engine: every parameter scored, with the exposure the blueprint's vectors imply.
create temp table fullmarks as
  select public.cog_compute(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('question_id', q.id, 'marks', q.max_marks, 'max_marks', q.max_marks,
    'vector', jsonb_build_array(v.w1, v.w2, v.w3, v.w4, v.w5, v.w6), 'scaffold_role', q.scaffold_role)) order by m.position)) as r
  from public.assessment_question_mappings m join public.questions q on q.id = m.question_id
  join public.question_weight_vectors_current v on v.question_id = q.id where m.blueprint_id = :'bp';
select t.ok((select bool_and(value->>'status' = 'scored' and (value->>'final')::numeric = 100) from fullmarks, jsonb_each(r->'parameters')), 'every parameter has enough evidence at full marks');
select t.ok((select (r->'parameters'->'P1'->>'exposure')::numeric = 3.2 and (r->'parameters'->'P2'->>'exposure')::numeric = 5.6
         and (r->'parameters'->'P3'->>'exposure')::numeric = 4.4 and (r->'parameters'->'P4'->>'exposure')::numeric = 5.3
         and (r->'parameters'->'P5'->>'exposure')::numeric = 3.8 and (r->'parameters'->'P6'->>'exposure')::numeric = 2.7 from fullmarks), 'exposure per parameter');
select t.ok((select (r->'independence'->>'gap')::numeric = 0 from fullmarks), 'no independence gap at full marks');

-- The guided/unguided pair behaves as the blueprint describes.
create temp table pair as
  select public.cog_compute(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('question_id', q.id,
    'marks', case when q.scaffold_role = 'unscaffolded' then 0 else q.max_marks end, 'max_marks', q.max_marks,
    'vector', jsonb_build_array(v.w1, v.w2, v.w3, v.w4, v.w5, v.w6), 'scaffold_role', q.scaffold_role)) order by m.position)) as r
  from public.assessment_question_mappings m join public.questions q on q.id = m.question_id
  join public.question_weight_vectors_current v on v.question_id = q.id where m.blueprint_id = :'bp';
select t.ok((select (r->'independence'->>'penalty_applied')::boolean and (r->'parameters'->'P6'->>'final')::numeric < (r->'parameters'->'P6'->>'raw')::numeric from pair), 'guided 3/3 with unguided 0/3 triggers the P6 adjustment');

-- Old assessments never touch the cognitive pool, including repeats.
select t.ok(not exists (select 1 from public.assessments a join public.questions q on q.id = any (a.blueprint) where q.pool = 'cognitive'), 'no existing assessment uses a cognitive-pool question');

-- Still needs review.
select t.ok((select 'expert_review' = any(public.question_framework_gaps(q.id)) and 'learning_outcome' = any(public.question_framework_gaps(q.id))
             from public.assessment_question_mappings m join public.questions q on q.id = m.question_id where m.blueprint_id = :'bp' and m.position = 1), 'gaps still listed: expert review and learning outcome');

-- Closed to families.
select id as pa from auth.users where email = 'ap@test' \gset
select set_config('request.jwt.claim.sub', :'pa', false);
set role authenticated;
select t.ok((select count(*) = 0 from public.scoring_rubrics) and (select count(*) = 0 from public.assessment_blueprints), 'parents cannot read rubrics or blueprints');
reset role;
