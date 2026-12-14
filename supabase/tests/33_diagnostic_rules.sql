-- Cognitive framework Phase 4: each rule fires exactly when its conditions hold.
\set ON_ERROR_STOP 1

-- Builds an engine-shaped output from "P1=40,P2=40,..." ; a parameter named as "P4=x" is insufficient.
create function pg_temp.out(p_scores text) returns jsonb language sql as $$
  select jsonb_build_object('parameters', jsonb_object_agg(split_part(kv, '=', 1),
    case when split_part(kv, '=', 2) = 'x' then jsonb_build_object('status', 'insufficient', 'final', null)
         else jsonb_build_object('status', 'scored', 'final', split_part(kv, '=', 2)::numeric) end))
  from unnest(string_to_array(p_scores, ',')) kv
$$;
create function pg_temp.fired(p_scores text) returns text language sql as $$
  select coalesce(string_agg(f->>'rule_code', ',' order by f->>'rule_code'), '')
  from jsonb_array_elements(public.cog_diagnose(pg_temp.out(p_scores))) f
$$;

select t.ok((select count(*) = 7 from public.diagnostic_rules), 'seven rules seeded');
select t.ok(pg_temp.fired('P1=40,P2=40,P3=60,P4=60,P5=60,P6=60') = 'R1', 'R1 foundation priority');
select t.ok(pg_temp.fired('P1=45,P2=40,P3=60,P4=60,P5=60,P6=60') = '', 'R1 needs P1 below 45');
select t.ok(pg_temp.fired('P1=80,P2=50,P3=60,P4=60,P5=60,P6=60') = 'R2', 'R2 rote recall');
select t.ok(pg_temp.fired('P1=75,P2=50,P3=60,P4=60,P5=60,P6=60') = 'R2', 'R2 at the 25-point edge');
select t.ok(pg_temp.fired('P1=74,P2=49,P3=60,P4=60,P5=60,P6=60') = '', 'R2 needs P1 at least 75');
select t.ok(pg_temp.fired('P1=60,P2=75,P3=60,P4=40,P5=60,P6=60') = 'R3', 'R3 textbook-ready, exam-cautious uses P4');
select t.ok(pg_temp.fired('P1=60,P2=75,P3=60,P4=50,P5=30,P6=60') = '', 'R3 and R4 do not fire on P5 alone (P4 is 50)');
select t.ok(pg_temp.fired('P1=60,P2=70,P3=60,P4=65,P5=40,P6=60') = 'R4', 'R4 rushed execution uses P4 and P5');
select t.ok(pg_temp.fired('P1=60,P2=60,P3=60,P4=70,P5=60,P6=30') = 'R5', 'R5 capable with guidance');
select t.ok(pg_temp.fired('P1=75,P2=70,P3=40,P4=60,P5=60,P6=60') = 'R6', 'R6 inference gap uses P3');
select t.ok(pg_temp.fired('P1=80,P2=80,P3=80,P4=80,P5=80,P6=80') = 'R7', 'R7 all-round competency');
select t.ok(pg_temp.fired('P1=80,P2=80,P3=80,P4=80,P5=80,P6=74') = '', 'R7 needs every parameter at 75');
-- Rules that use an unscored parameter are skipped, never guessed.
select t.ok(pg_temp.fired('P1=60,P2=80,P3=60,P4=x,P5=60,P6=60') = '', 'R3 skipped when P4 has no evidence');
select t.ok(pg_temp.fired('P1=80,P2=80,P3=80,P4=80,P5=80,P6=x') = '', 'R7 skipped when P6 has no evidence');
select t.ok(pg_temp.fired('P1=40,P2=40,P3=x,P4=x,P5=x,P6=x') = 'R1', 'R1 still fires when other parameters lack evidence');
-- Two rules can fire together.
select t.ok(pg_temp.fired('P1=40,P2=40,P3=60,P4=70,P5=60,P6=30') = 'R1,R5', 'several findings together');
-- Findings carry their inputs and the rule version.
select t.ok((select (f->'inputs'->>'P1')::numeric = 40 and (f->>'rule_version')::int = 1
             from jsonb_array_elements(public.cog_diagnose(pg_temp.out('P1=40,P2=40,P3=60,P4=60,P5=60,P6=60'))) f limit 1), 'finding stores inputs and version');

-- The engine feeds the diagnoser: the blueprint's guided/unguided example fires R5 when P4 is strong.
select t.ok((select exists (select 1 from jsonb_array_elements(public.cog_diagnose(public.cog_compute('[
  {"question_id":"A","marks":5,"max_marks":5,"vector":[1,0,0,0,0,0]},
  {"question_id":"A2","marks":5,"max_marks":5,"vector":[0,1,0,0,0,0]},
  {"question_id":"B","marks":5,"max_marks":5,"vector":[0,0,1,0,0,0]},
  {"question_id":"C","marks":5,"max_marks":5,"vector":[0,0,0,0,1,0]},
  {"question_id":"S","marks":4,"max_marks":4,"vector":[0,0,0,0.7,0,0.3],"scaffold_role":"scaffolded"},
  {"question_id":"U","marks":0,"max_marks":3,"vector":[0,0,0,0,0,1],"scaffold_role":"unscaffolded"}]'::jsonb)))f where f->>'rule_code' = 'R5')), 'compute then diagnose');
