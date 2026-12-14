-- Cognitive framework Phase 7: comparing results over time, verified progress, retention schedule.
-- A change is only reported between results that are fairly comparable. Activity completion never counts.
-- The thresholds below are proposals awaiting the product owner's confirmation (open decision D8).

insert into public.app_config (key, version, value) values
  ('comparison.min_coverage_match', 1, '0.8'::jsonb),
  ('comparison.max_shared_question_fraction', 1, '0'::jsonb),
  ('comparison.meaningful_change_points', 1, '10'::jsonb);

create table public.assessment_comparisons (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  topic_id uuid not null references public.topics (id) on delete restrict,
  baseline_result_id uuid not null references public.assessment_results (id) on delete cascade,
  later_result_id uuid not null references public.assessment_results (id) on delete cascade,
  comparable boolean not null,
  reasons text[] not null default '{}',
  coverage_match numeric(4, 3),
  shared_fraction numeric(4, 3),
  changes jsonb not null,
  config_versions jsonb not null,
  created_at timestamptz not null default now(),
  check (baseline_result_id <> later_result_id)
);
create index assessment_comparisons_later on public.assessment_comparisons (later_result_id, created_at desc);
alter table public.assessment_comparisons enable row level security;
create policy assessment_comparisons_read on public.assessment_comparisons for select to authenticated
  using (public.can_view_student(student_id, public.topic_subject(topic_id)));
create trigger assessment_comparisons_append_only before update or delete on public.assessment_comparisons
  for each row execute function public.reject_mutation();

-- Compares two results of one student on one topic and stores the verdict. Every call is kept as history.
create function public.cog_compare(p_baseline uuid, p_later uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a public.assessment_results; b public.assessment_results;
  v_min_cov numeric := (select (value #>> '{}')::numeric from public.app_config_current where key = 'comparison.min_coverage_match');
  v_max_shared numeric := (select (value #>> '{}')::numeric from public.app_config_current where key = 'comparison.max_shared_question_fraction');
  v_step numeric := (select (value #>> '{}')::numeric from public.app_config_current where key = 'comparison.meaningful_change_points');
  v_reasons text[] := '{}'; v_cov numeric; v_shared numeric; v_changes jsonb := '{}'::jsonb; v_ok boolean;
  v_n_a integer; v_n_b integer; p record; v_ch numeric; v_asg record; v_out jsonb;
begin
  select * into a from public.assessment_results where id = p_baseline;
  select * into b from public.assessment_results where id = p_later;
  if a.id is null or b.id is null or a.student_id <> b.student_id or a.topic_id <> b.topic_id then
    raise exception 'results must belong to the same student and topic';
  end if;
  if b.created_at <= a.created_at then v_reasons := array_append(v_reasons, 'later_result_not_later'); end if;
  if a.scoring_version <> b.scoring_version then v_reasons := array_append(v_reasons, 'different_scoring_version'); end if;

  select sum(least(coalesce(x.e, 0), coalesce(y.e, 0))) / nullif(sum(greatest(coalesce(x.e, 0), coalesce(y.e, 0))), 0) into v_cov
    from public.cognitive_parameters cp
    left join (select parameter_code, exposure e from public.exposure_scores where result_id = p_baseline) x on x.parameter_code = cp.code
    left join (select parameter_code, exposure e from public.exposure_scores where result_id = p_later) y on y.parameter_code = cp.code;
  if v_cov is null or v_cov < v_min_cov then v_reasons := array_append(v_reasons, 'coverage_below_minimum'); end if;

  select count(*) into v_n_a from public.result_items where result_id = p_baseline;
  select count(*) into v_n_b from public.result_items where result_id = p_later;
  if v_n_a = 0 or v_n_b = 0 then
    v_reasons := array_append(v_reasons, 'items_missing');
  else
    select count(*)::numeric / v_n_b into v_shared from public.result_items l
      where l.result_id = p_later and l.question_id is not null
        and exists (select 1 from public.result_items k where k.result_id = p_baseline and k.question_id = l.question_id);
    if v_shared > v_max_shared then v_reasons := array_append(v_reasons, 'shared_questions'); end if;
  end if;
  v_ok := cardinality(v_reasons) = 0;

  for p in select cp.code, x.final_score f0, y.final_score f1, x.status s0, y.status s1
           from public.cognitive_parameters cp
           left join public.parameter_scores x on x.result_id = p_baseline and x.parameter_code = cp.code
           left join public.parameter_scores y on y.result_id = p_later and y.parameter_code = cp.code
           order by cp.sort_order loop
    if p.s0 is distinct from 'scored' or p.s1 is distinct from 'scored' then
      v_changes := v_changes || jsonb_build_object(p.code, jsonb_build_object('status', 'not_measured_both_times', 'from', p.f0, 'to', p.f1, 'change', null));
    else
      v_ch := p.f1 - p.f0;
      v_changes := v_changes || jsonb_build_object(p.code, jsonb_build_object(
        'status', case when not v_ok then 'not_comparable' when v_ch >= v_step then 'improved' when v_ch <= -v_step then 'declined' else 'steady' end,
        'from', p.f0, 'to', p.f1, 'change', v_ch));
    end if;
  end loop;

  insert into public.assessment_comparisons (student_id, topic_id, baseline_result_id, later_result_id, comparable, reasons,
    coverage_match, shared_fraction, changes, config_versions)
  values (a.student_id, a.topic_id, p_baseline, p_later, v_ok, v_reasons, round(v_cov, 3), round(v_shared, 3), v_changes,
    (select jsonb_object_agg(key, version) from public.app_config_current where key like 'comparison.%' or key like 'scoring.%'));

  -- Settle the remediation criteria that were waiting on a later result.
  for v_asg in select id from public.remediation_assignments r where r.result_id = p_baseline
      and not exists (select 1 from public.intervention_outcomes o where o.assignment_id = r.id and o.followup_result_id = p_later) loop
    perform public.cog_evaluate_outcome(v_asg.id, p_later, v_ok);
  end loop;

  v_out := jsonb_build_object('comparable', v_ok, 'reasons', to_jsonb(v_reasons), 'coverage_match', round(v_cov, 3),
    'shared_fraction', round(v_shared, 3), 'changes', v_changes);
  return v_out;
end $$;

-- The newest comparison that ends at this result, for the report card. Null when there is none or the viewer may not see it.
create function public.cog_comparison(p_result uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('comparable', c.comparable, 'reasons', to_jsonb(c.reasons), 'coverage_match', c.coverage_match,
           'changes', c.changes, 'baseline_date', b.created_at::date, 'days_between', (l.created_at::date - b.created_at::date))
  from public.assessment_comparisons c
  join public.assessment_results b on b.id = c.baseline_result_id
  join public.assessment_results l on l.id = c.later_result_id
  where c.later_result_id = p_result and public.can_view_student(c.student_id, public.topic_subject(c.topic_id))
  order by c.created_at desc limit 1
$$;

-- One student's history on one topic: initial check, reassessments, retention checks, and what is due next.
-- Stage names: initial (first result); reassessment (a later result); retention (a later result at least the
-- longest retention interval after a result that showed improvement).
create function public.cog_progress(p_student uuid, p_topic uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_intervals jsonb := (select value from public.app_config_current where key = 'retention.intervals_days');
        v_long integer; v_rows jsonb; v_last public.assessment_results; v_improved boolean;
begin
  if not public.can_view_student(p_student, public.topic_subject(p_topic)) then return null; end if;
  select max(x::integer) into v_long from jsonb_array_elements_text(v_intervals) x;
  with r as (
    select id, created_at, scoring_version, row_number() over w as rn, lag(id) over w as prev_id, lag(created_at) over w as prev_at
    from public.assessment_results where student_id = p_student and topic_id = p_topic
    window w as (order by created_at))
  select jsonb_agg(jsonb_build_object('result_id', r.id, 'date', r.created_at::date, 'scoring_version', r.scoring_version,
      'stage', case when r.rn = 1 then 'initial'
                    when coalesce((select bool_or(c.changes::text like '%"improved"%') from public.assessment_comparisons c
                                   where c.later_result_id = r.prev_id and c.comparable), false)
                         and (r.created_at::date - r.prev_at::date) >= v_long then 'retention'
                    else 'reassessment' end,
      'comparison', (select jsonb_build_object('comparable', c.comparable, 'reasons', to_jsonb(c.reasons), 'changes', c.changes)
                     from public.assessment_comparisons c where c.later_result_id = r.id order by c.created_at desc limit 1),
      'outcomes', (select coalesce(jsonb_agg(jsonb_build_object('parameter', o.parameter_code, 'verdict', o.verdict, 'change', o.change)), '[]'::jsonb)
                   from public.intervention_outcomes o where o.followup_result_id = r.id))
      order by r.created_at)
    into v_rows from r;
  select * into v_last from public.assessment_results where student_id = p_student and topic_id = p_topic order by created_at desc limit 1;
  return jsonb_build_object('timeline', coalesce(v_rows, '[]'::jsonb),
    'activities', (select coalesce(jsonb_agg(jsonb_build_object('assignment', a.id, 'parameter', a.parameter_code, 'status', a.status,
        'reassess_on', a.reassess_on) order by a.reassess_on), '[]'::jsonb)
        from public.remediation_assignments a where a.student_id = p_student and a.topic_id = p_topic and a.status in ('assigned', 'in_progress')),
    'retention_due', case when v_last.id is null then '[]'::jsonb else
        (select jsonb_agg((v_last.created_at::date + x::integer) order by x::integer) from jsonb_array_elements_text(v_intervals) x) end);
end $$;

revoke insert, update, delete on public.assessment_comparisons from authenticated;
revoke all on public.assessment_comparisons from anon;
revoke execute on function public.cog_compare(uuid, uuid), public.cog_comparison(uuid), public.cog_progress(uuid, uuid) from public, anon, authenticated;
grant execute on function public.cog_comparison(uuid), public.cog_progress(uuid, uuid) to authenticated;
