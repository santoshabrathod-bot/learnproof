-- Approved practice drafts can be given to a centre's own students. The centre owner decides, per draft, and can take it back.
-- The item runs through the normal workout player (server-side marking, hint credit, no answer keys sent). It never touches any
-- child's six-skill profile. Only children actively enrolled at that centre see it.

alter table public.content_items alter column topic_id drop not null;
alter table public.content_items add column institution_id uuid references public.institutions (id) on delete cascade;
alter table public.content_items add constraint content_items_scope check (topic_id is not null or institution_id is not null);
create index content_items_inst_idx on public.content_items (institution_id) where institution_id is not null;
alter table public.material_drafts add column content_id uuid references public.content_items (id) on delete set null;

create function public.material_draft_publish(p_draft uuid, p_on boolean) returns uuid
language plpgsql security definer set search_path = '' as $$
declare d public.material_drafts; v_id uuid;
begin
  select * into d from public.material_drafts where id = p_draft;
  if d.id is null or not public.is_owner(d.institution_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  if p_on then
    if d.status <> 'approved' then raise exception 'Approve the draft first.'; end if;
    if d.content_id is not null then
      update public.content_items set status = 'approved' where id = d.content_id;
      return d.content_id;
    end if;
    insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title, status, approval_route, feeds_score,
                                      current_version, approved_version, institution_id, created_by)
    values (d.template_code, d.parameter_code, null, d.difficulty, d.title, 'approved', 'admin', false, 1, 1, d.institution_id, auth.uid())
    returning id into v_id;
    insert into public.content_versions (content_id, version, body, source, model, fingerprint, created_by)
    values (v_id, 1, d.body, 'ai', d.model, public.content_fingerprint(d.body), auth.uid());
    insert into public.content_rubrics (content_id, version, steps, hint_ladder, success_criteria)
    values (v_id, 1, d.rubric->'steps', coalesce(d.rubric->'hint_ladder', '[]'::jsonb), '{}'::jsonb);
    update public.material_drafts set content_id = v_id where id = d.id;
  else
    v_id := d.content_id;
    if v_id is not null then update public.content_items set status = 'retired' where id = v_id; end if;
  end if;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), case when p_on then 'material_draft.published' else 'material_draft.withdrawn' end, 'material_drafts', d.id,
          jsonb_build_object('institution_id', d.institution_id));
  return v_id;
end $$;

-- Drafts list now says whether a draft is with students.
create or replace function public.material_drafts_for(p_materials uuid[]) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'material_id', d.material_id, 'template', d.template_code, 'parameter', d.parameter_code,
    'difficulty', d.difficulty, 'title', d.title, 'status', d.status, 'note', d.note, 'body', d.body, 'rubric', d.rubric, 'mine', d.created_by = auth.uid(),
    'with_students', coalesce((select c.status = 'approved' from public.content_items c where c.id = d.content_id), false))
    order by d.created_at), '[]'::jsonb)
  from public.material_drafts d
  where d.material_id = any (p_materials) and public.is_member(d.institution_id)
    and (public.is_owner(d.institution_id) or d.status = 'approved' or d.created_by = auth.uid())
$$;

-- A child may play a centre's item only while actively enrolled there.
create function public.wk_centre_ok(p_student uuid, p_content public.content_items) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_content.institution_id is not null and p_content.status = 'approved'
     and exists (select 1 from public.student_enrollments e where e.student_id = p_student and e.institution_id = p_content.institution_id and e.status = 'active')
$$;

create or replace function public.wk_available(p_student uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_allow boolean := coalesce((public.config_value('workout.allow_unreviewed'))::boolean, false);
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'content_id', ci.id, 'title', ci.title, 'template', ci.template_code, 'template_name', t.name,
      'parameter', ci.parameter_code, 'difficulty', ci.difficulty, 'minutes', round(t.default_seconds / 60.0),
      'topic', coalesce(tp.title, (select i.name from public.institutions i where i.id = ci.institution_id)),
      'unreviewed', ci.approved_version is null,
      'from_centre', ci.institution_id is not null,
      'open_attempt', (select a.id from public.workout_attempts a where a.student_id = p_student and a.content_id = ci.id and a.status = 'in_progress')
    ) order by ci.parameter_code, ci.title)
    from public.content_items ci
    join public.workout_templates t on t.code = ci.template_code
    left join public.topics tp on tp.id = ci.topic_id
    where ci.status <> 'retired' and ci.approval_route <> 'realtime'
      and (
        (ci.institution_id is null
          and exists (select 1 from public.student_topics st where st.student_id = p_student and st.topic_id = ci.topic_id)
          and (ci.approved_version is not null or (v_allow and ci.status in ('draft', 'in_review'))))
        or public.wk_centre_ok(p_student, ci)
      )
  ), '[]'::jsonb);
end $$;

create or replace function public.wk_start(p_student uuid, p_content uuid) returns uuid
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
  if not found or c.approval_route = 'realtime' or c.status = 'retired' then raise exception 'this workout is not available' using errcode = '22023'; end if;
  if c.institution_id is not null then
    if not public.wk_centre_ok(p_student, c) then raise exception 'this workout is not available' using errcode = '22023'; end if;
  elsif not exists (select 1 from public.student_topics where student_id = p_student and topic_id = c.topic_id) then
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

revoke execute on function public.material_draft_publish(uuid, boolean), public.wk_centre_ok(uuid, public.content_items) from public, anon;
grant execute on function public.material_draft_publish(uuid, boolean), public.wk_centre_ok(uuid, public.content_items) to authenticated;
