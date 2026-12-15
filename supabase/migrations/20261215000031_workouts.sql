-- M3: playing the workouts. Assignments, attempts, responses and hints, with marking done by fixed rules on the server.
-- Practice results never change a student's diagnostic profile; only a valid reassessment does.

insert into public.app_config (key, version, value) values
  ('workout.hint_credit', 1, '[1, 0.5, 0.25, 0]'),
  ('workout.allow_unreviewed', 1, 'true');

create table public.workout_assignments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  content_id uuid not null references public.content_items (id) on delete restrict,
  content_version integer not null,
  reason text not null default 'manual' check (reason in ('manual', 'sprint', 'recommended')),
  status text not null default 'open' check (status in ('open', 'done')),
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);
create index workout_assignments_student_idx on public.workout_assignments (student_id, created_at desc);

create table public.workout_attempts (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.workout_assignments (id) on delete cascade,
  student_id uuid not null references public.students (id) on delete cascade,
  content_id uuid not null references public.content_items (id) on delete restrict,
  content_version integer not null,
  status text not null default 'in_progress' check (status in ('in_progress', 'completed')),
  started_at timestamptz not null default now(),
  completed_at timestamptz,
  summary jsonb
);
create unique index workout_attempt_open on public.workout_attempts (student_id, content_id) where status = 'in_progress';

create table public.workout_responses (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.workout_attempts (id) on delete cascade,
  step_id text not null,
  try_no integer not null check (try_no > 0),
  answer jsonb not null,
  correct boolean not null,
  marks numeric(6, 3) not null check (marks >= 0),
  hints_used integer not null default 0,
  answered_at timestamptz not null default now(),
  unique (attempt_id, step_id, try_no)
);
create trigger workout_responses_append_only before update or delete on public.workout_responses for each row execute function public.reject_mutation();

create table public.hint_interactions (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.workout_attempts (id) on delete cascade,
  step_id text not null,
  level integer not null check (level > 0),
  opened_at timestamptz not null default now(),
  unique (attempt_id, step_id, level)
);
create trigger hint_interactions_append_only before update or delete on public.hint_interactions for each row execute function public.reject_mutation();

alter table public.workout_assignments enable row level security;
alter table public.workout_attempts enable row level security;
alter table public.workout_responses enable row level security;
alter table public.hint_interactions enable row level security;
-- Families read through the functions below. Admins can audit every row.
create policy workout_assignments_admin on public.workout_assignments for select to authenticated using (public.is_admin());
create policy workout_attempts_admin on public.workout_attempts for select to authenticated using (public.is_admin());
create policy workout_responses_admin on public.workout_responses for select to authenticated using (public.is_admin());
create policy hint_interactions_admin on public.hint_interactions for select to authenticated using (public.is_admin());
revoke all on public.workout_assignments, public.workout_attempts, public.workout_responses, public.hint_interactions from anon;
revoke insert, update, delete on public.workout_assignments, public.workout_attempts, public.workout_responses, public.hint_interactions from authenticated;

-- ---------- internal helpers ----------
create function public.wk_steps(p_attempt uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select r.steps from public.workout_attempts a
    join public.content_rubrics r on r.content_id = a.content_id and r.version = a.content_version
    where a.id = p_attempt
$$;

create function public.wk_is_correct(p_attempt uuid, p_step text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(bool_or(correct), false) from public.workout_responses where attempt_id = p_attempt and step_id = p_step
$$;

create function public.wk_visible(p_attempt uuid, p_step jsonb) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare s text := p_step->'show_if'->>'step'; want boolean := coalesce((p_step->'show_if'->>'correct')::boolean, true);
begin
  if s is null then return true; end if;
  if not exists (select 1 from public.workout_responses where attempt_id = p_attempt and step_id = s) then return false; end if;
  return public.wk_is_correct(p_attempt, s) = want;
end $$;

create function public.wk_unlocked(p_attempt uuid, p_step jsonb) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_step->>'requires' is null or public.wk_is_correct(p_attempt, p_step->>'requires')
$$;

create function public.wk_resolved(p_attempt uuid, p_step jsonb) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.wk_is_correct(p_attempt, p_step->>'id')
      or (not coalesce((p_step->>'retry')::boolean, false)
          and exists (select 1 from public.workout_responses where attempt_id = p_attempt and step_id = p_step->>'id'))
$$;

-- Marks one step. Returns correct, base marks (before hint credit) and a detail object for feedback.
create function public.wk_mark(p_step jsonb, p_answer jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  a jsonb := p_step->'answer';
  v_max numeric := (p_step->>'marks')::numeric;
  v_ok boolean;
  v_idx int[]; v_want int[];
  v_missed int; v_wrong int; v_unit boolean;
begin
  case a->>'type'
    when 'mcq', 'fraction', 'text' then
      v_ok := public.cog_mark_step(jsonb_build_object('marks', v_max, 'answer', a), p_answer->>'v') >= v_max;
      return jsonb_build_object('correct', v_ok, 'marks', public.cog_mark_step(jsonb_build_object('marks', v_max, 'answer', a), p_answer->>'v'));
    when 'span' then
      v_ok := (p_answer->>'idx') is not null and (p_answer->>'idx') = (a->>'correct');
      return jsonb_build_object('correct', v_ok, 'marks', case when v_ok then v_max else 0 end);
    when 'index_set' then
      select coalesce(array_agg(x::int order by x::int), '{}') into v_idx from jsonb_array_elements_text(coalesce(p_answer->'idx', '[]')) x;
      select coalesce(array_agg(x::int order by x::int), '{}') into v_want from jsonb_array_elements_text(a->'correct') x;
      v_missed := (select count(*) from unnest(v_want) w where w <> all (v_idx));
      v_wrong := (select count(*) from unnest(v_idx) i where i <> all (v_want));
      v_unit := (a->>'unit') is null or (p_answer->>'unit') = (a->>'unit');
      v_ok := v_missed = 0 and v_wrong = 0 and v_unit;
      return jsonb_build_object('correct', v_ok, 'marks', case when v_ok then v_max else 0 end,
        'missed', v_missed, 'wrong', v_wrong, 'unit_ok', v_unit);
    else
      return jsonb_build_object('correct', false, 'marks', 0);
  end case;
end $$;

-- ---------- what a student can play ----------
create function public.wk_available(p_student uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_allow boolean := coalesce((public.config_value('workout.allow_unreviewed'))::boolean, false);
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'content_id', ci.id, 'title', ci.title, 'template', ci.template_code, 'template_name', t.name,
      'parameter', ci.parameter_code, 'difficulty', ci.difficulty, 'minutes', round(t.default_seconds / 60.0),
      'topic', tp.title, 'unreviewed', ci.approved_version is null,
      'open_attempt', (select a.id from public.workout_attempts a where a.student_id = p_student and a.content_id = ci.id and a.status = 'in_progress')
    ) order by ci.parameter_code, ci.title)
    from public.content_items ci
    join public.workout_templates t on t.code = ci.template_code
    join public.topics tp on tp.id = ci.topic_id
    where exists (select 1 from public.student_topics st where st.student_id = p_student and st.topic_id = ci.topic_id)
      and ci.approval_route <> 'realtime'
      and (ci.approved_version is not null or (v_allow and ci.status in ('draft', 'in_review')))
  ), '[]'::jsonb);
end $$;

create function public.wk_start(p_student uuid, p_content uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  c public.content_items;
  v_allow boolean := coalesce((public.config_value('workout.allow_unreviewed'))::boolean, false);
  v_ver integer; v_asg uuid; v_att uuid;
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  if not exists (select 1 from public.students where id = p_student and consent_status = 'granted') then
    raise exception 'a parent must link and give consent before an assessment can start' using errcode = '42501';
  end if;
  select * into c from public.content_items where id = p_content;
  if not found or c.approval_route = 'realtime' then raise exception 'this workout is not available' using errcode = '22023'; end if;
  if not exists (select 1 from public.student_topics where student_id = p_student and topic_id = c.topic_id) then
    raise exception 'register this topic first' using errcode = '22023';
  end if;
  v_ver := coalesce(c.approved_version, case when v_allow and c.status in ('draft', 'in_review') then c.current_version end);
  if v_ver is null then raise exception 'this workout is not available' using errcode = '22023'; end if;
  select id into v_att from public.workout_attempts where student_id = p_student and content_id = p_content and status = 'in_progress';
  if v_att is not null then return v_att; end if;
  insert into public.workout_assignments (student_id, content_id, content_version, created_by) values (p_student, p_content, v_ver, auth.uid()) returning id into v_asg;
  insert into public.workout_attempts (assignment_id, student_id, content_id, content_version) values (v_asg, p_student, p_content, v_ver) returning id into v_att;
  return v_att;
end $$;

-- The play screen: content shown to the student with no answer keys.
create function public.wk_view(p_attempt uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  a public.workout_attempts; c public.content_items; b public.content_versions; steps jsonb; s jsonb;
  out jsonb := '[]'::jsonb; st text; hints int; levels int;
  ladder jsonb;
begin
  select * into a from public.workout_attempts where id = p_attempt;
  if not found or not public.can_act_for_student(a.student_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  select * into c from public.content_items where id = a.content_id;
  select * into b from public.content_versions where content_id = a.content_id and version = a.content_version;
  select r.steps, r.hint_ladder into steps, ladder from public.content_rubrics r where r.content_id = a.content_id and r.version = a.content_version;
  for s in select x from jsonb_array_elements(steps) x loop
    continue when not public.wk_visible(p_attempt, s);
    st := case when public.wk_resolved(p_attempt, s) then 'done' when public.wk_unlocked(p_attempt, s) then 'open' else 'locked' end;
    hints := (select count(*) from public.hint_interactions where attempt_id = p_attempt and step_id = s->>'id');
    levels := coalesce((select jsonb_array_length(h->'levels') from jsonb_array_elements(ladder) h where h->>'step' = s->>'id'), 0);
    out := out || jsonb_build_object(
      'id', s->>'id', 'text', s->>'text', 'type', s->'answer'->>'type', 'state', st,
      'options', case when s->'answer'->>'type' = 'mcq' then (select jsonb_agg(jsonb_build_object('id', o->>'id', 'text', o->>'text')) from jsonb_array_elements(s->'answer'->'options') o) end,
      'units', case when s->'answer'->>'type' = 'index_set' then b.body->'play'->'units' end,
      'correct', case when st <> 'locked' and exists (select 1 from public.workout_responses where attempt_id = p_attempt and step_id = s->>'id') then public.wk_is_correct(p_attempt, s->>'id') end,
      'hints_open', hints, 'hints_total', levels,
      'hint_texts', (select coalesce(jsonb_agg(h->'levels'->(hi.level - 1) order by hi.level), '[]'::jsonb)
                       from public.hint_interactions hi, jsonb_array_elements(ladder) h
                       where hi.attempt_id = p_attempt and hi.step_id = s->>'id' and h->>'step' = s->>'id'));
  end loop;
  return jsonb_build_object('attempt', p_attempt, 'status', a.status, 'title', c.title, 'template', c.template_code,
    'parameter', c.parameter_code, 'unreviewed', c.approved_version is null, 'play', b.body->'play', 'steps', out, 'summary', a.summary);
end $$;

create function public.wk_answer(p_attempt uuid, p_step text, p_answer jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a public.workout_attempts; s jsonb; m jsonb; v_try int; v_hints int; v_credit jsonb; v_factor numeric; v_marks numeric; fb jsonb;
begin
  select * into a from public.workout_attempts where id = p_attempt for update;
  if not found or not public.can_act_for_student(a.student_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  if a.status <> 'in_progress' then raise exception 'this workout is finished' using errcode = '22023'; end if;
  select x into s from jsonb_array_elements(public.wk_steps(p_attempt)) x where x->>'id' = p_step;
  if s is null or not public.wk_visible(p_attempt, s) or not public.wk_unlocked(p_attempt, s) then
    raise exception 'this step is not open yet' using errcode = '22023';
  end if;
  if public.wk_resolved(p_attempt, s) then raise exception 'already answered' using errcode = '22023'; end if;
  v_try := 1 + (select count(*) from public.workout_responses where attempt_id = p_attempt and step_id = p_step);
  v_hints := (select count(*) from public.hint_interactions where attempt_id = p_attempt and step_id = p_step);
  v_credit := public.config_value('workout.hint_credit');
  v_factor := (v_credit->>least(v_hints, jsonb_array_length(v_credit) - 1))::numeric;
  m := public.wk_mark(s, p_answer);
  -- Only the first try earns marks; a retry can still unlock the next step.
  v_marks := case when v_try = 1 then (m->>'marks')::numeric * v_factor else 0 end;
  insert into public.workout_responses (attempt_id, step_id, try_no, answer, correct, marks, hints_used)
  values (p_attempt, p_step, v_try, p_answer, (m->>'correct')::boolean, v_marks, v_hints);
  fb := s->'answer'->'feedback';
  return jsonb_build_object('correct', (m->>'correct')::boolean, 'detail', m - 'marks' - 'correct',
    'feedback', case when (m->>'correct')::boolean then fb->>'right' else fb->>'wrong' end,
    'reveal', case when not (m->>'correct')::boolean and not coalesce((s->>'retry')::boolean, false) then fb->>'reveal' end);
end $$;

create function public.wk_hint(p_attempt uuid, p_step text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a public.workout_attempts; s jsonb; lad jsonb; v_level int; v_levels jsonb;
begin
  select * into a from public.workout_attempts where id = p_attempt for update;
  if not found or not public.can_act_for_student(a.student_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  if a.status <> 'in_progress' then raise exception 'this workout is finished' using errcode = '22023'; end if;
  select x into s from jsonb_array_elements(public.wk_steps(p_attempt)) x where x->>'id' = p_step;
  if s is null or not public.wk_visible(p_attempt, s) or not public.wk_unlocked(p_attempt, s) or public.wk_resolved(p_attempt, s) then
    raise exception 'no hint here' using errcode = '22023';
  end if;
  select r.hint_ladder into lad from public.content_rubrics r where r.content_id = a.content_id and r.version = a.content_version;
  select h->'levels' into v_levels from jsonb_array_elements(lad) h where h->>'step' = p_step;
  v_level := 1 + (select count(*) from public.hint_interactions where attempt_id = p_attempt and step_id = p_step);
  if v_levels is null or v_level > jsonb_array_length(v_levels) then raise exception 'no more hints' using errcode = '22023'; end if;
  insert into public.hint_interactions (attempt_id, step_id, level) values (p_attempt, p_step, v_level);
  return jsonb_build_object('level', v_level, 'text', v_levels->>(v_level - 1), 'remaining', jsonb_array_length(v_levels) - v_level);
end $$;

-- Independence: the share of the possible marks earned on first tries with no hint used. Practice only; no profile change.
create function public.wk_finish(p_attempt uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a public.workout_attempts; s jsonb; v_max numeric := 0; v_marks numeric; v_indep numeric := 0; v_hints int; sum_ jsonb;
begin
  select * into a from public.workout_attempts where id = p_attempt for update;
  if not found or not public.can_act_for_student(a.student_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  if a.status = 'completed' then return a.summary; end if;
  for s in select x from jsonb_array_elements(public.wk_steps(p_attempt)) x loop
    if public.wk_visible(p_attempt, s) and not public.wk_resolved(p_attempt, s) then
      raise exception 'answer every step first' using errcode = '22023';
    end if;
    if s->'show_if' is null then
      v_max := v_max + (s->>'marks')::numeric;
      -- Independent marks: main steps only, first try, no hint. Guided help steps never count as independent.
      v_indep := v_indep + coalesce((select sum(marks) from public.workout_responses
        where attempt_id = p_attempt and step_id = s->>'id' and try_no = 1 and hints_used = 0), 0);
    end if;
  end loop;
  select coalesce(sum(marks), 0) into v_marks from public.workout_responses where attempt_id = p_attempt and try_no = 1;
  v_hints := (select count(*) from public.hint_interactions where attempt_id = p_attempt);
  sum_ := jsonb_build_object('marks', v_marks, 'max_marks', v_max, 'percent', round(100 * v_marks / v_max, 1),
    'independent_percent', round(100 * v_indep / v_max, 1), 'hints_used', v_hints,
    'steps_correct', (select count(*) from public.workout_responses where attempt_id = p_attempt and try_no = 1 and correct),
    'note', 'Practice result. It does not change the student''s profile.');
  update public.workout_attempts set status = 'completed', completed_at = now(), summary = sum_ where id = p_attempt;
  update public.workout_assignments set status = 'done' where id = a.assignment_id;
  return sum_;
end $$;

revoke execute on function public.wk_steps(uuid), public.wk_is_correct(uuid, text), public.wk_visible(uuid, jsonb),
  public.wk_unlocked(uuid, jsonb), public.wk_resolved(uuid, jsonb), public.wk_mark(jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.wk_available(uuid), public.wk_start(uuid, uuid), public.wk_view(uuid), public.wk_answer(uuid, text, jsonb),
  public.wk_hint(uuid, text), public.wk_finish(uuid) from public, anon;
grant execute on function public.wk_available(uuid), public.wk_start(uuid, uuid), public.wk_view(uuid), public.wk_answer(uuid, text, jsonb),
  public.wk_hint(uuid, text), public.wk_finish(uuid) to authenticated;

-- ---------- first three drafts for the pilot topic ----------
create temp table pilot_topic as
  select t.id from public.topics t join public.chapters c on c.id = t.chapter_id join public.classes cl on cl.id = c.class_id
  where t.title = 'Multiplying two fractions' and t.is_custom = false and cl.level = 7 limit 1;

do $seed$
declare v_id uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;

  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  select 'sniper_mode', 'P5', id, 'foundation', 'Milk, eggs and a jug: filter the noise' from pilot_topic returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"parts":[{"t":"A recipe needs "},{"t":"3/4 cup of milk","pick":true},{"t":" for one batch. Meera has "},{"t":"5 cups of milk","pick":true},{"t":", "},{"t":"12 eggs","pick":true},{"t":" and a "},{"t":"2 litre jug","pick":true},{"t":". She wants to make "},{"t":"2/3 of a batch","pick":true},{"t":". "},{"t":"How much milk does she need?","pick":true}],"units":["cups","litres","eggs"]},"expected_answer":"1/2 cup"}$b$::jsonb, 'human', 'seed-sniper-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"read","text":"Tap the parts that do not help, then pick the unit of the answer.","marks":2,"retry":true,"answer":{"type":"index_set","correct":[3,5,7],"unit":"cups","feedback":{"right":"Clean reading. You kept the two numbers that matter.","wrong":"Not quite yet. Check which numbers the question really needs, and which unit it asks for."}}},
      {"id":"solve","text":"How much milk does Meera need? Write a fraction of a cup.","marks":2,"requires":"read","answer":{"type":"fraction","correct":"1/2","feedback":{"right":"2/3 of 3/4 is 1/2 cup.","wrong":"Multiply the two numbers you kept: 2/3 and 3/4.","reveal":"2/3 × 3/4 = 6/12 = 1/2 cup."}}}]$r$::jsonb, '[]'::jsonb);

  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  select 'mythbuster', 'P2', id, 'foundation', 'Spot the glitch: multiplying makes bigger' from pilot_topic returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"parts":[{"t":"Riya says: “"},{"t":"Multiplying always makes a number bigger","pick":true},{"t":", so 1/2 × 1/4","pick":true},{"t":" must be bigger than 1/2.”","pick":true}]},"expected_answer":"1/8, which is smaller than 1/2"}$b$::jsonb, 'human', 'seed-myth-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"phrase","text":"Tap the phrase that is the glitch.","marks":1,"retry":true,"answer":{"type":"span","correct":"1","feedback":{"right":"That is the faulty rule.","wrong":"That part is fine. Look at the general rule being claimed."}}},
      {"id":"reason","text":"Why is that phrase wrong?","marks":1,"requires":"phrase","retry":true,"answer":{"type":"mcq","options":[{"id":"a","text":"Multiplying by a fraction less than 1 gives a smaller number"},{"id":"b","text":"Multiplying only works with whole numbers"},{"id":"c","text":"The denominators are added when you multiply"}],"correct":"a","feedback":{"right":"Yes. Taking a part of a part is smaller.","wrong":"Not that one. Try it with 1/2 × 1/4 and see what happens."}}},
      {"id":"patch","text":"Patch the glitch: what is 1/2 × 1/4?","marks":1,"requires":"reason","answer":{"type":"fraction","correct":"1/8","feedback":{"right":"1/8 is smaller than 1/2. Glitch patched.","wrong":"Multiply the tops, then the bottoms.","reveal":"1/2 × 1/4 = 1/8, which is smaller than 1/2."}}}]$r$::jsonb, '[]'::jsonb);

  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  select 'unscaffold_ladder', 'P6', id, 'challenge', 'Savings: book then pen' from pilot_topic returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"problem":"Ravi spends 1/3 of his savings on a book. He then spends 2/5 of what is left on a pen. What fraction of his savings is still left?"},"expected_answer":"2/5"}$b$::jsonb, 'human', 'seed-ladder-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder, success_criteria) values (v_id, 1,
    $r$[{"id":"final","text":"Try it on your own. Give only your final answer.","marks":3,"answer":{"type":"fraction","correct":"2/5","feedback":{"right":"Solved on your own.","wrong":"Not yet. The steps are now open, one at a time, with hints."}}},
      {"id":"a","text":"What fraction of his savings is left after the book?","marks":1,"show_if":{"step":"final","correct":false},"answer":{"type":"fraction","correct":"2/3","feedback":{"right":"Right: 1 − 1/3 = 2/3.","wrong":"Think of all the savings as 1, then take away the book.","reveal":"1 − 1/3 = 2/3."}}},
      {"id":"b","text":"What fraction of his savings did the pen cost?","marks":0.5,"show_if":{"step":"final","correct":false},"requires":"a","answer":{"type":"fraction","correct":"4/15","feedback":{"right":"Right: 2/5 × 2/3 = 4/15.","wrong":"The pen is 2/5 of what was left, not of all the savings.","reveal":"2/5 × 2/3 = 4/15."}}},
      {"id":"c","text":"So what fraction of his savings is still left?","marks":0.5,"show_if":{"step":"final","correct":false},"requires":"b","answer":{"type":"fraction","correct":"2/5","feedback":{"right":"Right: 2/3 − 4/15 = 6/15 = 2/5.","wrong":"Take the pen away from what was left after the book.","reveal":"2/3 − 4/15 = 10/15 − 4/15 = 2/5."}}}]$r$::jsonb,
    $h$[{"step":"final","levels":["Split it into two purchases, one after the other.","Work out what is left after the book first."]},
        {"step":"a","levels":["Think of all the savings as 1.","1 − 1/3 = ?"]},
        {"step":"b","levels":["The pen is 2/5 of what was left, not of the whole.","Multiply 2/5 by the fraction that was left."]},
        {"step":"c","levels":["Subtract the pen from what was left.","2/3 − 4/15, with the same bottom number."]}]$h$::jsonb,
    '{"note":"Guided steps can earn at most 2 of the 3 marks; the last mark is for solving without the steps."}');
end $seed$;
drop table pilot_topic;
