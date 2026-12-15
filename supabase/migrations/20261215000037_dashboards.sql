-- M9: read-only dashboard data. Each function checks who is asking.

-- A family's weekly practice digest. Practice only: nothing here is a measure of ability.
create function public.wk_digest(p_student uuid, p_days int default 7) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_days int := least(greatest(coalesce(p_days, 7), 1), 90); v_since timestamptz;
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  v_since := now() - make_interval(days => v_days);
  return jsonb_build_object(
    'days', v_days,
    'workouts', (select count(*) from public.workout_attempts a where a.student_id = p_student and a.status = 'completed' and a.completed_at >= v_since),
    'minutes', coalesce((select round(sum(least(extract(epoch from (a.completed_at - a.started_at)) / 60, 15))) from public.workout_attempts a
                          where a.student_id = p_student and a.status = 'completed' and a.completed_at >= v_since), 0),
    'active_days', (select count(distinct (a.completed_at at time zone 'Asia/Kolkata')::date) from public.workout_attempts a
                     where a.student_id = p_student and a.status = 'completed' and a.completed_at >= v_since),
    'avg_independent_percent', (select round(avg((a.summary->>'independent_percent')::numeric), 0) from public.workout_attempts a
                                 where a.student_id = p_student and a.status = 'completed' and a.completed_at >= v_since),
    'hints_used', coalesce((select sum((a.summary->>'hints_used')::int) from public.workout_attempts a
                             where a.student_id = p_student and a.status = 'completed' and a.completed_at >= v_since), 0),
    'last_practice', (select max(a.completed_at) from public.workout_attempts a where a.student_id = p_student and a.status = 'completed'),
    'by_parameter', coalesce((select jsonb_agg(jsonb_build_object('parameter', c.code, 'name', c.short_name, 'workouts', coalesce(x.n, 0)) order by c.sort_order)
        from public.cognitive_parameters c left join (
          select ci.parameter_code, count(*) n from public.workout_attempts a join public.content_items ci on ci.id = a.content_id
          where a.student_id = p_student and a.status = 'completed' and a.completed_at >= v_since group by ci.parameter_code) x on x.parameter_code = c.code), '[]'::jsonb),
    'sprint', (select jsonb_build_object('status', s.status, 'start_date', s.start_date, 'days', s.days) from public.sprints s
                where s.student_id = p_student order by s.created_at desc limit 1),
    'badges', (select count(*) from public.student_awards w where w.student_id = p_student)
  );
end $$;

-- Educators: practice by the students they may see, limited to the subjects each parent shared.
create function public.wk_educator_practice(p_days int default 14) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_days int := least(greatest(coalesce(p_days, 14), 1), 90); v_since timestamptz := now() - make_interval(days => least(greatest(coalesce(p_days, 14), 1), 90));
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'student_id', s.id, 'name', s.full_name, 'class_level', s.class_level,
      'workouts', coalesce(x.n, 0), 'last_practice', x.last_at,
      'avg_independent_percent', x.indep, 'hints_used', coalesce(x.hints, 0)) order by s.full_name)
    from public.students s
    left join lateral (
      select count(*) n, max(a.completed_at) last_at, round(avg((a.summary->>'independent_percent')::numeric), 0) indep,
             sum((a.summary->>'hints_used')::int) hints
      from public.workout_attempts a join public.content_items ci on ci.id = a.content_id
      where a.student_id = s.id and a.status = 'completed' and a.completed_at >= v_since
        and public.educator_can_view(s.id, public.topic_subject(ci.topic_id))
    ) x on true
    where public.educator_can_view(s.id, null)
  ), '[]'::jsonb);
end $$;

-- Admin: how each item behaves in practice. Counts only; small numbers are shown as they are.
create function public.wk_content_analytics() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'content_id', ci.id, 'title', ci.title, 'template', ci.template_code, 'parameter', ci.parameter_code, 'status', ci.status,
      'started', coalesce(a.started, 0), 'completed', coalesce(a.completed, 0),
      'avg_percent', a.avg_percent, 'avg_independent_percent', a.avg_indep, 'avg_hints', a.avg_hints,
      'steps', coalesce(st.steps, '[]'::jsonb)) order by ci.parameter_code, ci.title)
    from public.content_items ci
    left join lateral (
      select count(*) started, count(*) filter (where w.status = 'completed') completed,
             round(avg((w.summary->>'percent')::numeric), 0) avg_percent,
             round(avg((w.summary->>'independent_percent')::numeric), 0) avg_indep,
             round(avg((w.summary->>'hints_used')::numeric), 1) avg_hints
      from public.workout_attempts w where w.content_id = ci.id) a on true
    left join lateral (
      select jsonb_agg(jsonb_build_object('step', r.step_id, 'answered', r.n, 'first_try_correct', r.ok) order by r.step_id) steps
      from (select r1.step_id, count(*) n, count(*) filter (where r1.correct) ok
            from public.workout_responses r1 join public.workout_attempts w on w.id = r1.attempt_id
            where w.content_id = ci.id and r1.try_no = 1 group by r1.step_id) r) st on true
  ), '[]'::jsonb);
end $$;

revoke execute on function public.wk_digest(uuid, int), public.wk_educator_practice(int), public.wk_content_analytics() from public, anon;
grant execute on function public.wk_digest(uuid, int), public.wk_educator_practice(int), public.wk_content_analytics() to authenticated;
