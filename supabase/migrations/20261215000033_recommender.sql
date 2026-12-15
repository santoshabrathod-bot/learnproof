-- M6: rule-based workout recommendations. No AI chooses what a student does next.
-- Inputs: the latest framework result per topic (parameter scores), open remediation, and recent practice.

insert into public.app_config (key, version, value) values
  ('workout.recommend', 1, '{"count": 3, "remediation_boost": 20, "difficulty_bonus": 10, "recent_days": 3, "repeat_penalty": 10, "priority_below": 50, "growing_below": 75}');

create function public.wk_recommend(p_student uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  cfg jsonb := public.config_value('workout.recommend');
  v_n int := coalesce((cfg->>'count')::int, 3);
  v_boost numeric := coalesce((cfg->>'remediation_boost')::numeric, 20);
  v_bonus numeric := coalesce((cfg->>'difficulty_bonus')::numeric, 10);
  v_days int := coalesce((cfg->>'recent_days')::int, 3);
  v_pen numeric := coalesce((cfg->>'repeat_penalty')::numeric, 10);
  v_low numeric := coalesce((cfg->>'priority_below')::numeric, 50);
  v_mid numeric := coalesce((cfg->>'growing_below')::numeric, 75);
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    with latest as (
      select distinct on (r.topic_id) r.id, r.topic_id
      from public.assessment_results r
      where r.student_id = p_student and r.scoring_version = 'cognitive-v1'
      order by r.topic_id, r.created_at desc
    ),
    avail as (
      select x from jsonb_array_elements(public.wk_available(p_student)) x
    ),
    cand as (
      select (a.x->>'content_id')::uuid as content_id, a.x->>'title' as title, a.x->>'template_name' as template_name,
             a.x->>'parameter' as parameter, a.x->>'difficulty' as difficulty, (a.x->>'minutes')::int as minutes,
             a.x->>'topic' as topic, a.x->>'open_attempt' as open_attempt, (a.x->>'unreviewed')::boolean as unreviewed,
             ps.final_score as score, cp.short_name,
             exists (select 1 from public.remediation_assignments ra
                      where ra.student_id = p_student and ra.topic_id = ci.topic_id and ra.parameter_code = ci.parameter_code
                        and ra.status in ('assigned', 'in_progress')) as in_plan,
             (select count(*) from public.workout_attempts wa join public.content_items c2 on c2.id = wa.content_id
               where wa.student_id = p_student and wa.status = 'completed'
                 and wa.completed_at > now() - make_interval(days => v_days) and c2.parameter_code = ci.parameter_code) as recent
      from avail a
      join public.content_items ci on ci.id = (a.x->>'content_id')::uuid
      join latest l on l.topic_id = ci.topic_id
      join public.parameter_scores ps on ps.result_id = l.id and ps.parameter_code = ci.parameter_code and ps.status = 'scored'
      join public.cognitive_parameters cp on cp.code = ci.parameter_code
    ),
    scored as (
      select c.*,
        (100 - c.score) + case when c.in_plan then v_boost else 0 end
          + case when c.difficulty = case when c.score < v_low then 'foundation' when c.score < v_mid then 'challenge' else 'mastery' end then v_bonus else 0 end
          - v_pen * c.recent as priority
      from cand c
    ),
    ranked as (
      select s.*, row_number() over (partition by s.parameter order by s.priority desc, s.title) as prank from scored s
    ),
    picked as (
      select * from ranked order by prank, priority desc, title limit v_n
    )
    select jsonb_agg(jsonb_build_object(
      'content_id', p.content_id, 'title', p.title, 'template_name', p.template_name, 'parameter', p.parameter,
      'minutes', p.minutes, 'topic', p.topic, 'open_attempt', p.open_attempt, 'unreviewed', p.unreviewed,
      'reason', p.short_name || ': ' || case when p.score < v_low then 'a priority area from your last check' when p.score < v_mid then 'a growing area from your last check' else 'a strength to keep sharp' end
                 || case when p.in_plan then ', and part of your improvement plan' else '' end,
      'inputs', jsonb_build_object('score', p.score, 'in_plan', p.in_plan, 'recent_completed', p.recent, 'priority', p.priority)
    ) order by p.prank, p.priority desc, p.title)
    from picked p
  ), '[]'::jsonb);
end $$;

revoke execute on function public.wk_recommend(uuid) from public, anon;
grant execute on function public.wk_recommend(uuid) to authenticated;
