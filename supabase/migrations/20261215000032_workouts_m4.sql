-- M4: order, recall and branching-choice step types for Domino Chain, Brain Dump and Mission Simulator.

create or replace function public.wk_visible(p_attempt uuid, p_step jsonb) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare
  s text := p_step->'show_if'->>'step';
  want boolean := coalesce((p_step->'show_if'->>'correct')::boolean, true);
  ch jsonb := p_step->'show_if'->'chose';
  v_last text;
begin
  if s is null then return true; end if;
  if not exists (select 1 from public.workout_responses where attempt_id = p_attempt and step_id = s) then return false; end if;
  if ch is not null then
    select answer->>'v' into v_last from public.workout_responses where attempt_id = p_attempt and step_id = s order by try_no desc limit 1;
    if v_last is null then return false; end if;
    return case when jsonb_typeof(ch) = 'array' then ch ? v_last else ch = to_jsonb(v_last) end;
  end if;
  return public.wk_is_correct(p_attempt, s) = want;
end $$;

create or replace function public.wk_mark(p_step jsonb, p_answer jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  a jsonb := p_step->'answer';
  v_max numeric := (p_step->>'marks')::numeric;
  v_ok boolean;
  v_idx int[]; v_want int[];
  v_missed int; v_wrong int; v_unit boolean;
  opt jsonb; v_credit numeric; v_ids text[]; v_ord text[]; v_n int; v_hit int; v_txt text; g jsonb; v_total int; v_found int := 0; v_miss jsonb := '[]'::jsonb; v_ratio numeric;
begin
  -- Multiple choice where each option carries its own credit and consequence (Mission Simulator).
  if a->>'type' = 'mcq' and exists (select 1 from jsonb_array_elements(a->'options') o where o ? 'credit') then
    select o into opt from jsonb_array_elements(a->'options') o where o->>'id' = p_answer->>'v';
    v_credit := coalesce((opt->>'credit')::numeric, 0);
    return jsonb_build_object('correct', v_credit >= 1, 'marks', round(v_max * v_credit, 3), 'option_feedback', opt->>'feedback');
  end if;
  if a->>'type' = 'order' then
    select coalesce(array_agg(x order by o), '{}') into v_ids from jsonb_array_elements_text(coalesce(p_answer->'order', '[]')) with ordinality t(x, o);
    select array_agg(x order by o) into v_ord from jsonb_array_elements_text(a->'correct') with ordinality t(x, o);
    v_n := coalesce(array_length(v_ord, 1), 0);
    select count(*) into v_hit from generate_series(1, v_n) i where v_ids[i] = v_ord[i];
    return jsonb_build_object('correct', v_ids = v_ord, 'marks', round(v_max * v_hit / greatest(v_n, 1), 3), 'in_place', v_hit, 'total', v_n);
  end if;
  if a->>'type' = 'recall' then
    v_txt := lower(coalesce(p_answer->>'v', ''));
    v_total := jsonb_array_length(a->'groups');
    for g in select x from jsonb_array_elements(a->'groups') x loop
      if exists (select 1 from jsonb_array_elements_text(g) term where position(lower(term) in v_txt) > 0) then v_found := v_found + 1;
      else v_miss := v_miss || to_jsonb(g->>0);
      end if;
    end loop;
    v_ratio := v_found::numeric / greatest(v_total, 1);
    return jsonb_build_object('correct', v_ratio >= coalesce((a->>'pass')::numeric, 1), 'marks', round(v_max * v_ratio, 3),
      'matched', v_found, 'total', v_total, 'missed_terms', v_miss);
  end if;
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

create or replace function public.wk_view(p_attempt uuid) returns jsonb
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
      'options', case when s->'answer'->>'type' in ('mcq', 'order') then (select jsonb_agg(jsonb_build_object('id', o->>'id', 'text', o->>'text')) from jsonb_array_elements(s->'answer'->'options') o) end,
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

create or replace function public.wk_answer(p_attempt uuid, p_step text, p_answer jsonb) returns jsonb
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
  return jsonb_build_object('correct', (m->>'correct')::boolean, 'detail', m - 'marks' - 'correct' - 'option_feedback',
    'feedback', coalesce(m->>'option_feedback', case when (m->>'correct')::boolean then fb->>'right' else fb->>'wrong' end),
    'reveal', case when not (m->>'correct')::boolean and not coalesce((s->>'retry')::boolean, false) then fb->>'reveal' end);
end $$;

create or replace function public.wk_finish(p_attempt uuid) returns jsonb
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
    if public.wk_visible(p_attempt, s) and (s->'show_if' is null or (s->'show_if') ? 'chose') then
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


create temp table pilot_topic as
  select t.id from public.topics t join public.chapters c on c.id = t.chapter_id join public.classes cl on cl.id = c.class_id
  where t.title = 'Multiplying two fractions' and t.is_custom = false and cl.level = 7 limit 1;

do $seed$
declare v_id uuid;
begin
  if not exists (select 1 from pilot_topic) then return; end if;

  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  select 'domino_chain', 'P3', id, 'foundation', 'Domino chain: 2/3 of 3/4' from pilot_topic returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"problem":"A tray holds 3/4 of a cake. Rohan eats 2/3 of what is on the tray. Build the chain of steps that finds the part of a whole cake he ate."},"expected_answer":"1/2"}$b$::jsonb, 'human', 'seed-domino-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"chain","text":"Put the tiles in the right order, first step at the top.","marks":3,"retry":true,"answer":{"type":"order","options":[{"id":"t4","text":"Write 6/12 as the product"},{"id":"t2","text":"Multiply the tops: 2 × 3 = 6"},{"id":"t5","text":"Simplify 6/12 to 1/2"},{"id":"t1","text":"Write the problem: 2/3 × 3/4"},{"id":"t3","text":"Multiply the bottoms: 3 × 4 = 12"}],"correct":["t1","t2","t3","t4","t5"],"feedback":{"right":"The chain holds. Every step leads to the next.","wrong":"The chain breaks. Check which step must come before the one that uses its result."}}},
      {"id":"why","text":"Why do we simplify 6/12 at the end?","marks":1,"requires":"chain","retry":true,"answer":{"type":"mcq","options":[{"id":"a","text":"It gives the same amount in its simplest form"},{"id":"b","text":"It makes the answer bigger"},{"id":"c","text":"Because the bottom must always be 10"}],"correct":"a","feedback":{"right":"Yes. 6/12 and 1/2 are the same amount.","wrong":"Think about whether 6/12 and 1/2 are the same amount."}}}]$r$::jsonb,
    '[{"step":"chain","levels":["Which step tells you what the problem is? That goes first.","You need both 6 and 12 before you can write 6/12."]}]'::jsonb);

  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  select 'brain_dump', 'P1', id, 'foundation', '60-second brain dump: multiplying fractions' from pilot_topic returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"problem":"You have 60 seconds. Without looking anywhere, type every word or fact you remember about multiplying fractions. Separate them with commas."},"timer_seconds":60,"expected_answer":"numerator, denominator, product, simplest form, common factor, mixed number"}$b$::jsonb, 'human', 'seed-dump-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"dump","text":"Type what you remember. Use commas between items.","marks":4,"answer":{"type":"recall","pass":0.6,"groups":[["numerator","numerators"],["denominator","denominators"],["product"],["simplest form","simplify","lowest terms","reduce"],["common factor","hcf","gcf"],["mixed number","improper fraction"]],"feedback":{"right":"Strong recall. Most of the key terms came back.","wrong":"Some key terms did not come back yet. They are listed so you can see them once, then try again another day."}}}]$r$::jsonb, '[]'::jsonb);

  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  select 'mission_simulator', 'P4', id, 'challenge', 'Juice stall mission' from pilot_topic returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"problem":"You run a juice stall. One jug needs 3/4 litre of juice. A customer wants only 2/3 of a jug for a small party. Decide how to work out the juice you must pour."},"expected_answer":"1/2 litre"}$b$::jsonb, 'human', 'seed-mission-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"plan","text":"How will you work out the juice for 2/3 of a jug?","marks":2,"answer":{"type":"mcq","options":[{"id":"a","credit":0,"text":"Add 3/4 and 2/3","feedback":"Adding would give more than one whole jug. The customer wants only part of a jug."},{"id":"b","credit":1,"text":"Multiply 3/4 by 2/3","feedback":"Right. A part of a jug is a fraction of 3/4 litre, so you multiply."},{"id":"c","credit":0,"text":"Divide 3/4 by 2/3","feedback":"Dividing asks how many 2/3s fit in 3/4. Here you want 2/3 of the 3/4."}]}},
      {"id":"calc","text":"Good plan. How many litres of juice do you pour?","marks":2,"show_if":{"step":"plan","chose":"b"},"answer":{"type":"fraction","correct":"1/2","feedback":{"right":"1/2 litre. Order served.","wrong":"Multiply the tops, then the bottoms, then simplify.","reveal":"3/4 × 2/3 = 6/12 = 1/2 litre."}}},
      {"id":"sense","text":"Check with common sense: is the juice needed more or less than 3/4 litre?","marks":1,"show_if":{"step":"plan","chose":["a","c"]},"retry":true,"answer":{"type":"mcq","options":[{"id":"x","credit":1,"text":"Less, because only part of a jug is needed","feedback":"Yes. That tells you the answer must be smaller than 3/4."},{"id":"y","credit":0,"text":"More, because the customer ordered a lot","feedback":"The customer wants only part of a jug, so the juice is less than 3/4 litre."}]}},
      {"id":"calc2","text":"Now work it out: how many litres of juice do you pour?","marks":1,"show_if":{"step":"plan","chose":["a","c"]},"requires":"sense","answer":{"type":"fraction","correct":"1/2","feedback":{"right":"1/2 litre. Order served.","wrong":"Multiply 3/4 by 2/3, then simplify.","reveal":"3/4 × 2/3 = 6/12 = 1/2 litre."}}}]$r$::jsonb, '[]'::jsonb);
end $seed$;
drop table pilot_topic;
