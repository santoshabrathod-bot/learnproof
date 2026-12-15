-- Delivery and marking of the multi-part cognitive pilot form.
-- A student answers one question (all its parts) at a time. Each part is marked by fixed rules from the stored rubric;
-- no AI sets any mark. Answers and marks are not shown until the report. The engine (cog_compute) then scores the
-- ten questions and the usual findings and remediation are saved.

alter table public.assessments drop constraint assessments_kind_check;
alter table public.assessments add constraint assessments_kind_check check (kind in ('initial', 'followup', 'cognitive'));

-- Framework results carry no prototype overall score or dimension scores.
alter table public.assessment_results
  alter column overall_score drop not null, alter column overall_low drop not null, alter column overall_high drop not null,
  alter column band drop not null, alter column band_low drop not null, alter column band_high drop not null;

create table public.cog_step_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.assessments (id) on delete cascade,
  question_id uuid not null references public.questions (id) on delete restrict,
  step_id text not null,
  answer text not null,
  marks numeric(5, 2) not null check (marks >= 0),
  max_marks numeric(5, 2) not null check (max_marks > 0),
  answered_at timestamptz not null default now(),
  unique (assessment_id, question_id, step_id)
);
create trigger cog_step_responses_append_only before update or delete on public.cog_step_responses
  for each row execute function public.reject_mutation();
alter table public.cog_step_responses enable row level security;
create policy cog_step_responses_admin on public.cog_step_responses for select to authenticated using (public.is_admin());
revoke all on public.cog_step_responses from anon;
revoke insert, update, delete on public.cog_step_responses from authenticated;

-- Marks one part. Rules: multiple choice must equal the key; a fraction must equal the key in value (2/4 = 1/2) or
-- match a listed partial-credit value; a text answer must match a listed word or phrase exactly (ignoring case and spaces).
-- Anything else scores 0. Open written answers are not marked in this version.
create function public.cog_mark_step(p_step jsonb, p_answer text) returns numeric
language plpgsql immutable set search_path = '' as $$
declare
  v_max numeric := (p_step->>'marks')::numeric;
  v_ans jsonb := p_step->'answer';
  v_given text := btrim(coalesce(p_answer, ''));
  k text; v numeric; best numeric := 0;
begin
  case v_ans->>'type'
    when 'mcq' then
      return case when v_given = v_ans->>'correct' then v_max else 0 end;
    when 'fraction' then
      if public.frac_eq(v_given, v_ans->>'correct') then return v_max; end if;
      for k, v in select key, value::numeric from jsonb_each_text(coalesce(v_ans->'partial_credit', '{}'::jsonb)) loop
        if public.frac_eq(v_given, k) then best := greatest(best, least(v, v_max)); end if;
      end loop;
      return best;
    when 'text' then
      return case when exists (
        select 1 from jsonb_array_elements_text(v_ans->'accepted') a where lower(btrim(a)) = lower(v_given)
      ) then v_max else 0 end;
    else return 0;
  end case;
end $$;

-- Topics that have a cognitive form a student may take now.
create function public.cog_topics_ready(p_topics uuid[]) returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct b.topic_id), '{}')
  from public.assessment_blueprints b
  where b.topic_id = any (p_topics)
    and (b.status = 'active' or (b.status = 'draft' and coalesce((public.config_value('assessment.allow_unreviewed_questions'))::boolean, false)))
$$;

create function public.cog_start(p_student uuid, p_topic uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_bp public.assessment_blueprints;
  v_allow boolean := coalesce((public.config_value('assessment.allow_unreviewed_questions'))::boolean, false);
  v_ids uuid[];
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
    where student_id = p_student and topic_id = p_topic and kind = 'cognitive' and status = 'in_progress';
  if v_id is not null then return v_id; end if;
  select * into v_bp from public.assessment_blueprints
    where topic_id = p_topic and (status = 'active' or (status = 'draft' and v_allow))
    order by (status = 'active') desc, version desc limit 1;
  if not found then raise exception 'not enough questions for this topic yet' using errcode = '22023'; end if;
  select array_agg(m.question_id order by m.position) into v_ids
    from public.assessment_question_mappings m where m.blueprint_id = v_bp.id;
  insert into public.assessments (student_id, topic_id, blueprint, uses_unreviewed, started_by, kind)
  values (p_student, p_topic, v_ids, v_bp.status <> 'active', auth.uid(), 'cognitive')
  returning id into v_id;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'assessment.started', 'assessments', v_id);
  return v_id;
end $$;

-- The next unanswered question with its parts. The rubric's correct answers are never returned.
create function public.cog_next(p_assessment uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a public.assessments%rowtype;
  v_q public.questions%rowtype;
  v_done int;
  v_steps jsonb;
  v_section text;
begin
  select * into a from public.assessments where id = p_assessment and kind = 'cognitive';
  if not found or not public.can_act_for_student(a.student_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select count(distinct question_id) into v_done from public.cog_step_responses where assessment_id = p_assessment;
  if a.status <> 'in_progress' or v_done >= array_length(a.blueprint, 1) then
    return jsonb_build_object('done', true, 'answered', v_done, 'total', array_length(a.blueprint, 1));
  end if;
  select q.* into v_q from unnest(a.blueprint) with ordinality as b(qid, ord)
    join public.questions q on q.id = b.qid
    where not exists (select 1 from public.cog_step_responses r where r.assessment_id = p_assessment and r.question_id = b.qid)
    order by b.ord limit 1;
  select jsonb_agg(jsonb_build_object(
           'id', s->>'id', 'text', s->>'text', 'type', s->'answer'->>'type',
           'options', case when s->'answer'->>'type' = 'mcq'
             then (select jsonb_agg(jsonb_build_object('id', o->>'id', 'text', o->>'text')) from jsonb_array_elements(s->'answer'->'options') o)
             end) order by ord)
    into v_steps
    from public.scoring_rubrics sr, jsonb_array_elements(sr.steps) with ordinality t(s, ord)
    where sr.question_id = v_q.id and sr.version = (select max(version) from public.scoring_rubrics where question_id = v_q.id);
  select m.section into v_section from public.assessment_question_mappings m
    join public.assessment_blueprints b on b.id = m.blueprint_id
    where m.question_id = v_q.id and b.topic_id = a.topic_id order by b.version desc limit 1;
  return jsonb_build_object('done', false, 'answered', v_done, 'total', array_length(a.blueprint, 1),
    'question', jsonb_build_object('id', v_q.id, 'prompt', v_q.prompt, 'section', v_section, 'steps', v_steps));
end $$;

-- Record all parts of one question. p_answers is an object of step id to answer text; a missing part scores 0.
create function public.cog_submit(p_assessment uuid, p_question uuid, p_answers jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  a public.assessments%rowtype;
  s jsonb;
begin
  select * into a from public.assessments where id = p_assessment and kind = 'cognitive';
  if not found or not public.can_act_for_student(a.student_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if a.status <> 'in_progress' then raise exception 'this assessment is finished' using errcode = '22023'; end if;
  if not (p_question = any (a.blueprint)) then raise exception 'not allowed' using errcode = '42501'; end if;
  if jsonb_typeof(p_answers) <> 'object' then raise exception 'choose one of the options' using errcode = '22023'; end if;
  if exists (select 1 from public.cog_step_responses where assessment_id = p_assessment and question_id = p_question) then
    raise exception 'already answered' using errcode = '22023';
  end if;
  for s in
    select x from public.scoring_rubrics sr, jsonb_array_elements(sr.steps) x
    where sr.question_id = p_question and sr.version = (select max(version) from public.scoring_rubrics where question_id = p_question)
  loop
    insert into public.cog_step_responses (assessment_id, question_id, step_id, answer, marks, max_marks)
    values (p_assessment, p_question, s->>'id', left(coalesce(p_answers->>(s->>'id'), ''), 40),
            public.cog_mark_step(s, left(coalesce(p_answers->>(s->>'id'), ''), 40)), (s->>'marks')::numeric);
  end loop;
end $$;

create function public.cog_finish(p_assessment uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  a public.assessments%rowtype;
  v_items jsonb;
  v_out jsonb;
  v_find jsonb;
  v_result uuid;
  v_ver text := public.config_value('scoring.framework_version') #>> '{}';
begin
  select * into a from public.assessments where id = p_assessment and kind = 'cognitive';
  if not found or not public.can_act_for_student(a.student_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if a.status <> 'in_progress' then raise exception 'this assessment is finished' using errcode = '22023'; end if;
  if (select count(distinct question_id) from public.cog_step_responses where assessment_id = p_assessment) < array_length(a.blueprint, 1) then
    raise exception 'answer every question first' using errcode = '22023';
  end if;
  with m as (
    select r.question_id, sum(r.marks) as marks, sum(r.max_marks) as max_marks
    from public.cog_step_responses r where r.assessment_id = p_assessment group by r.question_id
  )
  select jsonb_agg(jsonb_build_object(
           'question_id', q.id, 'archetype_code', q.archetype_code, 'prompt', q.prompt,
           'marks', m.marks, 'max_marks', m.max_marks,
           'vector', jsonb_build_array(v.w1, v.w2, v.w3, v.w4, v.w5, v.w6),
           'scaffold_role', q.scaffold_role,
           'expected_solution', (select sr.expected_solution from public.scoring_rubrics sr where sr.question_id = q.id order by sr.version desc limit 1))
         order by b.ord)
    into v_items
    from unnest(a.blueprint) with ordinality b(qid, ord)
    join public.questions q on q.id = b.qid
    join m on m.question_id = q.id
    join public.question_weight_vectors_current v on v.question_id = q.id;
  if v_items is null or jsonb_array_length(v_items) < array_length(a.blueprint, 1) then
    raise exception 'answer every question first' using errcode = '22023';
  end if;
  v_out := public.cog_compute(v_items);
  insert into public.assessment_results (assessment_id, student_id, topic_id, items_answered, evidence, dimension_scores,
    misconceptions, uses_unreviewed, config_versions, scoring_version)
  values (p_assessment, a.student_id, a.topic_id, array_length(a.blueprint, 1), 'initial', '{}'::jsonb, '[]'::jsonb,
    a.uses_unreviewed, '{}'::jsonb, v_ver)
  returning id into v_result;
  perform public.cog_save(v_result, v_out);
  perform public.cog_save_items(v_result, v_items);
  v_find := public.cog_diagnose(v_out);
  perform public.cog_save_findings(v_result, v_find);
  perform public.cog_assign_remediation(v_result, v_out, v_find);
  update public.assessments set status = 'completed', completed_at = now() where id = p_assessment;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'assessment.finished', 'assessments', p_assessment);
  return v_result;
end $$;

revoke execute on function public.cog_mark_step(jsonb, text) from public, anon, authenticated;
revoke execute on function public.cog_topics_ready(uuid[]), public.cog_start(uuid, uuid), public.cog_next(uuid),
  public.cog_submit(uuid, uuid, jsonb), public.cog_finish(uuid) from public, anon;
grant execute on function public.cog_topics_ready(uuid[]), public.cog_start(uuid, uuid), public.cog_next(uuid),
  public.cog_submit(uuid, uuid, jsonb), public.cog_finish(uuid) to authenticated;
