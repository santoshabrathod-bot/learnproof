-- Reading text out of attached files, and AI-drafted practice items (one per six-skill workout format) written from approved
-- material. Outside AI is used only if the centre owner switched it on, and only for approved material. Drafts wait for
-- the owner's review. Nothing here reaches a child yet and nothing changes any profile.

alter table public.attachments add column extracted_text text;

create function public.attachment_set_text(p_id uuid, p_text text) returns void
language plpgsql security definer set search_path = '' as $$
declare a public.attachments;
begin
  select * into a from public.attachments where id = p_id;
  if a.id is null or not public.attachment_can_write(a.kind, coalesce(a.material_id, a.paper_id)) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  update public.attachments set extracted_text = nullif(left(trim(coalesce(p_text, '')), 1000000), '') where id = p_id;
end $$;

-- What may be sent to the outside AI: approved material of the caller's own centre, only if the owner switched AI on.
create function public.material_for_ai(p_material uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare m public.study_materials; v_text text;
begin
  select * into m from public.study_materials where id = p_material;
  if m.id is null or m.institution_id is null or not public.is_member(m.institution_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if m.status <> 'approved' then raise exception 'Only approved material can be used for AI drafts.'; end if;
  if not (select ai_material_ok from public.institutions where id = m.institution_id) then
    raise exception 'Outside AI is switched off for this centre.';
  end if;
  select concat_ws(E'\n\n', nullif(m.body, ''),
           (select string_agg(a.extracted_text, E'\n\n' order by a.created_at) from public.attachments a where a.material_id = m.id and a.extracted_text is not null))
    into v_text;
  if coalesce(length(trim(v_text)), 0) < 40 then raise exception 'This material has no readable text yet. Paste the key notes into it.'; end if;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'ai.material_sent', 'study_materials', m.id, jsonb_build_object('institution_id', m.institution_id));
  return jsonb_build_object('title', m.title, 'class_level', m.class_level, 'text', v_text);
end $$;

create table public.material_drafts (
  id uuid primary key default gen_random_uuid(),
  material_id uuid not null references public.study_materials (id) on delete cascade,
  institution_id uuid not null references public.institutions (id) on delete cascade,
  template_code text not null references public.workout_templates (code),
  parameter_code text not null,
  difficulty text not null check (difficulty in ('foundation', 'challenge', 'mastery')),
  title text not null check (char_length(title) between 3 and 150),
  body jsonb not null,
  rubric jsonb not null,
  status text not null default 'draft' check (status in ('draft', 'approved', 'rejected')),
  source text not null default 'ai' check (source in ('ai', 'human')),
  model text,
  note text,
  created_by uuid not null references public.profiles (id) on delete cascade,
  decided_by uuid references public.profiles (id) on delete set null,
  decided_at timestamptz,
  created_at timestamptz not null default now()
);
create index material_drafts_material_idx on public.material_drafts (material_id, status);
alter table public.material_drafts enable row level security;
revoke all on public.material_drafts from anon, authenticated;

create function public.material_draft_add(p_material uuid, p_template text, p_difficulty text, p_title text, p_body jsonb, p_rubric jsonb, p_model text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare m public.study_materials; t public.workout_templates; v_id uuid;
begin
  select * into m from public.study_materials where id = p_material;
  if m.id is null or m.institution_id is null or not public.is_member(m.institution_id) or m.status <> 'approved' then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into t from public.workout_templates where code = p_template;
  if t.code is null then raise exception 'unknown template' using errcode = '22023'; end if;
  insert into public.material_drafts (material_id, institution_id, template_code, parameter_code, difficulty, title, body, rubric, model, created_by)
  values (m.id, m.institution_id, t.code, t.parameter_code, p_difficulty, trim(p_title), p_body, p_rubric, p_model, auth.uid())
  returning id into v_id;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'material_draft.added', 'material_drafts', v_id, jsonb_build_object('institution_id', m.institution_id));
  return v_id;
end $$;

create function public.material_draft_decide(p_draft uuid, p_approve boolean, p_note text) returns void
language plpgsql security definer set search_path = '' as $$
declare d public.material_drafts;
begin
  select * into d from public.material_drafts where id = p_draft;
  if d.id is null or not public.is_owner(d.institution_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.material_drafts set status = case when p_approve then 'approved' else 'rejected' end,
    decided_by = auth.uid(), decided_at = now(), note = left(p_note, 500) where id = p_draft;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), case when p_approve then 'material_draft.approved' else 'material_draft.rejected' end, 'material_drafts', p_draft,
          jsonb_build_object('institution_id', d.institution_id));
end $$;

-- The owner sees every draft of the centre's material; a teacher sees their own and the approved ones.
create function public.material_drafts_for(p_materials uuid[]) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'material_id', d.material_id, 'template', d.template_code, 'parameter', d.parameter_code,
    'difficulty', d.difficulty, 'title', d.title, 'status', d.status, 'note', d.note, 'body', d.body, 'rubric', d.rubric, 'mine', d.created_by = auth.uid())
    order by d.created_at), '[]'::jsonb)
  from public.material_drafts d
  where d.material_id = any (p_materials) and public.is_member(d.institution_id)
    and (public.is_owner(d.institution_id) or d.status = 'approved' or d.created_by = auth.uid())
$$;

revoke execute on function public.attachment_set_text(uuid, text), public.material_for_ai(uuid), public.material_draft_add(uuid, text, text, text, jsonb, jsonb, text),
  public.material_draft_decide(uuid, boolean, text), public.material_drafts_for(uuid[]) from public, anon;
grant execute on function public.attachment_set_text(uuid, text), public.material_for_ai(uuid), public.material_draft_add(uuid, text, text, text, jsonb, jsonb, text),
  public.material_draft_decide(uuid, boolean, text), public.material_drafts_for(uuid[]) to authenticated;
