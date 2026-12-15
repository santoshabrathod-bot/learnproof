-- Cognitive Content Studio, milestone M2: workout templates, content items with versions and rubrics,
-- reviewers, approval routes and the approve or reject workflow.
-- AI generation and the student player come later. Nothing here is shown to students yet.

-- ---------- reviewers ----------
create table public.content_reviewers (
  profile_id uuid primary key references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('internal', 'external')),
  active boolean not null default true,
  added_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.content_reviewers enable row level security;
create policy content_reviewers_read on public.content_reviewers for select to authenticated
  using (public.is_admin() or profile_id = auth.uid());
revoke all on public.content_reviewers from anon;
revoke insert, update, delete on public.content_reviewers from authenticated;

create function public.is_content_reviewer(p_kind text default null) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.content_reviewers r
    where r.profile_id = auth.uid() and r.active and (p_kind is null or r.kind = p_kind))
$$;

-- Admin only. An external expert is any existing account an admin chooses; they see only items assigned to them.
create function public.admin_set_reviewer(p_profile uuid, p_kind text, p_active boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  if p_kind not in ('internal', 'external') then raise exception 'unknown reviewer kind' using errcode = '22023'; end if;
  if not exists (select 1 from public.profiles where id = p_profile) then raise exception 'unknown account' using errcode = '22023'; end if;
  insert into public.content_reviewers (profile_id, kind, active, added_by) values (p_profile, p_kind, p_active, auth.uid())
  on conflict (profile_id) do update set kind = excluded.kind, active = excluded.active, added_by = auth.uid();
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), case when p_active then 'content.reviewer_set' else 'content.reviewer_removed' end, 'content_reviewers', p_profile);
end $$;

-- ---------- templates ----------
create table public.workout_templates (
  code text primary key check (code ~ '^[a-z_]+$'),
  parameter_code text not null references public.cognitive_parameters (code),
  name text not null,
  summary text not null,
  default_seconds integer not null check (default_seconds between 60 and 900),
  spec jsonb not null,
  scoring jsonb not null,
  status text not null default 'active' check (status in ('active', 'retired')),
  created_at timestamptz not null default now()
);
alter table public.workout_templates enable row level security;
create policy workout_templates_read on public.workout_templates for select to authenticated
  using (public.is_admin() or public.is_content_reviewer());
revoke all on public.workout_templates from anon;
revoke insert, update, delete on public.workout_templates from authenticated;

insert into public.workout_templates (code, parameter_code, name, summary, default_seconds, spec, scoring) values
 ('brain_dump', 'P1', '60-Second Brain Dump', 'Timed recall of a chapter on a blank map, then spaced rematch of missed nodes.', 240,
  '{"fields":["nodes","aliases","prerequisites","recall_questions"],"seconds_on_clock":60}',
  '{"rule":"Text is matched to node aliases; coverage is the share of nodes found; missed nodes are re-queued at 48 hours."}'),
 ('mythbuster', 'P2', 'MythBuster: Spot the Glitch', 'Find the faulty phrase in a student explanation, give the true reason, then patch it.', 240,
  '{"fields":["claim","faulty_span","true_reason","wrong_reasons","patch_answer","misconception"]}',
  '{"rule":"Selected phrase must overlap the stored span; reason must be the stored true reason; patch checked against the stored answer."}'),
 ('domino_chain', 'P3', 'Domino Chain', 'Put shuffled cause-and-effect tiles in order before the chain breaks.', 240,
  '{"fields":["tiles","valid_orders","if_then_variants"]}',
  '{"rule":"Order checked against stored valid sequences; the first broken link is named."}'),
 ('mission_simulator', 'P4', 'Real-World Mission Simulator', 'A short scenario with decisions, branching outcomes and visible consequences.', 300,
  '{"fields":["scenario","decisions","outcomes","concept"]}',
  '{"rule":"Each decision has stored credit and a consequence; the path taken is scored."}'),
 ('sniper_mode', 'P5', 'Sniper Mode: Filter the Noise', 'Mark what is given, what is asked and which numbers are noise, then solving unlocks.', 240,
  '{"fields":["prompt","spans","target_unit","solution_question"]}',
  '{"rule":"Selections compared with stored span tags; solving unlocks only when the interpretation is complete."}'),
 ('unscaffold_ladder', 'P6', 'Un-Scaffold Ladder', 'Solve with the steps hidden, with small hints available on request.', 300,
  '{"fields":["problem","steps","hint_ladder"]}',
  '{"rule":"Step-level marks from the rubric; independence is the share of marks earned before any hint."}');

-- ---------- content ----------
create table public.content_items (
  id uuid primary key default gen_random_uuid(),
  template_code text not null references public.workout_templates (code),
  parameter_code text not null references public.cognitive_parameters (code),
  topic_id uuid not null references public.topics (id) on delete restrict,
  difficulty text not null check (difficulty in ('foundation', 'challenge', 'mastery')),
  title text not null check (char_length(title) between 3 and 160),
  status text not null default 'draft' check (status in ('draft', 'in_review', 'approved', 'rejected', 'retired')),
  approval_route text not null default 'admin' check (approval_route in ('admin', 'external', 'realtime')),
  -- Content that can change a score (such as a reassessment form) can never use the real-time route.
  feeds_score boolean not null default false,
  current_version integer not null default 1,
  approved_version integer,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (not (feeds_score and approval_route = 'realtime'))
);
create index content_items_topic_idx on public.content_items (topic_id, parameter_code);
create trigger content_items_updated before update on public.content_items for each row execute function public.set_updated_at();

create table public.content_versions (
  content_id uuid not null references public.content_items (id) on delete cascade,
  version integer not null check (version > 0),
  body jsonb not null,
  source text not null check (source in ('human', 'ai')),
  model text,
  fingerprint text not null,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (content_id, version)
);
create trigger content_versions_append_only before update or delete on public.content_versions for each row execute function public.reject_mutation();

create table public.content_rubrics (
  content_id uuid not null,
  version integer not null,
  steps jsonb not null check (jsonb_typeof(steps) = 'array' and jsonb_array_length(steps) >= 1),
  hint_ladder jsonb not null default '[]'::jsonb,
  success_criteria jsonb not null default '{}'::jsonb,
  primary key (content_id, version),
  foreign key (content_id, version) references public.content_versions (content_id, version) on delete cascade
);
create trigger content_rubrics_append_only before update or delete on public.content_rubrics for each row execute function public.reject_mutation();

create table public.curriculum_mapping (
  content_id uuid not null references public.content_items (id) on delete cascade,
  learning_outcome_id uuid not null references public.learning_outcomes (id) on delete restrict,
  mapped_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (content_id, learning_outcome_id)
);

create table public.content_review_assignments (
  id uuid primary key default gen_random_uuid(),
  content_id uuid not null references public.content_items (id) on delete cascade,
  reviewer_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'open' check (status in ('open', 'closed')),
  assigned_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index content_assignment_open on public.content_review_assignments (content_id, reviewer_id) where status = 'open';

create table public.content_decisions (
  id uuid primary key default gen_random_uuid(),
  content_id uuid not null references public.content_items (id) on delete cascade,
  version integer not null,
  decision text not null check (decision in ('approve', 'reject')),
  route text not null,
  decided_by uuid references public.profiles (id) on delete set null,
  note text,
  checks jsonb not null,
  decided_at timestamptz not null default now()
);
create trigger content_decisions_append_only before update or delete on public.content_decisions for each row execute function public.reject_mutation();

-- Misconceptions gain the fields MythBuster needs.
alter table public.misconceptions
  add column glitch_text text,
  add column true_concept text,
  add column parameter_codes text[] not null default '{}';

-- ---------- access ----------
create function public.content_visible(p_content uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_admin() or public.is_content_reviewer('internal')
    or exists (select 1 from public.content_review_assignments a
      where a.content_id = p_content and a.reviewer_id = auth.uid() and a.status = 'open'
        and public.is_content_reviewer('external'))
$$;

alter table public.content_items enable row level security;
alter table public.content_versions enable row level security;
alter table public.content_rubrics enable row level security;
alter table public.curriculum_mapping enable row level security;
alter table public.content_review_assignments enable row level security;
alter table public.content_decisions enable row level security;
create policy content_items_read on public.content_items for select to authenticated using (public.content_visible(id));
create policy content_versions_read on public.content_versions for select to authenticated using (public.content_visible(content_id));
create policy content_rubrics_read on public.content_rubrics for select to authenticated using (public.content_visible(content_id));
create policy curriculum_mapping_read on public.curriculum_mapping for select to authenticated using (public.content_visible(content_id));
create policy content_assignments_read on public.content_review_assignments for select to authenticated
  using (public.is_admin() or reviewer_id = auth.uid());
create policy content_decisions_read on public.content_decisions for select to authenticated
  using (public.is_admin() or public.is_content_reviewer('internal'));
revoke all on public.content_items, public.content_versions, public.content_rubrics, public.curriculum_mapping,
  public.content_review_assignments, public.content_decisions from anon;
revoke insert, update, delete on public.content_items, public.content_versions, public.content_rubrics, public.curriculum_mapping,
  public.content_review_assignments, public.content_decisions from authenticated;

-- ---------- routes (admin setting) ----------
insert into public.app_config (key, version, value) values
  ('content.route_default', 1, '"admin"'),
  ('content.route_feeds_score', 1, '"admin"');

create function public.content_route_policy_set(p_key text, p_value text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  if p_key not in ('content.route_default', 'content.route_feeds_score') then raise exception 'unknown setting' using errcode = '22023'; end if;
  if p_value not in ('admin', 'external', 'realtime') then raise exception 'unknown route' using errcode = '22023'; end if;
  if p_key = 'content.route_feeds_score' and p_value = 'realtime' then
    raise exception 'content that feeds a score cannot use the real-time route' using errcode = '22023';
  end if;
  insert into public.app_config (key, version, value, created_by)
  select p_key, coalesce(max(version), 0) + 1, to_jsonb(p_value), auth.uid() from public.app_config where key = p_key;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'content.route_policy_set', 'app_config', null);
end $$;

-- ---------- workflow ----------
create function public.content_fingerprint(p_body jsonb) returns text
language sql immutable set search_path = '' as $$
  select md5(lower(regexp_replace(p_body::text, '\s+', '', 'g')))
$$;

create function public.content_create(p_template text, p_topic uuid, p_outcome uuid, p_difficulty text, p_title text,
  p_body jsonb, p_rubric jsonb, p_feeds_score boolean default false, p_source text default 'human', p_model text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  t public.workout_templates;
  v_route text;
  v_id uuid;
begin
  if not (public.is_admin() or public.is_content_reviewer('internal')) then raise exception 'not allowed' using errcode = '42501'; end if;
  select * into t from public.workout_templates where code = p_template and status = 'active';
  if not found then raise exception 'unknown template' using errcode = '22023'; end if;
  if p_outcome is not null and not exists (select 1 from public.learning_outcomes where id = p_outcome and topic_id = p_topic) then
    raise exception 'learning outcome does not belong to this topic' using errcode = '22023';
  end if;
  select value #>> '{}' into v_route from public.app_config_current
    where key = case when p_feeds_score then 'content.route_feeds_score' else 'content.route_default' end;
  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title, approval_route, feeds_score, created_by)
  values (t.code, t.parameter_code, p_topic, p_difficulty, p_title, coalesce(v_route, 'admin'), p_feeds_score, auth.uid())
  returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, model, fingerprint, created_by)
  values (v_id, 1, p_body, p_source, p_model, public.content_fingerprint(p_body), auth.uid());
  insert into public.content_rubrics (content_id, version, steps, hint_ladder, success_criteria)
  values (v_id, 1, p_rubric->'steps', coalesce(p_rubric->'hint_ladder', '[]'::jsonb), coalesce(p_rubric->'success_criteria', '{}'::jsonb));
  if p_outcome is not null then
    insert into public.curriculum_mapping (content_id, learning_outcome_id, mapped_by) values (v_id, p_outcome, auth.uid());
  end if;
  insert into public.audit_events (actor_id, action, entity, entity_id) values (auth.uid(), 'content.created', 'content_items', v_id);
  return v_id;
end $$;

create function public.content_add_version(p_content uuid, p_body jsonb, p_rubric jsonb, p_source text default 'human', p_model text default null)
returns integer language plpgsql security definer set search_path = '' as $$
declare c public.content_items; v integer;
begin
  if not (public.is_admin() or public.is_content_reviewer('internal')) then raise exception 'not allowed' using errcode = '42501'; end if;
  select * into c from public.content_items where id = p_content for update;
  if not found then raise exception 'unknown content' using errcode = '22023'; end if;
  if c.status = 'retired' then raise exception 'this content is retired' using errcode = '22023'; end if;
  v := c.current_version + 1;
  insert into public.content_versions (content_id, version, body, source, model, fingerprint, created_by)
  values (p_content, v, p_body, p_source, p_model, public.content_fingerprint(p_body), auth.uid());
  insert into public.content_rubrics (content_id, version, steps, hint_ladder, success_criteria)
  values (p_content, v, p_rubric->'steps', coalesce(p_rubric->'hint_ladder', '[]'::jsonb), coalesce(p_rubric->'success_criteria', '{}'::jsonb));
  -- Students keep seeing the approved version until the new one is approved.
  update public.content_items set current_version = v, status = case when status = 'approved' then 'approved' else 'draft' end where id = p_content;
  update public.content_review_assignments set status = 'closed' where content_id = p_content and status = 'open';
  return v;
end $$;

create function public.content_set_route(p_content uuid, p_route text) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.content_items;
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  select * into c from public.content_items where id = p_content;
  if not found then raise exception 'unknown content' using errcode = '22023'; end if;
  if p_route not in ('admin', 'external', 'realtime') then raise exception 'unknown route' using errcode = '22023'; end if;
  if c.feeds_score and p_route = 'realtime' then raise exception 'content that feeds a score cannot use the real-time route' using errcode = '22023'; end if;
  update public.content_items set approval_route = p_route where id = p_content;
  insert into public.audit_events (actor_id, action, entity, entity_id) values (auth.uid(), 'content.route_set', 'content_items', p_content);
end $$;

create function public.content_assign_reviewer(p_content uuid, p_reviewer uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  if not exists (select 1 from public.content_reviewers where profile_id = p_reviewer and kind = 'external' and active) then
    raise exception 'not an active external reviewer' using errcode = '22023';
  end if;
  if not exists (select 1 from public.content_items where id = p_content and approval_route = 'external') then
    raise exception 'this content does not use the external route' using errcode = '22023';
  end if;
  insert into public.content_review_assignments (content_id, reviewer_id, assigned_by) values (p_content, p_reviewer, auth.uid())
  on conflict do nothing;
  insert into public.audit_events (actor_id, action, entity, entity_id) values (auth.uid(), 'content.reviewer_assigned', 'content_items', p_content);
end $$;

-- Deterministic checks. A model-assisted check can be added later as advice only; it never approves.
create function public.content_check(p_content uuid, p_version integer) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  c public.content_items; b public.content_versions; r public.content_rubrics;
  out jsonb;
begin
  select * into c from public.content_items where id = p_content;
  select * into b from public.content_versions where content_id = p_content and version = p_version;
  select * into r from public.content_rubrics where content_id = p_content and version = p_version;
  if c.id is null or b.content_id is null then raise exception 'unknown content' using errcode = '22023'; end if;
  out := jsonb_build_object(
    'parameter_matches_template', c.parameter_code = (select parameter_code from public.workout_templates where code = c.template_code),
    'expected_answer_present', b.body ? 'expected_answer',
    'rubric_present', r.content_id is not null,
    'rubric_marks_positive', coalesce((select sum((s->>'marks')::numeric) > 0 from jsonb_array_elements(r.steps) s), false),
    'topic_mapped', c.topic_id is not null,
    'not_duplicate', not exists (select 1 from public.content_versions v2 join public.content_items i2 on i2.id = v2.content_id
      where v2.fingerprint = b.fingerprint and v2.content_id <> p_content and i2.status <> 'retired'));
  return out || jsonb_build_object('passed', not exists (select 1 from jsonb_each(out) e where e.value <> 'true'::jsonb));
end $$;

create function public.content_submit(p_content uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.content_items;
begin
  if not (public.is_admin() or public.is_content_reviewer('internal')) then raise exception 'not allowed' using errcode = '42501'; end if;
  select * into c from public.content_items where id = p_content for update;
  if not found then raise exception 'unknown content' using errcode = '22023'; end if;
  if c.approval_route = 'realtime' then raise exception 'real-time content is not submitted for review' using errcode = '22023'; end if;
  if c.status not in ('draft', 'rejected') then raise exception 'only a draft can be submitted' using errcode = '22023'; end if;
  update public.content_items set status = 'in_review' where id = p_content;
end $$;

create function public.content_decide(p_content uuid, p_version integer, p_decision text, p_note text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare c public.content_items; ch jsonb;
begin
  select * into c from public.content_items where id = p_content for update;
  if not found then raise exception 'unknown content' using errcode = '22023'; end if;
  if c.status <> 'in_review' or p_version <> c.current_version then
    raise exception 'only the current version that is in review can be decided' using errcode = '22023';
  end if;
  if c.approval_route = 'admin' then
    if not (public.is_admin() or public.is_content_reviewer('internal')) then raise exception 'not allowed' using errcode = '42501'; end if;
  elsif c.approval_route = 'external' then
    if not (public.is_content_reviewer('external') and exists (select 1 from public.content_review_assignments a
        where a.content_id = p_content and a.reviewer_id = auth.uid() and a.status = 'open')) then
      raise exception 'this content needs its assigned external reviewer' using errcode = '42501';
    end if;
  else
    raise exception 'real-time content is not approved through review' using errcode = '22023';
  end if;
  if p_decision not in ('approve', 'reject') then raise exception 'unknown decision' using errcode = '22023'; end if;
  if p_decision = 'reject' and coalesce(btrim(p_note), '') = '' then raise exception 'say why it is rejected' using errcode = '22023'; end if;
  ch := public.content_check(p_content, p_version);
  if p_decision = 'approve' and not (ch->>'passed')::boolean then
    raise exception 'the checks have not passed' using errcode = '22023';
  end if;
  insert into public.content_decisions (content_id, version, decision, route, decided_by, note, checks)
  values (p_content, p_version, p_decision, c.approval_route, auth.uid(), p_note, ch);
  update public.content_items set status = case when p_decision = 'approve' then 'approved' else 'rejected' end,
    approved_version = case when p_decision = 'approve' then p_version else approved_version end
    where id = p_content;
  update public.content_review_assignments set status = 'closed' where content_id = p_content and status = 'open';
  insert into public.audit_events (actor_id, action, entity, entity_id) values (auth.uid(), 'content.' || p_decision, 'content_items', p_content);
  return ch;
end $$;

revoke execute on function public.is_content_reviewer(text), public.content_visible(uuid), public.content_fingerprint(jsonb),
  public.admin_set_reviewer(uuid, text, boolean), public.content_route_policy_set(text, text),
  public.content_create(text, uuid, uuid, text, text, jsonb, jsonb, boolean, text, text),
  public.content_add_version(uuid, jsonb, jsonb, text, text), public.content_set_route(uuid, text),
  public.content_assign_reviewer(uuid, uuid), public.content_check(uuid, integer), public.content_submit(uuid),
  public.content_decide(uuid, integer, text, text) from public, anon;
grant execute on function public.is_content_reviewer(text), public.content_visible(uuid),
  public.admin_set_reviewer(uuid, text, boolean), public.content_route_policy_set(text, text),
  public.content_create(text, uuid, uuid, text, text, jsonb, jsonb, boolean, text, text),
  public.content_add_version(uuid, jsonb, jsonb, text, text), public.content_set_route(uuid, text),
  public.content_assign_reviewer(uuid, uuid), public.content_submit(uuid),
  public.content_decide(uuid, integer, text, text) to authenticated;
