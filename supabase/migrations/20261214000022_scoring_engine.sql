-- Cognitive framework Phase 3: scoring engine.
-- cog_compute() is a pure function of its input and the scoring.* config, so every number is reproducible.
-- Input: jsonb array of {question_id, marks, max_marks, vector[6], scaffold_role?}.
-- It is not wired into live assessments yet.

create function public.cog_band(p_score numeric) returns text
language sql stable set search_path = '' as $$
  select b->>'code'
  from public.app_config_current c, jsonb_array_elements(c.value) b
  where c.key = 'scoring.mastery_bands'
    and round(p_score) between (b->>'min')::numeric and (b->>'max')::numeric
  limit 1
$$;

create function public.cog_compute(p_items jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  v_min numeric := (select (value #>> '{}')::numeric from public.app_config_current where key = 'scoring.evidence_min_marks');
  v_adj jsonb := (select value from public.app_config_current where key = 'scoring.independence_adjustment');
  v_idx jsonb := (select value from public.app_config_current where key = 'scoring.composite_indices');
  v_gap_threshold numeric := (v_adj->>'gap_threshold')::numeric;
  v_penalty numeric := (v_adj->>'penalty_factor')::numeric;
  e jsonb;
  k integer;
  v_exposure numeric; v_num numeric; v_raw numeric; v_final numeric; v_adjusted numeric;
  v_params jsonb := '{}'::jsonb;
  v_scaf numeric; v_unscaf numeric; v_gap numeric; v_applied boolean := false; v_penalty_points numeric := 0;
  v_idx_out jsonb := '{}'::jsonb;
  v_code text; v_sum numeric; v_missing text[]; p text; v_w numeric; v_contrib jsonb;
begin
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'cog_compute needs at least one item';
  end if;
  for e in select * from jsonb_array_elements(p_items) loop
    if (e->>'max_marks')::numeric <= 0 or (e->>'marks')::numeric < 0 or (e->>'marks')::numeric > (e->>'max_marks')::numeric then
      raise exception 'invalid marks for question %', e->>'question_id';
    end if;
    if jsonb_array_length(e->'vector') <> 6
       or abs((select sum(x::numeric) from jsonb_array_elements_text(e->'vector') x) - 1) > 0.0001
       or exists (select 1 from jsonb_array_elements_text(e->'vector') x where x::numeric < 0) then
      raise exception 'weight vector for question % must have 6 values totalling 1', e->>'question_id';
    end if;
  end loop;

  -- Scaffolding contrast: average percentage on scaffolded questions less average on unscaffolded ones.
  select avg((i->>'marks')::numeric / (i->>'max_marks')::numeric * 100) into v_scaf
    from jsonb_array_elements(p_items) i where i->>'scaffold_role' = 'scaffolded';
  select avg((i->>'marks')::numeric / (i->>'max_marks')::numeric * 100) into v_unscaf
    from jsonb_array_elements(p_items) i where i->>'scaffold_role' = 'unscaffolded';
  if v_scaf is not null and v_unscaf is not null then v_gap := v_scaf - v_unscaf; end if;

  for k in 1..6 loop
    p := 'P' || k;
    select coalesce(sum((i->>'max_marks')::numeric * (i->'vector'->>(k - 1))::numeric), 0),
           coalesce(sum((i->>'marks')::numeric * (i->'vector'->>(k - 1))::numeric), 0)
      into v_exposure, v_num
      from jsonb_array_elements(p_items) i;
    select coalesce(jsonb_agg(jsonb_build_object('question_id', i->>'question_id',
             'exposure', round((i->>'max_marks')::numeric * (i->'vector'->>(k - 1))::numeric, 3))
             order by ordinality), '[]'::jsonb)
      into v_contrib
      from jsonb_array_elements(p_items) with ordinality t(i, ordinality)
      where (i->'vector'->>(k - 1))::numeric > 0;

    if v_exposure < v_min then
      v_params := v_params || jsonb_build_object(p, jsonb_build_object(
        'status', 'insufficient', 'exposure', round(v_exposure, 3), 'raw', null, 'adjusted', null, 'final', null,
        'band', null, 'contributions', v_contrib, 'message', 'Insufficient Data - Add 1-2 questions'));
      continue;
    end if;
    v_raw := v_num / v_exposure * 100;
    v_final := v_raw;
    if k = 6 and v_gap is not null and v_gap > v_gap_threshold then
      v_penalty_points := v_penalty * (v_gap - v_gap_threshold);
      v_final := greatest(0, v_raw - v_penalty_points);
      v_applied := true;
    end if;
    v_params := v_params || jsonb_build_object(p, jsonb_build_object(
      'status', 'scored', 'exposure', round(v_exposure, 3), 'raw', round(v_raw, 2),
      'adjusted', case when k = 6 and v_applied then round(v_final, 2) end,
      'final', round(v_final, 2), 'band', public.cog_band(round(v_final, 2)), 'contributions', v_contrib));
  end loop;

  -- Composite indices: unavailable when any required parameter lacks evidence. Nothing is replaced by zero.
  for v_code in select jsonb_object_keys(v_idx) loop
    v_sum := 0; v_missing := '{}';
    for p, v_w in select key, value::numeric from jsonb_each_text(v_idx->v_code->'weights') loop
      if v_params->p->>'status' = 'scored' then
        v_sum := v_sum + v_w * (v_params->p->>'final')::numeric;
      else
        v_missing := v_missing || p;
      end if;
    end loop;
    v_idx_out := v_idx_out || jsonb_build_object(v_code, case when cardinality(v_missing) = 0
      then jsonb_build_object('status', 'available', 'value', round(v_sum, 1), 'missing', '[]'::jsonb)
      else jsonb_build_object('status', 'unavailable', 'value', null, 'missing', to_jsonb(v_missing)) end);
  end loop;

  return jsonb_build_object(
    'parameters', v_params,
    'independence', jsonb_build_object('scaffolded_avg', round(v_scaf, 2), 'unscaffolded_avg', round(v_unscaf, 2),
      'gap', round(v_gap, 2), 'penalty_applied', v_applied, 'penalty_points', round(v_penalty_points, 2)),
    'indices', v_idx_out,
    'config_versions', (select jsonb_object_agg(key, version) from public.app_config_current where key like 'scoring.%'));
end $$;

-- Stored outputs, one set per result, append-only.
create table public.parameter_scores (
  id uuid primary key default gen_random_uuid(),
  result_id uuid not null references public.assessment_results (id) on delete cascade,
  parameter_code text not null references public.cognitive_parameters (code),
  status text not null check (status in ('scored', 'insufficient')),
  raw_score numeric(5, 2), adjusted_score numeric(5, 2), final_score numeric(5, 2),
  band_code text,
  created_at timestamptz not null default now(),
  unique (result_id, parameter_code),
  check ((status = 'scored') = (final_score is not null))
);
create table public.exposure_scores (
  id uuid primary key default gen_random_uuid(),
  result_id uuid not null references public.assessment_results (id) on delete cascade,
  parameter_code text not null references public.cognitive_parameters (code),
  exposure numeric(7, 3) not null check (exposure >= 0),
  contributions jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  unique (result_id, parameter_code)
);
create table public.composite_indices (
  id uuid primary key default gen_random_uuid(),
  result_id uuid not null references public.assessment_results (id) on delete cascade,
  index_code text not null check (index_code in ('foundation', 'competency')),
  status text not null check (status in ('available', 'unavailable')),
  value numeric(5, 1),
  missing text[] not null default '{}',
  created_at timestamptz not null default now(),
  unique (result_id, index_code),
  check ((status = 'available') = (value is not null))
);
alter table public.parameter_scores enable row level security;
alter table public.exposure_scores enable row level security;
alter table public.composite_indices enable row level security;
-- Same visibility as the result they belong to.
create policy parameter_scores_read on public.parameter_scores for select to authenticated using (
  exists (select 1 from public.assessment_results r where r.id = result_id));
create policy exposure_scores_read on public.exposure_scores for select to authenticated using (
  exists (select 1 from public.assessment_results r where r.id = result_id));
create policy composite_indices_read on public.composite_indices for select to authenticated using (
  exists (select 1 from public.assessment_results r where r.id = result_id));
create trigger parameter_scores_append_only before update or delete on public.parameter_scores for each row execute function public.reject_mutation();
create trigger exposure_scores_append_only before update or delete on public.exposure_scores for each row execute function public.reject_mutation();
create trigger composite_indices_append_only before update or delete on public.composite_indices for each row execute function public.reject_mutation();

-- Writes the engine output for a result. Internal: no user can call it.
create function public.cog_save(p_result uuid, p_output jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare p text; e jsonb; i text; x jsonb;
begin
  for p, e in select key, value from jsonb_each(p_output->'parameters') loop
    insert into public.parameter_scores (result_id, parameter_code, status, raw_score, adjusted_score, final_score, band_code)
    values (p_result, p, e->>'status', (e->>'raw')::numeric, (e->>'adjusted')::numeric, (e->>'final')::numeric, e->>'band');
    insert into public.exposure_scores (result_id, parameter_code, exposure, contributions)
    values (p_result, p, (e->>'exposure')::numeric, e->'contributions');
  end loop;
  for i, x in select key, value from jsonb_each(p_output->'indices') loop
    insert into public.composite_indices (result_id, index_code, status, value, missing)
    values (p_result, i, x->>'status', (x->>'value')::numeric,
            coalesce((select array_agg(m) from jsonb_array_elements_text(x->'missing') m), '{}'));
  end loop;
end $$;

revoke insert, update, delete on public.parameter_scores, public.exposure_scores, public.composite_indices from authenticated;
revoke all on public.parameter_scores, public.exposure_scores, public.composite_indices from anon;
revoke execute on function public.cog_band(numeric), public.cog_compute(jsonb), public.cog_save(uuid, jsonb) from public, anon, authenticated;
