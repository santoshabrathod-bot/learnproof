-- LearnProof Phase 2 · 0013 question-by-question review.
-- Answers and worked solutions are frozen into assessment_reviews at the moment a
-- report is generated. Nothing exists to read before that, so there is nothing for a
-- student to open during an assessment, and later edits to a question or its key can
-- never change a past report.

-- ---------- authored solution content, kept with the answer key (admin only) ----------
alter table public.question_keys
  add column solution_steps jsonb not null default '[]'::jsonb,   -- [{"title": "...", "text": "..."}]
  add column solution_spec jsonb,                                  -- {"kind": "fraction_product", "operands": ["2/3", "3/4"]}
  add column mistake_explanations jsonb not null default '{}'::jsonb, -- option id or wrong answer -> text, plus "default"
  add column rubric_version integer not null default 1;

alter table public.misconceptions add column suspected_title text;
update public.misconceptions set suspected_title = case code
  when 'mf_add_instead' then 'May be adding instead of multiplying'
  when 'mf_invert_wrong' then 'May be mixing up multiplication and division'
  when 'mf_common_denominator' then 'May think fractions need a common denominator before multiplying'
  when 'mf_multiply_makes_bigger' then 'May believe multiplying always makes a number bigger'
  when 'mf_of_means_subtract' then 'May be reading "of" as take away'
end;

alter table public.assessments add column review_unlocked_at timestamptz;
update public.assessments set review_unlocked_at = completed_at where status = 'completed';

create table public.assessment_reviews (
  assessment_id uuid primary key references public.assessments (id) on delete cascade,
  result_id uuid not null references public.assessment_results (id) on delete cascade,
  student_id uuid not null references public.students (id) on delete cascade,
  topic_id uuid not null references public.topics (id) on delete restrict,
  items jsonb not null,
  rubric_version integer not null,
  generator text not null,
  validation_status text not null check (validation_status in ('validated', 'needs_review')),
  generated_at timestamptz not null default now()
);
create trigger reviews_append_only before update or delete on public.assessment_reviews for each row execute function public.reject_mutation();
alter table public.assessment_reviews enable row level security;
create policy reviews_select on public.assessment_reviews for select to authenticated
  using (public.can_view_student(student_id, public.topic_subject(topic_id)));
revoke all on public.assessment_reviews from anon;
revoke insert, update, delete on public.assessment_reviews from authenticated;

-- ---------- deterministic calculation engine ----------
-- Worked steps for multiplying two fractions. Pure arithmetic, no AI.
create or replace function public.fraction_product_steps(a text, b text) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  x bigint[] := public.frac_norm(a);
  y bigint[] := public.frac_norm(b);
  n bigint; d bigint; g bigint; steps jsonb;
begin
  if x is null or y is null or x[2] <= 0 or y[2] <= 0 then return null; end if;
  n := x[1] * y[1];
  d := x[2] * y[2];
  g := gcd(n, d);
  steps := jsonb_build_array(
    jsonb_build_object('title', 'Multiply the numerators (the top numbers)', 'text', format('%s × %s = %s', x[1], y[1], n)),
    jsonb_build_object('title', 'Multiply the denominators (the bottom numbers)', 'text', format('%s × %s = %s', x[2], y[2], d)),
    jsonb_build_object('title', 'Write the product', 'text', format('%s/%s', n, d)));
  if g > 1 then
    steps := steps || jsonb_build_object('title', 'Simplify',
      'text', format('Divide the top and bottom by %s: %s ÷ %s = %s and %s ÷ %s = %s, so %s/%s = %s/%s',
                     g, n, g, n / g, d, g, d / g, n, d, n / g, d / g));
  else
    steps := steps || jsonb_build_object('title', 'Simplify', 'text', format('%s and %s have no common factor, so %s/%s is already in simplest form', n, d, n, d));
  end if;
  return jsonb_build_object('steps', steps, 'answer', format('%s/%s', n / g, d / g));
end $$;

-- ---------- freeze the review for one finished assessment ----------
create or replace function public.build_review(p_assessment uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a public.assessments%rowtype;
  it record;
  items jsonb := '[]'::jsonb;
  v_gen jsonb; v_steps jsonb; v_valid text; v_correct_text text; v_student_text text;
  v_mistake text; v_evidence text; v_status text; v_expected text; w record;
begin
  select * into a from public.assessments where id = p_assessment;
  for it in
    select b.ord, q.id as qid, q.prompt, q.qtype, q.options, q.dimension, q.difficulty,
           k.correct, k.wrong_answers, k.explanation, k.solution_steps, k.solution_spec,
           k.mistake_explanations, k.rubric_version,
           r.answer, r.is_correct, m.code as mcode, m.title as mtitle, m.suspected_title as msusp
    from unnest(a.blueprint) with ordinality as b(qid, ord)
    join public.questions q on q.id = b.qid
    join public.question_keys k on k.question_id = q.id
    left join public.assessment_responses r on r.assessment_id = p_assessment and r.question_id = q.id
    left join public.misconceptions m on m.id = r.misconception_id
    order by b.ord
  loop
    if it.qtype = 'mcq' then
      select o->>'text' into v_correct_text from jsonb_array_elements(it.options) o where o->>'id' = it.correct;
      select o->>'text' into v_student_text from jsonb_array_elements(it.options) o where o->>'id' = it.answer;
    else
      v_correct_text := it.correct;
      v_student_text := it.answer;
    end if;

    -- Solution steps: authored steps first, then steps from the calculation engine.
    v_steps := it.solution_steps;
    v_valid := case when jsonb_array_length(it.solution_steps) > 0 then 'authored' else 'needs_review' end;
    if it.solution_spec is not null then
      if it.solution_spec->>'kind' = 'fraction_product' then
        v_gen := public.fraction_product_steps(it.solution_spec->'operands'->>0, it.solution_spec->'operands'->>1);
      else
        v_gen := null;
      end if;
      -- The approved answer: the typed fraction, or the fraction at the start of the correct option.
      v_expected := case when it.qtype = 'fraction' then it.correct
                         else (regexp_match(coalesce(v_correct_text, ''), '^\s*(-?\d+\s*/\s*\d+|-?\d+)'))[1] end;
      if v_gen is not null and v_expected is not null and public.frac_eq(v_gen->>'answer', v_expected) then
        v_steps := v_steps || (v_gen->'steps');
        v_valid := 'validated';
      else
        v_valid := 'needs_review';
      end if;
    end if;
    if v_valid = 'needs_review' then v_steps := '[]'::jsonb; end if;

    v_status := case when it.is_correct then 'correct' else 'incorrect' end;
    v_mistake := null;
    if not it.is_correct then
      if it.qtype = 'mcq' then
        v_mistake := it.mistake_explanations->>it.answer;
      else
        for w in select key from jsonb_each_text(it.wrong_answers) loop
          if public.frac_eq(it.answer, w.key) then v_mistake := it.mistake_explanations->>w.key; exit; end if;
        end loop;
      end if;
      v_mistake := coalesce(v_mistake, it.mistake_explanations->>'default');
    end if;
    v_evidence := case when it.qtype = 'mcq'
      then format('Chose "%s". The approved answer is "%s".', v_student_text, v_correct_text)
      else format('Typed %s. The approved answer is %s.', v_student_text, v_correct_text) end;
    if it.mcode is not null then
      v_evidence := v_evidence || format(' This matches the pattern "%s".', it.mtitle);
    end if;

    items := items || jsonb_build_object(
      'n', it.ord, 'question_id', it.qid, 'prompt', it.prompt, 'qtype', it.qtype, 'options', it.options,
      'dimension', it.dimension, 'difficulty', it.difficulty,
      'student_answer', v_student_text, 'correct_answer', v_correct_text,
      'status', v_status, 'evidence', v_evidence,
      'steps', v_steps, 'explanation', it.explanation, 'mistake', v_mistake,
      'misconception', case when it.mcode is null then null
                            else jsonb_build_object('code', it.mcode, 'title', it.mtitle, 'suspected', it.msusp) end,
      'validation', v_valid, 'rubric_version', it.rubric_version);
  end loop;
  return items;
end $$;

-- ---------- finish_assessment now also freezes the review ----------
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

revoke execute on function public.fraction_product_steps(text, text), public.build_review(uuid),
  public.finish_assessment(uuid) from public, anon, authenticated;
grant execute on function public.finish_assessment(uuid) to authenticated;

-- ---------- keep reports that already exist: freeze a review from the current key content ----------
-- (the solution content is added by 0014; run this backfill after it)
