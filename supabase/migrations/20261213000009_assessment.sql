-- LearnProof Phase 2 · 0009 assessment engine.
-- Question bank, misconceptions, assessments, responses and results.
-- Answer keys live in their own admin-only table. Students and parents never
-- read questions or keys directly: they go through RPCs that serve one
-- question at a time and never reveal whether an answer was right.

create type public.assessment_dimension as enum (
  'concept_clarity', 'recall', 'comprehension', 'reasoning', 'application', 'independent_execution');

-- Common wrong ideas for a topic. Wrong options point at one of these.
create table public.misconceptions (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.topics (id) on delete cascade,
  code text not null check (code ~ '^[a-z0-9_]+$'),
  title text not null check (char_length(title) between 3 and 160),
  description text not null,
  status text not null default 'active' check (status in ('active', 'retired')),
  created_at timestamptz not null default now(),
  unique (topic_id, code)
);

create table public.questions (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.topics (id) on delete cascade,
  dimension public.assessment_dimension not null,
  difficulty smallint not null check (difficulty between 1 and 3),
  qtype text not null check (qtype in ('mcq', 'fraction')),
  prompt text not null check (char_length(prompt) between 5 and 600),
  options jsonb,
  -- draft: written by Claude, not yet checked by a teacher. approved: teacher reviewed.
  status text not null default 'draft' check (status in ('draft', 'approved', 'retired')),
  authored_by text not null check (authored_by in ('claude_draft', 'teacher', 'admin')),
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((qtype = 'mcq' and jsonb_typeof(options) = 'array' and jsonb_array_length(options) between 2 and 6)
      or (qtype = 'fraction' and options is null))
);
create index questions_topic_idx on public.questions (topic_id, status, dimension);
create trigger questions_updated before update on public.questions for each row execute function public.set_updated_at();

create table public.question_keys (
  question_id uuid primary key references public.questions (id) on delete cascade,
  -- mcq: the correct option id. fraction: the correct fraction, such as 2/3.
  correct text not null,
  -- mcq: {"optionId": "misconception_code"}. fraction: {"5/12": "misconception_code"}.
  wrong_answers jsonb not null default '{}'::jsonb,
  explanation text
);

create table public.assessments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  topic_id uuid not null references public.topics (id) on delete restrict,
  status text not null default 'in_progress' check (status in ('in_progress', 'completed')),
  -- Ordered question ids chosen when the assessment started.
  blueprint uuid[] not null,
  uses_unreviewed boolean not null,
  started_by uuid references public.profiles (id) on delete set null,
  started_at timestamptz not null default now(),
  completed_at timestamptz,
  updated_at timestamptz not null default now()
);
create index assessments_student_idx on public.assessments (student_id, started_at desc);
create unique index assessments_one_open on public.assessments (student_id, topic_id) where status = 'in_progress';
create trigger assessments_updated before update on public.assessments for each row execute function public.set_updated_at();

create table public.assessment_responses (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.assessments (id) on delete cascade,
  question_id uuid not null references public.questions (id) on delete restrict,
  answer text not null,
  is_correct boolean not null,
  misconception_id uuid references public.misconceptions (id) on delete set null,
  answered_at timestamptz not null default now(),
  unique (assessment_id, question_id)
);
create trigger responses_append_only before update or delete on public.assessment_responses for each row execute function public.reject_mutation();

create table public.assessment_results (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null unique references public.assessments (id) on delete cascade,
  student_id uuid not null references public.students (id) on delete cascade,
  topic_id uuid not null references public.topics (id) on delete restrict,
  items_answered smallint not null,
  -- Point estimate and a conservative range, 0 to 100.
  overall_score numeric(5, 1) not null,
  overall_low numeric(5, 1) not null,
  overall_high numeric(5, 1) not null,
  band text not null,
  band_low text not null,
  band_high text not null,
  evidence text not null check (evidence in ('insufficient', 'initial')),
  dimension_scores jsonb not null,
  misconceptions jsonb not null,
  uses_unreviewed boolean not null,
  config_versions jsonb not null,
  created_at timestamptz not null default now()
);
create index results_student_idx on public.assessment_results (student_id, created_at desc);
create trigger results_append_only before update or delete on public.assessment_results for each row execute function public.reject_mutation();

-- ---------- access ----------
alter table public.misconceptions enable row level security;
alter table public.questions enable row level security;
alter table public.question_keys enable row level security;
alter table public.assessments enable row level security;
alter table public.assessment_responses enable row level security;
alter table public.assessment_results enable row level security;

create policy misconceptions_admin on public.misconceptions for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy questions_admin on public.questions for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy question_keys_admin on public.question_keys for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy responses_admin_select on public.assessment_responses for select to authenticated
  using (public.is_admin());
create policy assessments_select on public.assessments for select to authenticated
  using (public.can_view_student(student_id, public.topic_subject(topic_id)));
create policy results_select on public.assessment_results for select to authenticated
  using (public.can_view_student(student_id, public.topic_subject(topic_id)));

-- New tables get Supabase's default grants; take them back, then allow only what RLS governs.
revoke all on public.misconceptions, public.questions, public.question_keys, public.assessments,
  public.assessment_responses, public.assessment_results from anon;
revoke insert, update, delete on public.assessments, public.assessment_responses, public.assessment_results from authenticated;

-- ---------- configuration ----------
insert into public.app_config (key, version, value) values
  ('assessment.allow_unreviewed_questions', 1, 'true'),
  ('scoring.interval', 1, '{"z":1.645}');

-- ---------- helpers (internal, not callable by users) ----------
create or replace function public.frac_norm(p text) returns bigint[]
language plpgsql immutable set search_path = '' as $$
declare m text[];
begin
  m := regexp_match(btrim(p), '^(-?\d{1,9})\s*/\s*(\d{1,9})$');
  if m is not null then
    if m[2]::bigint = 0 then return null; end if;
    return array[m[1]::bigint, m[2]::bigint];
  end if;
  m := regexp_match(btrim(p), '^(-?\d{1,9})$');
  if m is not null then return array[m[1]::bigint, 1]; end if;
  return null;
end $$;

create or replace function public.frac_eq(a text, b text) returns boolean
language plpgsql immutable set search_path = '' as $$
declare x bigint[]; y bigint[];
begin
  x := public.frac_norm(a);
  y := public.frac_norm(b);
  return x is not null and y is not null and x[1] * y[2] = y[1] * x[2];
end $$;

create or replace function public.band_for(p_score numeric, p_bands jsonb) returns text
language sql immutable set search_path = '' as $$
  select b->>'label'
  from jsonb_array_elements(p_bands) b
  where round(p_score) between (b->>'min')::numeric and (b->>'max')::numeric
  limit 1
$$;

create or replace function public.config_value(p_key text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select value from public.app_config_current where key = p_key
$$;

-- ---------- RPCs ----------
-- Start (or resume) an assessment on a topic the student has registered.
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
    where q.topic_id = p_topic and (q.status = 'approved' or (v_allow and q.status = 'draft'))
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

-- The next unanswered question, with no answer key and no feedback.
create or replace function public.next_question(p_assessment uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a public.assessments%rowtype;
  v_q public.questions%rowtype;
  v_done int;
begin
  select * into a from public.assessments where id = p_assessment;
  if not found or not public.can_act_for_student(a.student_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select count(*) into v_done from public.assessment_responses where assessment_id = p_assessment;
  if a.status <> 'in_progress' or v_done >= array_length(a.blueprint, 1) then
    return jsonb_build_object('done', true, 'answered', v_done, 'total', array_length(a.blueprint, 1));
  end if;
  select q.* into v_q from unnest(a.blueprint) with ordinality as b(qid, ord)
    join public.questions q on q.id = b.qid
    where not exists (select 1 from public.assessment_responses r where r.assessment_id = p_assessment and r.question_id = b.qid)
    order by b.ord limit 1;
  return jsonb_build_object(
    'done', false, 'answered', v_done, 'total', array_length(a.blueprint, 1),
    'question', jsonb_build_object('id', v_q.id, 'prompt', v_q.prompt, 'qtype', v_q.qtype, 'options', v_q.options));
end $$;

-- Record one answer. Correctness is decided here and is not returned.
create or replace function public.submit_answer(p_assessment uuid, p_question uuid, p_answer text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a public.assessments%rowtype;
  q public.questions%rowtype;
  k public.question_keys%rowtype;
  v_correct boolean;
  v_code text;
  v_mis uuid;
  v_ans text := btrim(coalesce(p_answer, ''));
  v_n int;
  w record;
begin
  select * into a from public.assessments where id = p_assessment;
  if not found or not public.can_act_for_student(a.student_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if a.status <> 'in_progress' then
    raise exception 'this assessment is finished' using errcode = '22023';
  end if;
  if not (p_question = any (a.blueprint)) then
    raise exception 'question is not part of this assessment' using errcode = '22023';
  end if;
  if exists (select 1 from public.assessment_responses where assessment_id = p_assessment and question_id = p_question) then
    raise exception 'this question is already answered' using errcode = '22023';
  end if;
  select * into q from public.questions where id = p_question;
  select * into k from public.question_keys where question_id = p_question;

  if q.qtype = 'mcq' then
    if not exists (select 1 from jsonb_array_elements(q.options) o where o->>'id' = v_ans) then
      raise exception 'choose one of the options' using errcode = '22023';
    end if;
    v_correct := v_ans = k.correct;
    if not v_correct then v_code := k.wrong_answers->>v_ans; end if;
  else
    if public.frac_norm(v_ans) is null then
      raise exception 'enter a fraction such as 3/4 or a whole number' using errcode = '22023';
    end if;
    v_correct := public.frac_eq(v_ans, k.correct);
    if not v_correct then
      for w in select key, value from jsonb_each_text(k.wrong_answers) loop
        if public.frac_eq(v_ans, w.key) then v_code := w.value; exit; end if;
      end loop;
    end if;
  end if;
  if v_code is not null then
    select id into v_mis from public.misconceptions where topic_id = q.topic_id and code = v_code;
  end if;
  insert into public.assessment_responses (assessment_id, question_id, answer, is_correct, misconception_id)
  values (p_assessment, p_question, left(v_ans, 40), v_correct, v_mis);
  select count(*) into v_n from public.assessment_responses where assessment_id = p_assessment;
  return jsonb_build_object('answered', v_n, 'total', array_length(a.blueprint, 1));
end $$;

-- Score a finished assessment. Weights, bands and the interval come from configuration.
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
  v_tw numeric := 0; v_est numeric := 0; v_lo numeric := 0; v_hi numeric := 0;
  v_score numeric; v_low numeric; v_high numeric; v_items int; v_mis jsonb; v_res uuid;
begin
  select * into a from public.assessments where id = p_assessment;
  if not found or not public.can_act_for_student(a.student_id) then
    raise exception 'not allowed' using errcode = '42501';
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
      v_lo := v_lo + v_w * greatest(0, ctr - half) * 100;
      v_hi := v_hi + v_w * least(1, ctr + half) * 100;
    end if;
  end loop;
  v_score := round(v_est / v_tw, 1);
  v_low := round(v_lo / v_tw, 1);
  v_high := round(v_hi / v_tw, 1);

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
  update public.assessments set status = 'completed', completed_at = now() where id = p_assessment;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'assessment.completed', 'assessments', p_assessment);
  return v_res;
end $$;

-- ---------- function privileges ----------
revoke execute on function public.frac_norm(text), public.frac_eq(text, text), public.band_for(numeric, jsonb),
  public.config_value(text), public.start_assessment(uuid, uuid), public.next_question(uuid),
  public.submit_answer(uuid, uuid, text), public.finish_assessment(uuid)
  from public, anon, authenticated;
grant execute on function public.start_assessment(uuid, uuid), public.next_question(uuid),
  public.submit_answer(uuid, uuid, text), public.finish_assessment(uuid) to authenticated;
