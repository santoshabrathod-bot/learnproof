-- LearnProof Phase 3 · 0018 follow-up checks.
-- A short, targeted re-check of the gaps a report suspected. It reuses the question flow but is
-- stored apart from the initial assessment and never produces a score or changes a report.

alter table public.assessments
  add column kind text not null default 'initial' check (kind in ('initial', 'followup')),
  add column source_result uuid references public.assessment_results (id);
drop index public.assessments_one_open;
create unique index assessments_one_open on public.assessments (student_id, topic_id, kind) where status = 'in_progress';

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
    where student_id = p_student and topic_id = p_topic and kind = 'initial' and status = 'in_progress';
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
    overall_high, band, band_low, band_high, evidence, dimension_scores, misconceptions, uses_unreviewed, config_versions)
  values (p_assessment, a.student_id, a.topic_id, v_items, v_score, v_low, v_high,
    public.band_for(v_score, v_bands), public.band_for(v_low, v_bands), public.band_for(v_high, v_bands),
    case when v_items < v_min then 'insufficient' else 'initial' end,
    v_dims, v_mis, a.uses_unreviewed,
    (select jsonb_object_agg(key, version) from public.app_config_current
      where key in ('scoring.dimension_weights', 'scoring.bands', 'scoring.interval', 'assessment.length')))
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

create table public.followup_results (
  assessment_id uuid primary key references public.assessments (id) on delete cascade,
  source_result uuid not null references public.assessment_results (id) on delete cascade,
  student_id uuid not null references public.students (id) on delete cascade,
  topic_id uuid not null references public.topics (id) on delete restrict,
  items jsonb not null,           -- the frozen question review, same shape as assessment_reviews.items
  gaps jsonb not null,            -- [{"code","title","suspected","asked","correct","again"}]
  uses_unreviewed boolean not null,
  created_at timestamptz not null default now()
);
create trigger followup_results_append_only before update or delete on public.followup_results for each row execute function public.reject_mutation();
alter table public.followup_results enable row level security;
create policy followup_results_select on public.followup_results for select to authenticated
  using (public.can_view_student(student_id, public.topic_subject(topic_id)));
revoke all on public.followup_results from anon;
revoke insert, update, delete on public.followup_results from authenticated;

create or replace function public.start_followup(p_result uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  r public.assessment_results%rowtype;
  v_allow boolean := coalesce((public.config_value('assessment.allow_unreviewed_questions'))::boolean, false);
  v_ids uuid[] := '{}';
  v_new uuid[];
  v_id uuid;
  g record;
begin
  select * into r from public.assessment_results where id = p_result;
  if not found or not public.can_act_for_student(r.student_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select id into v_id from public.assessments
    where student_id = r.student_id and topic_id = r.topic_id and kind = 'followup' and status = 'in_progress';
  if v_id is not null then return v_id; end if;

  for g in
    select x->>'code' as code, (x->>'times')::int as times
    from jsonb_array_elements(r.misconceptions) x
    order by (x->>'times')::int desc, x->>'code'
    limit 3
  loop
    select array_agg(s.id) into v_new from (
      select q.id from public.questions q
      join public.question_keys k on k.question_id = q.id
      where q.topic_id = r.topic_id and q.pool = 'followup'
        and (q.status = 'approved' or (v_allow and q.status = 'draft'))
        and exists (select 1 from jsonb_each_text(k.wrong_answers) w where w.value = g.code)
        and not (q.id = any (v_ids))
      order by q.difficulty, random() limit 2) s;
    v_ids := v_ids || coalesce(v_new, '{}'::uuid[]);
  end loop;
  if array_length(v_ids, 1) is null then
    raise exception 'there are no follow-up questions for these gaps yet' using errcode = '22023';
  end if;
  insert into public.assessments (student_id, topic_id, blueprint, uses_unreviewed, started_by, kind, source_result)
  values (r.student_id, r.topic_id, v_ids,
    exists (select 1 from public.questions q where q.id = any (v_ids) and q.status = 'draft'), auth.uid(), 'followup', p_result)
  returning id into v_id;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'followup.started', 'assessments', v_id);
  return v_id;
end $$;

create or replace function public.finish_followup(p_assessment uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  a public.assessments%rowtype;
  src public.assessment_results%rowtype;
  v_review jsonb;
  v_gaps jsonb;
  v_n int;
begin
  select * into a from public.assessments where id = p_assessment;
  if not found or not public.can_act_for_student(a.student_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if a.kind <> 'followup' then
    raise exception 'this is not a follow-up check' using errcode = '22023';
  end if;
  if a.status <> 'in_progress' then
    raise exception 'this assessment is already finished' using errcode = '22023';
  end if;
  select count(*) into v_n from public.assessment_responses where assessment_id = p_assessment;
  if v_n < array_length(a.blueprint, 1) then
    raise exception 'answer every question before finishing' using errcode = '22023';
  end if;
  select * into src from public.assessment_results where id = a.source_result;
  v_review := public.build_review(p_assessment);

  select coalesce(jsonb_agg(g order by (g->>'asked')::int desc), '[]'::jsonb) into v_gaps from (
    select jsonb_build_object('code', x->>'code', 'title', m.title, 'suspected', m.suspected_title,
      'asked', (select count(*) from jsonb_array_elements(v_review) i
                join public.question_keys k on k.question_id = (i->>'question_id')::uuid
                where exists (select 1 from jsonb_each_text(k.wrong_answers) w where w.value = x->>'code')),
      'correct', (select count(*) from jsonb_array_elements(v_review) i
                  join public.question_keys k on k.question_id = (i->>'question_id')::uuid
                  where i->>'status' = 'correct'
                    and exists (select 1 from jsonb_each_text(k.wrong_answers) w where w.value = x->>'code')),
      'again', (select count(*) from public.assessment_responses r2
                join public.misconceptions m2 on m2.id = r2.misconception_id
                where r2.assessment_id = p_assessment and m2.code = x->>'code')) as g
    from jsonb_array_elements(src.misconceptions) x
    join public.misconceptions m on m.code = x->>'code' and m.topic_id = a.topic_id
  ) s where (g->>'asked')::int > 0;

  insert into public.followup_results (assessment_id, source_result, student_id, topic_id, items, gaps, uses_unreviewed)
  values (p_assessment, a.source_result, a.student_id, a.topic_id, v_review, v_gaps, a.uses_unreviewed);
  update public.assessments set status = 'completed', completed_at = now(), review_unlocked_at = now() where id = p_assessment;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'followup.completed', 'assessments', p_assessment);
  return p_assessment;
end $$;

revoke execute on function public.start_assessment(uuid, uuid), public.finish_assessment(uuid),
  public.start_followup(uuid), public.finish_followup(uuid) from public, anon, authenticated;
grant execute on function public.start_assessment(uuid, uuid), public.finish_assessment(uuid),
  public.start_followup(uuid), public.finish_followup(uuid) to authenticated;
