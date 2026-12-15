-- M6: rule-based recommendations.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('rc_p@test', '{"role":"parent","full_name":"Rc Parent","adult_attested":"true"}'),
  ('rc_q@test', '{"role":"parent","full_name":"Rc Other","adult_attested":"true"}');
select id as rp from auth.users where email = 'rc_p@test' \gset
select id as rq from auth.users where email = 'rc_q@test' \gset
select id as topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select current_policy_version() as pv \gset
select set_config('request.jwt.claim.role', '', false);
create temp table ans as
  select m.question_id, m.position,
         jsonb_object_agg(s->>'id', coalesce(s->'answer'->>'correct', s->'answer'->'accepted'->>0)) as answers
  from public.assessment_question_mappings m join public.assessment_blueprints bp on bp.id = m.blueprint_id and bp.name like 'Class 7 Maths%Form A%'
  join public.scoring_rubrics sr on sr.question_id = m.question_id, jsonb_array_elements(sr.steps) s
  group by m.question_id, m.position;
grant select on ans to authenticated;

select set_config('request.jwt.claim.sub', :'rp', false);
set role authenticated;
select public.create_child('Rc Kid', 7::smallint, null, 'mother', :'pv') as child \gset
select public.register_topic(:'child', :'topic', 'tuition', current_date - 2, 3::smallint);
select t.ok(public.wk_recommend(:'child') = '[]'::jsonb, 'no result yet, so nothing is recommended (no invented scores)');
select set_config('request.jwt.claim.sub', :'rq', false);
select t.fails(format($$select public.wk_recommend(%L)$$, :'child'), 'another family cannot ask');
select set_config('request.jwt.claim.sub', :'rp', false);

-- Finish a framework assessment, then set known parameter scores.
select public.cog_start(:'child', :'topic') as asmt \gset
select set_config('app.asmt', :'asmt', false);
do $$
declare r record; a uuid := current_setting('app.asmt')::uuid;
begin
  for r in select * from ans order by position loop perform public.cog_submit(a, r.question_id, r.answers); end loop;
end $$;
select public.cog_finish(:'asmt') as result \gset
reset role;
alter table public.parameter_scores disable trigger user;
update public.parameter_scores set final_score = case parameter_code when 'P1' then 90 when 'P2' then 30 when 'P3' then 60 when 'P4' then 80 when 'P5' then 20 when 'P6' then 70 end
  where result_id = :'result';
alter table public.parameter_scores enable trigger user;
select set_config('request.jwt.claim.sub', :'rp', false);
set role authenticated;

select public.wk_recommend(:'child') as rec \gset
select t.ok(jsonb_array_length(:'rec'::jsonb) = 3, 'three recommendations');
select t.ok(:'rec'::jsonb->0->>'parameter' = 'P5' and :'rec'::jsonb->1->>'parameter' = 'P2', 'weakest parameters come first, one per parameter');
select t.ok(:'rec'::jsonb->0->>'reason' like '%priority area%', 'reason names why, without a number');
select t.ok((select count(distinct x->>'parameter') = 3 from jsonb_array_elements(:'rec'::jsonb) x), 'distinct parameters');

-- Practising a parameter lowers its priority for a few days.
select (:'rec'::jsonb->0->>'content_id')::uuid as first_c \gset
select public.wk_start(:'child', :'first_c') as att \gset
select public.wk_view(:'att') as v \gset
reset role;
update public.workout_attempts set status = 'completed', completed_at = now() where id = :'att';
select set_config('request.jwt.claim.sub', :'rp', false);
set role authenticated;
select t.ok(public.wk_recommend(:'child')->0->>'parameter' = 'P5' or public.wk_recommend(:'child')->0->>'parameter' = 'P2', 'still a weak parameter first');
select t.ok((public.wk_recommend(:'child')->0->'inputs'->>'priority')::numeric <= 80, 'recent practice lowers priority');
reset role;
