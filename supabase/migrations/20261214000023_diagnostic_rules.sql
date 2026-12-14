-- Cognitive framework Phase 4: diagnostic rules as data, an evaluator, and stored findings.
-- A rule is a list of terms that must all hold. Terms:
--   {"p":"P1","op":"<","v":45}              a parameter score against a number
--   {"d":["P1","P2"],"op":">=","v":25}      the difference between two parameter scores
--   {"min":["P1",...,"P6"],"op":">=","v":75} the lowest of several scores
-- A rule is skipped when any parameter it uses is not scored (insufficient evidence).
-- Confidence and priority are deliberately left unset: the blueprint does not define them (open decision).

create table public.diagnostic_rules (
  id uuid primary key default gen_random_uuid(),
  code text not null check (code ~ '^R[0-9]+$'),
  version integer not null check (version > 0),
  name text not null,
  conditions jsonb not null check (jsonb_typeof(conditions) = 'array' and jsonb_array_length(conditions) >= 1),
  meaning text not null,
  remediation_parameters text[] not null default '{}',
  priority smallint,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (code, version)
);
alter table public.diagnostic_rules enable row level security;
create policy diagnostic_rules_read on public.diagnostic_rules for select to authenticated using (true);
create trigger diagnostic_rules_append_only before update or delete on public.diagnostic_rules
  for each row execute function public.reject_mutation();

insert into public.diagnostic_rules (code, version, name, conditions, meaning, remediation_parameters) values
  ('R1', 1, 'Foundation priority',
   '[{"p":"P1","op":"<","v":45},{"p":"P2","op":"<","v":45}]',
   'Reinforce core definitions and basic why-concepts first.', '{P1,P2}'),
  ('R2', 1, 'Rote recall alert',
   '[{"p":"P1","op":">=","v":75},{"d":["P1","P2"],"op":">=","v":25}]',
   'Strong memory for facts and formulas, weak conceptual why.', '{P2}'),
  ('R3', 1, 'Textbook-ready, exam-cautious',
   '[{"p":"P2","op":">=","v":70},{"p":"P4","op":"<","v":50}]',
   'Understands concepts but needs practice transferring them to unseen case studies.', '{P4}'),
  ('R4', 1, 'Strong grasp, rushed execution',
   '[{"p":"P2","op":">=","v":65},{"p":"P4","op":">=","v":60},{"p":"P5","op":"<","v":50}]',
   'Loses marks by skimming prompts and missing distractors.', '{P5}'),
  ('R5', 1, 'Capable with guidance',
   '[{"p":"P4","op":">=","v":65},{"p":"P6","op":"<","v":50}]',
   'Solves guided sub-parts accurately but needs to start the first step independently.', '{P6}'),
  ('R6', 1, 'Inference gap',
   '[{"p":"P1","op":">=","v":70},{"p":"P2","op":">=","v":65},{"p":"P3","op":"<","v":50}]',
   'Solid chapter knowledge but struggles with assertion-reasoning.', '{P3}'),
  ('R7', 1, 'All-round competency',
   '[{"min":["P1","P2","P3","P4","P5","P6"],"op":">=","v":75}]',
   'Balanced mastery; ready for Olympiad and HOTS challenges.', '{}');

create function public.cog_cmp(p_a numeric, p_op text, p_b numeric) returns boolean
language sql immutable set search_path = '' as $$
  select case p_op when '<' then p_a < p_b when '<=' then p_a <= p_b when '>' then p_a > p_b
                   when '>=' then p_a >= p_b when '=' then p_a = p_b end
$$;

-- p_output is the result of cog_compute(). Returns the findings: one object per rule that fires.
create function public.cog_diagnose(p_output jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  r record; t jsonb; ok boolean; skip boolean; v numeric; used text[]; q text; inputs jsonb;
  out jsonb := '[]'::jsonb;
begin
  for r in select distinct on (code) * from public.diagnostic_rules where active order by code, version desc loop
    ok := true; skip := false; used := '{}';
    for t in select * from jsonb_array_elements(r.conditions) loop
      used := used || coalesce(case when t ? 'p' then array[t->>'p']
        when t ? 'd' then array(select jsonb_array_elements_text(t->'d'))
        when t ? 'min' then array(select jsonb_array_elements_text(t->'min')) end, '{}');
    end loop;
    foreach q in array used loop
      if p_output->'parameters'->q->>'status' is distinct from 'scored' then skip := true; end if;
    end loop;
    if skip then continue; end if;
    for t in select * from jsonb_array_elements(r.conditions) loop
      v := case
        when t ? 'p' then (p_output->'parameters'->(t->>'p')->>'final')::numeric
        when t ? 'd' then (p_output->'parameters'->(t->'d'->>0)->>'final')::numeric
                        - (p_output->'parameters'->(t->'d'->>1)->>'final')::numeric
        when t ? 'min' then (select min((p_output->'parameters'->m->>'final')::numeric) from jsonb_array_elements_text(t->'min') m)
      end;
      if not public.cog_cmp(v, t->>'op', (t->>'v')::numeric) then ok := false; exit; end if;
    end loop;
    if ok then
      select jsonb_object_agg(q2, (p_output->'parameters'->q2->>'final')::numeric) into inputs
        from (select distinct unnest(used) q2) u;
      out := out || jsonb_build_object('rule_code', r.code, 'rule_version', r.version, 'name', r.name,
        'meaning', r.meaning, 'remediation_parameters', to_jsonb(r.remediation_parameters), 'inputs', inputs);
    end if;
  end loop;
  return out;
end $$;

create table public.diagnostic_findings (
  id uuid primary key default gen_random_uuid(),
  result_id uuid not null references public.assessment_results (id) on delete cascade,
  rule_code text not null,
  rule_version integer not null,
  inputs jsonb not null,
  confidence text,
  priority smallint,
  created_at timestamptz not null default now(),
  foreign key (rule_code, rule_version) references public.diagnostic_rules (code, version),
  unique (result_id, rule_code)
);
alter table public.diagnostic_findings enable row level security;
create policy diagnostic_findings_read on public.diagnostic_findings for select to authenticated using (
  exists (select 1 from public.assessment_results r where r.id = result_id));
create trigger diagnostic_findings_append_only before update or delete on public.diagnostic_findings
  for each row execute function public.reject_mutation();

create function public.cog_save_findings(p_result uuid, p_findings jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.diagnostic_findings (result_id, rule_code, rule_version, inputs)
  select p_result, f->>'rule_code', (f->>'rule_version')::integer, f->'inputs'
  from jsonb_array_elements(p_findings) f
$$;

revoke insert, update, delete on public.diagnostic_rules, public.diagnostic_findings from authenticated;
revoke all on public.diagnostic_rules, public.diagnostic_findings from anon;
revoke execute on function public.cog_cmp(numeric, text, numeric), public.cog_diagnose(jsonb),
  public.cog_save_findings(uuid, jsonb) from public, anon, authenticated;
