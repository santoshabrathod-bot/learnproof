-- Cognitive framework Phase 6: the stored items behind a result, and one query that assembles the report card.

-- One row per question in a scored result: marks, vector and a snapshot of what the student saw.
create table public.result_items (
  id uuid primary key default gen_random_uuid(),
  result_id uuid not null references public.assessment_results (id) on delete cascade,
  position smallint not null check (position > 0),
  question_id uuid references public.questions (id) on delete set null,
  archetype_code text references public.question_archetypes (code),
  prompt text not null,
  max_marks numeric(5, 2) not null check (max_marks > 0),
  marks numeric(5, 2) not null check (marks >= 0),
  vector numeric[] not null check (array_length(vector, 1) = 6),
  scaffold_role text check (scaffold_role in ('scaffolded', 'unscaffolded')),
  expected_solution text,
  created_at timestamptz not null default now(),
  unique (result_id, position),
  check (marks <= max_marks)
);
alter table public.result_items enable row level security;
create policy result_items_read on public.result_items for select to authenticated using (
  exists (select 1 from public.assessment_results r where r.id = result_id));
create trigger result_items_append_only before update or delete on public.result_items
  for each row execute function public.reject_mutation();

create function public.cog_save_items(p_result uuid, p_items jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.result_items (result_id, position, question_id, archetype_code, prompt, max_marks, marks, vector, scaffold_role, expected_solution)
  select p_result, t.ord, nullif(i->>'question_id', '')::uuid, i->>'archetype_code', i->>'prompt',
         (i->>'max_marks')::numeric, (i->>'marks')::numeric,
         (select array_agg(x::numeric order by o) from jsonb_array_elements_text(i->'vector') with ordinality v(x, o)),
         i->>'scaffold_role', i->>'expected_solution'
  from jsonb_array_elements(p_items) with ordinality t(i, ord)
$$;

-- The whole report card as one document, for anyone allowed to see the student. Null otherwise.
create function public.cog_report(p_result uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare r public.assessment_results; s public.students; v_topic text; v_subject text; v_scaf numeric; v_unscaf numeric;
begin
  select * into r from public.assessment_results where id = p_result;
  if not found or not public.can_view_student(r.student_id, public.topic_subject(r.topic_id)) then return null; end if;
  if not exists (select 1 from public.parameter_scores where result_id = p_result) then return null; end if;
  select * into s from public.students where id = r.student_id;
  select t.title, sub.name into v_topic, v_subject
    from public.topics t join public.chapters c on c.id = t.chapter_id join public.subjects sub on sub.id = c.subject_id
    where t.id = r.topic_id;
  select avg(marks / max_marks * 100) filter (where scaffold_role = 'scaffolded'),
         avg(marks / max_marks * 100) filter (where scaffold_role = 'unscaffolded')
    into v_scaf, v_unscaf from public.result_items where result_id = p_result;
  return jsonb_build_object(
    'identity', jsonb_build_object('student_name', s.full_name, 'class_level', s.class_level, 'topic', v_topic,
      'subject', v_subject, 'taken_on', r.created_at::date, 'scoring_version', r.scoring_version,
      'grade_band', public.band_for_class(s.class_level)),
    'parameters', (select jsonb_agg(jsonb_build_object('code', p.code, 'name', p.name, 'short_name', p.short_name,
        'status', ps.status, 'raw', ps.raw_score, 'adjusted', ps.adjusted_score, 'final', ps.final_score, 'band', ps.band_code,
        'exposure', ex.exposure, 'contributions', ex.contributions) order by p.sort_order)
      from public.cognitive_parameters p
      left join public.parameter_scores ps on ps.result_id = p_result and ps.parameter_code = p.code
      left join public.exposure_scores ex on ex.result_id = p_result and ex.parameter_code = p.code),
    'independence', jsonb_build_object('scaffolded_avg', round(v_scaf, 2), 'unscaffolded_avg', round(v_unscaf, 2),
      'gap', round(v_scaf - v_unscaf, 2)),
    'indices', (select jsonb_object_agg(index_code, jsonb_build_object('status', status, 'value', value, 'missing', to_jsonb(missing)))
      from public.composite_indices where result_id = p_result),
    'findings', coalesce((select jsonb_agg(jsonb_build_object('rule_code', f.rule_code, 'rule_version', f.rule_version,
        'name', d.name, 'meaning', d.meaning, 'inputs', f.inputs, 'remediation_parameters', to_jsonb(d.remediation_parameters))
        order by f.rule_code)
      from public.diagnostic_findings f join public.diagnostic_rules d on d.code = f.rule_code and d.version = f.rule_version
      where f.result_id = p_result), '[]'::jsonb),
    'items', coalesce((select jsonb_agg(jsonb_build_object('position', i.position, 'prompt', i.prompt, 'archetype_code', i.archetype_code,
        'archetype_name', a.name, 'max_marks', i.max_marks, 'marks', i.marks, 'vector', to_jsonb(i.vector),
        'scaffold_role', i.scaffold_role, 'expected_solution', i.expected_solution) order by i.position)
      from public.result_items i left join public.question_archetypes a on a.code = i.archetype_code
      where i.result_id = p_result), '[]'::jsonb),
    'plan', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'parameter_code', a.parameter_code, 'reason', a.reason,
        'title', t.title, 'instructions', t.instructions, 'duration_days', t.duration_days, 'frequency', t.frequency,
        'success_criterion', t.success_criterion, 'parent_text', t.parent_text, 'student_text', t.student_text,
        'status', a.status, 'assigned_on', a.assigned_on, 'reassess_on', a.reassess_on, 'baseline_score', a.baseline_score,
        'template_review', t.review_status) order by a.baseline_score, a.template_code)
      from public.remediation_assignments a
      join public.remediation_templates t on t.code = a.template_code and t.version = a.template_version
      where a.result_id = p_result), '[]'::jsonb));
end $$;

revoke insert, update, delete on public.result_items from authenticated;
revoke all on public.result_items from anon;
revoke execute on function public.cog_save_items(uuid, jsonb), public.cog_report(uuid) from public, anon, authenticated;
grant execute on function public.cog_report(uuid) to authenticated;
