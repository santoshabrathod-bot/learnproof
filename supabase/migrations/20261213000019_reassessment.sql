-- LearnProof Phase 4 · 0019 reassessment.
-- A repeat assessment on a topic draws from every question pool and prefers questions the student has
-- not seen. Each result records its attempt number and the result before it, so progress can be
-- compared. Nothing is rewritten: results stay append-only.

alter table public.assessment_results
  add column attempt_no int not null default 1,
  add column previous_result uuid references public.assessment_results (id);

-- Number the results that already exist (the append-only guard is lifted for this one statement).
alter table public.assessment_results disable trigger results_append_only;
with ordered as (
  select id, row_number() over (partition by student_id, topic_id order by created_at, id) as rn,
         lag(id) over (partition by student_id, topic_id order by created_at, id) as prev
  from public.assessment_results
)
update public.assessment_results r set attempt_no = o.rn, previous_result = o.prev from ordered o where o.id = r.id;
alter table public.assessment_results enable trigger results_append_only;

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
  v_prev_len int;
  v_per_dim int;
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
    where student_id = p_student and topic_id = p_topic and kind = 'initial' and status = 'in_progress';
  if v_id is not null then return v_id; end if;

  -- A repeat assessment draws from every pool and prefers questions this student has not seen,
  -- so a change in result is not just memory of the same twelve questions.
  select array_length(x.blueprint, 1) into v_prev_len
    from public.assessment_results r join public.assessments x on x.id = r.assessment_id
    where r.student_id = p_student and r.topic_id = p_topic order by r.created_at desc limit 1;
  v_per_dim := case when v_prev_len is null then ceil(v_max::numeric / 6)::int else ceil(v_prev_len::numeric / 6)::int end;

  with seen as (
    select r.question_id, count(*) as n
    from public.assessment_responses r join public.assessments x on x.id = r.assessment_id
    where x.student_id = p_student group by r.question_id
  ), eligible as (
    select q.id, q.status,
           row_number() over (partition by q.dimension order by coalesce(s.n, 0), q.difficulty, random()) as rn
    from public.questions q left join seen s on s.question_id = q.id
    where q.topic_id = p_topic
      and (v_prev_len is not null or q.pool = 'core')
      and (q.status = 'approved' or (v_allow and q.status = 'draft'))
  ), picked as (
    select id, status, rn, row_number() over (order by rn, random()) as pos
    from eligible
    where rn <= v_per_dim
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

create or replace function public.finish_assessment(p_assessment uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  a public.assessments%rowtype;
  v_weights jsonb := public.config_value('scoring.dimension_weights');
  v_bands jsonb := public.config_value('scoring.bands');
  v_z numeric := ((public.config_value('scoring.interval'))->>'z')::numeric;
  v_min int := ((public.config_value('assessment.length'))->>'min_items')::int;
  d text; v_w numeric; n int; c int; p numeric; denom numeric; ctr numeric; half numeric;
  v_dims jsonb := '{}'::jsonb;
  v_tw numeric := 0; v_est numeric := 0; v_var numeric := 0; v_se numeric;
  v_score numeric; v_low numeric; v_high numeric; v_items int; v_mis jsonb; v_res uuid;
  v_review jsonb;
begin
  select * into a from public.assessments where id = p_assessment;
  if not found or not public.can_act_for_student(a.student_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if a.kind <> 'initial' then
    raise exception 'a follow-up check is finished with finish_followup' using errcode = '22023';
  end if;
  if a.status <> 'in_progress' then
    raise exception 'this assessment is already finished' using errcode = '22023';
  end if;
  select count(*) into v_items from public.assessment_responses where assessment_id = p_assessment;
  if v_items < array_length(a.blueprint, 1) then
    raise exception 'answer every question before finishing' using errcode = '22023';
  end if;

  foreach d in array (select array_agg(e::text) from unnest(enum_range(null::public.assessment_dimension)) e) loop
    v_w := (v_weights->>d)::numeric;
    select count(*), count(*) filter (where r.is_correct) into n, c
      from public.assessment_responses r join public.questions q on q.id = r.question_id
      where r.assessment_id = p_assessment and q.dimension = d::public.assessment_dimension;
    if n = 0 then
      v_dims := v_dims || jsonb_build_object(d, jsonb_build_object('measured', false, 'weight', v_w));
    else
      p := c::numeric / n;
      denom := 1 + v_z * v_z / n;
      ctr := (p + v_z * v_z / (2 * n)) / denom;
      half := v_z * sqrt(p * (1 - p) / n + v_z * v_z / (4 * n * n)) / denom;
      v_dims := v_dims || jsonb_build_object(d, jsonb_build_object(
        'measured', true, 'n', n, 'correct', c, 'weight', v_w,
        'score', round(p * 100, 1),
        'low', round(greatest(0, ctr - half) * 100, 1),
        'high', round(least(1, ctr + half) * 100, 1)));
      v_tw := v_tw + v_w;
      v_est := v_est + v_w * p * 100;
      v_var := v_var + v_w * v_w * (ctr * (1 - ctr) / (n + v_z * v_z));
    end if;
  end loop;
  v_score := round(v_est / v_tw, 1);
  v_se := 100 * sqrt(v_var) / v_tw;
  v_low := round(greatest(0, v_est / v_tw - v_z * v_se), 1);
  v_high := round(least(100, v_est / v_tw + v_z * v_se), 1);

  select coalesce(jsonb_agg(jsonb_build_object('code', m.code, 'title', m.title, 'description', m.description, 'times', x.times)
                            order by x.times desc, m.title), '[]'::jsonb)
    into v_mis
    from (select misconception_id, count(*) as times from public.assessment_responses
          where assessment_id = p_assessment and misconception_id is not null group by 1) x
    join public.misconceptions m on m.id = x.misconception_id;

  insert into public.assessment_results (assessment_id, student_id, topic_id, items_answered, overall_score, overall_low,
    overall_high, band, band_low, band_high, evidence, dimension_scores, misconceptions, uses_unreviewed, config_versions,
    attempt_no, previous_result)
  values (p_assessment, a.student_id, a.topic_id, v_items, v_score, v_low, v_high,
    public.band_for(v_score, v_bands), public.band_for(v_low, v_bands), public.band_for(v_high, v_bands),
    case when v_items < v_min then 'insufficient' else 'initial' end,
    v_dims, v_mis, a.uses_unreviewed,
    (select jsonb_object_agg(key, version) from public.app_config_current
      where key in ('scoring.dimension_weights', 'scoring.bands', 'scoring.interval', 'assessment.length')),
    (select count(*) + 1 from public.assessment_results where student_id = a.student_id and topic_id = a.topic_id),
    (select id from public.assessment_results where student_id = a.student_id and topic_id = a.topic_id order by created_at desc limit 1))
  returning id into v_res;

  v_review := public.build_review(p_assessment);
  insert into public.assessment_reviews (assessment_id, result_id, student_id, topic_id, items, rubric_version, generator, validation_status)
  values (p_assessment, v_res, a.student_id, a.topic_id, v_review,
    coalesce((select max((i->>'rubric_version')::int) from jsonb_array_elements(v_review) i), 1),
    'deterministic-v1',
    case when exists (select 1 from jsonb_array_elements(v_review) i where i->>'validation' = 'needs_review')
         then 'needs_review' else 'validated' end);

  update public.assessments set status = 'completed', completed_at = now(), review_unlocked_at = now()
    where id = p_assessment;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'assessment.completed', 'assessments', p_assessment);
  return v_res;
end $$;

revoke execute on function public.start_assessment(uuid, uuid), public.finish_assessment(uuid) from public, anon, authenticated;
grant execute on function public.start_assessment(uuid, uuid), public.finish_assessment(uuid) to authenticated;
