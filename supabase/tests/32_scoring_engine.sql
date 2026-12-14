-- Cognitive framework Phase 3: golden tests for the scoring engine.
\set ON_ERROR_STOP 1

-- The blueprint's sample test (Class 10 Electricity): marks and weight vectors per question.
create temp table sample (q text, m numeric, v jsonb, role text);
insert into sample values
  ('Q1', 2, '[1,0,0,0,0,0]', null), ('Q2', 3, '[0,0.8,0.2,0,0,0]', null), ('Q3', 2, '[0,0.3,0.7,0,0,0]', null),
  ('Q4', 2, '[0,0,0,0.2,0.8,0]', null), ('Q5', 3, '[0,0.2,0.6,0.2,0,0]', null), ('Q6', 2, '[0.3,0,0,0.2,0.5,0]', null),
  ('Q7', 2, '[0,0.7,0.3,0,0,0]', null), ('Q8', 3, '[0.2,0,0,0.5,0.3,0]', null),
  ('Q9', 3, '[0,0,0,0.6,0.1,0.3]', 'scaffolded'), ('Q10', 3, '[0,0.2,0,0.2,0,0.6]', 'unscaffolded');

create function pg_temp.items(p_scores jsonb) returns jsonb language sql as $$
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('question_id', q, 'marks', coalesce((p_scores->>q)::numeric, m),
         'max_marks', m, 'vector', v, 'scaffold_role', role))) from sample
$$;

-- A. Full marks everywhere: every parameter 100, both indices 100, no penalty.
create temp table a as select public.cog_compute(pg_temp.items('{}')) as r;
select t.ok((select bool_and((value->>'final')::numeric = 100) from a, jsonb_each(r->'parameters')), 'full marks give 100 on every parameter');
select t.ok((select (r->'indices'->'foundation'->>'value')::numeric = 100 and (r->'indices'->'competency'->>'value')::numeric = 100 from a), 'full marks give 100 on both indices');
select t.ok((select (r->'independence'->>'penalty_applied')::boolean = false from a), 'no penalty at full marks');
-- Exposure computed from the vectors (the blueprint's printed table differs; the vectors rule).
select t.ok((select (r->'parameters'->'P1'->>'exposure')::numeric = 3.2 and (r->'parameters'->'P2'->>'exposure')::numeric = 5.6
         and (r->'parameters'->'P3'->>'exposure')::numeric = 4.4 and (r->'parameters'->'P4'->>'exposure')::numeric = 5.3
         and (r->'parameters'->'P5'->>'exposure')::numeric = 3.8 and (r->'parameters'->'P6'->>'exposure')::numeric = 2.7 from a), 'exposure totals from vectors');

-- B. Guided 3/3 on Q9, unguided 0/3 on Q10: raw P6 33.33, gap 100, penalty 0.4*(100-25)=30, final 3.33.
create temp table b as select public.cog_compute(pg_temp.items('{"Q10":0}')) as r;
select t.ok((select (r->'parameters'->'P6'->>'raw')::numeric = 33.33 from b), 'P6 raw before adjustment');
select t.ok((select (r->'independence'->>'gap')::numeric = 100 and (r->'independence'->>'penalty_points')::numeric = 30 from b), 'independence gap and penalty points');
select t.ok((select (r->'parameters'->'P6'->>'final')::numeric = 3.33 and (r->'parameters'->'P6'->>'adjusted')::numeric = 3.33
         and (r->'parameters'->'P6'->>'band') = 'priority_focus' from b), 'P6 final after adjustment, raw kept separately');

-- C. Partial credit: Q1 1 of 2 and Q8 0 of 3 only. P1 = 1 / (2 + 0.6) = 38.46, exposure 2.6 is enough.
create temp table c as select public.cog_compute('[
  {"question_id":"Q1","marks":1,"max_marks":2,"vector":[1,0,0,0,0,0]},
  {"question_id":"Q8","marks":0,"max_marks":3,"vector":[0.2,0,0,0.5,0.3,0]}]') as r;
select t.ok((select (r->'parameters'->'P1'->>'final')::numeric = 38.46 and r->'parameters'->'P1'->>'band' = 'priority_focus' from c), 'partial credit weighted by marks');
select t.ok((select r->'parameters'->'P2'->>'status' = 'insufficient' and r->'parameters'->'P2'->'final' = 'null'::jsonb
         and r->'parameters'->'P2'->>'band' is null from c), 'no evidence gives no score or band');
select t.ok((select r->'parameters'->'P4'->>'status' = 'insufficient' from c), 'exposure 1.5 is below 2.5 so P4 is insufficient');
select t.ok((select r->'indices'->'foundation'->>'status' = 'unavailable' and r->'indices'->'foundation'->'missing' = '["P2"]'::jsonb
         and r->'indices'->'foundation'->'value' = 'null'::jsonb from c), 'index unavailable, never zero-filled');

-- D. Bands at the edges, using one pure item per parameter worth 5 marks.
create function pg_temp.pure(p_k int, p_marks numeric) returns jsonb language sql as $$
  select jsonb_build_object('question_id', 'X' || p_k, 'marks', p_marks, 'max_marks', 5,
    'vector', (select jsonb_agg(case when g = p_k then 1 else 0 end order by g) from generate_series(1, 6) g)) $$;
create temp table d as select public.cog_compute(jsonb_build_array(
  pg_temp.pure(1, 4), pg_temp.pure(2, 3), pg_temp.pure(3, 2), pg_temp.pure(4, 1), pg_temp.pure(5, 5), pg_temp.pure(6, 0))) as r;
select t.ok((select r->'parameters'->'P1'->>'band' = 'mastered' and r->'parameters'->'P2'->>'band' = 'developing'
         and r->'parameters'->'P3'->>'band' = 'emerging' and r->'parameters'->'P4'->>'band' = 'priority_focus' from d), 'band boundaries 80, 60, 40, 20');
-- Foundation = .45*80 + .55*60 = 69. Competency = .25*40 + .30*20 + .20*100 + .25*0 = 36.
select t.ok((select (r->'indices'->'foundation'->>'value')::numeric = 69.0 and (r->'indices'->'competency'->>'value')::numeric = 36.0 from d), 'index formulas');
select t.ok((select r->'independence'->'gap' = 'null'::jsonb and (r->'independence'->>'penalty_applied')::boolean = false from d), 'no pair, no adjustment');

-- E. A gap of exactly 25 triggers no penalty.
create temp table e as select public.cog_compute('[
  {"question_id":"S","marks":4,"max_marks":4,"vector":[0,0,0,0,0,1],"scaffold_role":"scaffolded"},
  {"question_id":"U","marks":3,"max_marks":4,"vector":[0,0,0,0,0,1],"scaffold_role":"unscaffolded"}]') as r;
select t.ok((select (r->'independence'->>'gap')::numeric = 25 and (r->'independence'->>'penalty_applied')::boolean = false
         and (r->'parameters'->'P6'->>'final')::numeric = 87.5 from e), 'gap of 25 is not penalised');

-- F. Bad input is refused.
do $$ begin
  begin perform public.cog_compute('[{"question_id":"B","marks":1,"max_marks":2,"vector":[0.5,0.2,0,0,0,0]}]'); raise exception 'accepted'; exception when others then if sqlerrm = 'accepted' then raise; end if; end;
  begin perform public.cog_compute('[{"question_id":"B","marks":3,"max_marks":2,"vector":[1,0,0,0,0,0]}]'); raise exception 'accepted'; exception when others then if sqlerrm = 'accepted' then raise; end if; end;
  begin perform public.cog_compute('[]'); raise exception 'accepted'; exception when others then if sqlerrm = 'accepted' then raise; end if; end;
end $$;
select t.ok(true, 'invalid vectors, marks and empty input are refused');

-- G. Reproducible: same input, same output.
select t.ok(public.cog_compute(pg_temp.items('{"Q3":1,"Q10":2}')) = public.cog_compute(pg_temp.items('{"Q3":1,"Q10":2}')), 'deterministic');

-- H. Users cannot call the engine directly.
insert into auth.users (email, raw_user_meta_data) values ('eng@test', '{"role":"parent","full_name":"Eng Parent","adult_attested":"true"}');
select id as eng from auth.users where email = 'eng@test' \gset
select set_config('request.jwt.claim.sub', :'eng', false);
set role authenticated;
do $$ begin
  begin perform public.cog_compute('[{"question_id":"B","marks":1,"max_marks":2,"vector":[1,0,0,0,0,0]}]'); raise exception 'callable'; exception when insufficient_privilege then null; end;
end $$;
select t.ok(true, 'engine is not callable by users');
select t.ok((select count(*) = 0 from public.parameter_scores), 'parent sees no stored scores');
reset role;
