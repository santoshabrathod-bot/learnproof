-- LearnProof Phase 3 · 0016 question pools.
-- 'core' questions make up the first assessment. 'followup' questions are held back for
-- targeted follow-up on suspected gaps, so adding them never changes the first assessment.
alter table public.questions add column pool text not null default 'core' check (pool in ('core', 'followup'));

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
    where student_id = p_student and topic_id = p_topic and status = 'in_progress';
  if v_id is not null then return v_id; end if;

  with eligible as (
    select q.id, q.status, row_number() over (partition by q.dimension order by q.difficulty, random()) as rn
    from public.questions q
    where q.topic_id = p_topic and q.pool = 'core' and (q.status = 'approved' or (v_allow and q.status = 'draft'))
  ), picked as (
    select id, status, rn, row_number() over (order by rn, random()) as pos
    from eligible
    where rn <= ceil(v_max::numeric / 6)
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

create or replace function public.assessable_topics(p_topics uuid[]) returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(t.topic_id), '{}'::uuid[])
  from (
    select q.topic_id
    from public.questions q
    where q.topic_id = any (p_topics) and q.pool = 'core'
      and (q.status = 'approved'
           or (q.status = 'draft'
               and coalesce((public.config_value('assessment.allow_unreviewed_questions'))::boolean, false)))
    group by q.topic_id
    having count(*) >= ((public.config_value('assessment.length'))->>'min_items')::int
  ) t
$$;
