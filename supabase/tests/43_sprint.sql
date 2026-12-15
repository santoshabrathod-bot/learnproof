-- M7: 7-day sprint.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('sp_p@test', '{"role":"parent","full_name":"Sp Parent","adult_attested":"true"}'),
  ('sp_q@test', '{"role":"parent","full_name":"Sp Other","adult_attested":"true"}');
select id as rp from auth.users where email = 'sp_p@test' \gset
select id as rq from auth.users where email = 'sp_q@test' \gset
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
select public.create_child('Sp Kid', 7::smallint, null, 'mother', :'pv') as child \gset
select public.register_topic(:'child', :'topic', 'tuition', current_date - 2, 3::smallint);
select t.fails(format($$select public.wk_sprint_start(%L)$$, :'child'), 'no sprint before a cognitive check');
select set_config('request.jwt.claim.sub', :'rq', false);
select t.fails(format($$select public.wk_sprint_start(%L)$$, :'child'), 'another family cannot start a sprint');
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


select public.wk_sprint_start(:'child') as sp \gset
select t.ok(public.wk_sprint_start(:'child') = :'sp'::uuid, 'starting again returns the active sprint');
select t.ok(public.wk_sprint_current(:'child') = :'sp'::uuid, 'current sprint found');
select public.wk_sprint_today(:'sp') as today \gset
select t.ok((:'today'::jsonb->>'day_no')::int = 1 and jsonb_array_length(:'today'::jsonb->'items') = 3, 'day 1 has three workouts');
select t.ok((:'today'::jsonb->>'minutes_today')::int >= 12, 'about 12 minutes planned');
select t.ok(public.wk_sprint_today(:'sp')->'items' = :'today'::jsonb->'items', 'the plan for a day is fixed once made');
select t.ok(jsonb_array_length(:'today'::jsonb->'strip') = 7 and :'today'::jsonb->'strip'->0->>'state' = 'today', 'seven-day strip, day 1 is today');
select t.fails(format($$select public.wk_sprint_close(%L, 'completed')$$, :'sp'), 'cannot complete before the sprint is over');

-- Finish all three workouts of day 1.
select (x->>'content_id')::uuid as c1 from jsonb_array_elements(:'today'::jsonb->'items') x limit 1 \gset
select public.wk_start(:'child', :'c1') as a1 \gset
reset role;
update public.workout_attempts set status = 'completed', completed_at = now() where id = :'a1';
select set_config('request.jwt.claim.sub', :'rp', false);
set role authenticated;
select t.ok((select count(*) = 1 from jsonb_array_elements(public.wk_sprint_today(:'sp')->'items') x where (x->>'done')::boolean), 'one workout counts as done');
select t.ok(public.wk_sprint_today(:'sp')->'strip'->0->>'state' = 'today', 'day is not done until all its workouts are');

-- Time passes: sprint is over.
reset role;
update public.sprints set start_date = current_date - 7 where id = :'sp';
select set_config('request.jwt.claim.sub', :'rp', false);
set role authenticated;
select t.ok((public.wk_sprint_today(:'sp')->>'ended')::boolean, 'sprint shows as ended after day 7');
select t.ok(public.wk_sprint_today(:'sp')->'strip'->0->>'state' = 'missed', 'unfinished earlier day is missed');
select t.ok((public.wk_sprint_close(:'sp', 'completed')->>'workouts_done')::int = 1, 'closing stores the summary');
select t.fails(format($$select public.wk_sprint_close(%L, 'abandoned')$$, :'sp'), 'a finished sprint stays finished');
select t.ok(public.wk_sprint_current(:'child') is null, 'no active sprint after closing');
reset role;
