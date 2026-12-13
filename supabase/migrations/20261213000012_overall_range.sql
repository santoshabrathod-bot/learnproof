-- LearnProof Phase 2 · 0012 tighter overall range.
-- The first version added every skill's own lower (and upper) bound, which assumes
-- all six skills are at their worst (or best) at once. That gave a range from
-- "Foundational gap" to "Advanced" for an ordinary result. The overall range now
-- combines the six uncertainties as independent errors on the weighted mean, which
-- is still wide with 12 questions but no longer meaningless.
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
      -- Variance of this skill's share, using the Wilson-adjusted proportion so 0 or all correct is not "certain".
      v_var := v_var + v_w * v_w * (ctr * (1 - ctr) / (n + v_z * v_z));
    end if;
  end loop;
  v_score := round(v_est / v_tw, 1);
  -- Standard error of the weighted mean, assuming the six skills are measured independently.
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
  update public.assessments set status = 'completed', completed_at = now() where id = p_assessment;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'assessment.completed', 'assessments', p_assessment);
  return v_res;
end $$;

revoke execute on function public.finish_assessment(uuid) from public, anon, authenticated;
grant execute on function public.finish_assessment(uuid) to authenticated;
