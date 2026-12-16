-- LearnProof Phase A · organisation profile, teachers limited to their own batches,
-- wider consent purposes with a checked helper, and an activity log for centre owners.
-- Nothing here lets a client write a score. Every function checks who is calling.

-- ---------- 1. organisation profile (white-label basics) ----------
alter table public.institutions
  add column kind text not null default 'tuition_centre' check (kind in ('school', 'tuition_centre')),
  add column tagline text check (tagline is null or char_length(tagline) <= 120),
  add column accent_color text check (accent_color is null or accent_color ~ '^#[0-9a-fA-F]{6}$');

create or replace function public.update_institution_profile(
  p_institution uuid, p_name text, p_city text, p_kind text, p_tagline text, p_accent text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_owner(p_institution) then
    raise exception 'only the owner can change the profile' using errcode = '42501';
  end if;
  if p_kind not in ('school', 'tuition_centre') then
    raise exception 'unknown kind' using errcode = '22023';
  end if;
  update public.institutions
     set name = trim(p_name), city = nullif(trim(p_city), ''), kind = p_kind,
         tagline = nullif(trim(p_tagline), ''), accent_color = nullif(trim(p_accent), '')
   where id = p_institution;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'institution.profile_changed', 'institutions', p_institution,
          jsonb_build_object('institution_id', p_institution));
end $$;

-- The profile is changed through the function above, so the audit entry is never skipped.
drop policy if exists institutions_update on public.institutions;

-- ---------- 2. teachers see only their own batches ----------
create table public.batch_teachers (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.batches (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  assigned_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (batch_id, profile_id)
);
create index batch_teachers_profile_idx on public.batch_teachers (profile_id);
create trigger batch_teachers_updated before update on public.batch_teachers
  for each row execute function public.set_updated_at();
alter table public.batch_teachers enable row level security;

create or replace function public.batch_institution(p_batch uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select institution_id from public.batches where id = p_batch
$$;

create or replace function public.teaches_batch(p_batch uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_batch is not null and exists (
    select 1 from public.batch_teachers bt
    join public.batches b on b.id = bt.batch_id
    join public.institution_members m on m.institution_id = b.institution_id and m.profile_id = bt.profile_id
    where bt.batch_id = p_batch and bt.profile_id = auth.uid() and m.status = 'active')
$$;

-- Owners see every batch in their centre. A teacher sees the batches they teach.
create or replace function public.can_see_batch(p_batch uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_batch is not null and (
    public.is_owner(public.batch_institution(p_batch)) or public.teaches_batch(p_batch))
$$;

create policy batch_teachers_select on public.batch_teachers for select to authenticated using (
  public.is_admin() or public.is_owner(public.batch_institution(batch_id)) or profile_id = auth.uid());

create or replace function public.assign_batch_teacher(p_batch uuid, p_profile uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_inst uuid := public.batch_institution(p_batch);
begin
  if v_inst is null or not public.is_owner(v_inst) then
    raise exception 'only the centre owner can assign teachers' using errcode = '42501';
  end if;
  if not exists (select 1 from public.institution_members
                 where institution_id = v_inst and profile_id = p_profile and status = 'active') then
    raise exception 'that person is not a member of this centre' using errcode = '22023';
  end if;
  insert into public.batch_teachers (batch_id, profile_id, assigned_by)
  values (p_batch, p_profile, auth.uid()) on conflict (batch_id, profile_id) do nothing;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'batch.teacher_assigned', 'batches', p_batch,
          jsonb_build_object('institution_id', v_inst, 'teacher', p_profile));
end $$;

create or replace function public.unassign_batch_teacher(p_batch uuid, p_profile uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_inst uuid := public.batch_institution(p_batch);
begin
  if v_inst is null or not public.is_owner(v_inst) then
    raise exception 'only the centre owner can assign teachers' using errcode = '42501';
  end if;
  delete from public.batch_teachers where batch_id = p_batch and profile_id = p_profile;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'batch.teacher_removed', 'batches', p_batch,
          jsonb_build_object('institution_id', v_inst, 'teacher', p_profile));
end $$;

-- A teacher who creates a batch teaches it. Every new batch is logged.
create or replace function public.on_batch_created() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is not null and public.is_member(new.institution_id) then
    insert into public.batch_teachers (batch_id, profile_id, assigned_by)
    values (new.id, auth.uid(), auth.uid()) on conflict do nothing;
  end if;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'batch.created', 'batches', new.id, jsonb_build_object('institution_id', new.institution_id));
  return new;
end $$;
create trigger batches_after_insert after insert on public.batches
  for each row execute function public.on_batch_created();

create or replace function public.on_enrollment_started() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'enrollment.started', 'student_enrollments', new.id,
          jsonb_build_object('institution_id', new.institution_id));
  return new;
end $$;
create trigger enrollments_after_insert after insert on public.student_enrollments
  for each row execute function public.on_enrollment_started();

create or replace function public.on_member_joined() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'member.joined', 'institution_members', new.id,
          jsonb_build_object('institution_id', new.institution_id, 'role', new.role));
  return new;
end $$;
create trigger members_after_insert after insert on public.institution_members
  for each row execute function public.on_member_joined();

-- Keep today's access for teachers who already exist: they teach every batch in their centre.
-- From now on the owner assigns teachers to batches.
insert into public.batch_teachers (batch_id, profile_id)
select b.id, m.profile_id
  from public.batches b
  join public.institution_members m on m.institution_id = b.institution_id and m.status = 'active'
on conflict do nothing;

-- A teacher sees a student only through a batch they teach (owners see the whole centre),
-- and still needs the parent's unrevoked share grant.
create or replace function public.educator_can_view(p_student uuid, p_subject uuid default null) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.student_enrollments e
    join public.institution_members m on m.institution_id = e.institution_id
    join public.enrollment_share_grants g on g.enrollment_id = e.id and g.revoked_at is null
    where e.student_id = p_student and e.status = 'active'
      and m.profile_id = auth.uid() and m.status = 'active'
      and (m.role = 'owner' or public.teaches_batch(e.batch_id))
      and (p_subject is null or g.subject_id is null or g.subject_id = p_subject))
$$;

drop policy if exists batches_select on public.batches;
create policy batches_select on public.batches for select to authenticated using (
  public.is_admin() or public.is_owner(institution_id) or public.teaches_batch(id));

drop policy if exists enrollments_select on public.student_enrollments;
create policy enrollments_select on public.student_enrollments for select to authenticated using (
  public.is_admin() or public.can_act_for_student(student_id)
  or (status = 'active' and (public.is_owner(institution_id) or public.teaches_batch(batch_id))));

drop policy if exists enrollments_update_batch on public.student_enrollments;
create policy enrollments_update_batch on public.student_enrollments for update to authenticated
  using (status = 'active' and (public.is_owner(institution_id) or public.teaches_batch(batch_id)))
  with check (status = 'active' and (public.is_owner(institution_id) or public.teaches_batch(batch_id))
    and (batch_id is null or exists (select 1 from public.batches b where b.id = batch_id and b.institution_id = student_enrollments.institution_id)));

-- ---------- 3. consent purposes, kept as an append-only log ----------
alter table public.consent_records drop constraint if exists consent_records_purpose_check;
alter table public.consent_records add constraint consent_records_purpose_check
  check (purpose in ('platform_use', 'institution_sharing', 'ai_evaluation',
                     'report_link', 'class_comparison', 'whatsapp_messages'));

-- The latest decision wins. A purpose that was never decided counts as "no".
create or replace function public.consent_state(p_student uuid, p_purpose text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select decision = 'granted' from public.consent_records
      where student_id = p_student and purpose = p_purpose
      order by created_at desc, id desc limit 1), false)
$$;
revoke all on function public.consent_state(uuid, text) from public;
grant execute on function public.consent_state(uuid, text) to authenticated;

-- Only the child's attested parent can change a choice. The wording version is recorded.
create or replace function public.set_consent(p_student uuid, p_purpose text, p_decision text, p_policy text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_parent uuid;
begin
  v_parent := public.require_attested_parent();
  if not public.is_parent_of(p_student) then
    raise exception 'not your child' using errcode = '42501';
  end if;
  if p_purpose not in ('ai_evaluation', 'report_link', 'class_comparison', 'whatsapp_messages') then
    raise exception 'this choice is not changed here' using errcode = '22023';
  end if;
  if p_decision not in ('granted', 'withdrawn') then
    raise exception 'unknown decision' using errcode = '22023';
  end if;
  if p_policy is distinct from public.current_policy_version() then
    raise exception 'consent notice is out of date; reload and review it' using errcode = '22023';
  end if;
  insert into public.consent_records (student_id, parent_id, purpose, policy_version, decision, method)
  values (p_student, v_parent, p_purpose, p_policy, p_decision, 'parent_settings');
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'consent.' || p_decision, 'students', p_student, jsonb_build_object('purpose', p_purpose));
end $$;

-- Used before sending an answer to the AI: does the parent allow written feedback for this child?
create or replace function public.ai_allowed_for_assessment(p_assessment uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.consent_state(a.student_id, 'ai_evaluation')
    from public.assessments a
   where a.id = p_assessment and public.can_act_for_student(a.student_id)
$$;
revoke all on function public.ai_allowed_for_assessment(uuid) from public;
grant execute on function public.ai_allowed_for_assessment(uuid) to authenticated;

-- ---------- 4. activity log for centre owners ----------
create or replace function public.institution_activity(p_institution uuid, p_limit integer default 30)
returns table (created_at timestamptz, action text, actor_name text, detail jsonb)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_owner(p_institution) then
    raise exception 'only the owner can see the activity log' using errcode = '42501';
  end if;
  return query
    select e.created_at, e.action, p.full_name, e.detail
      from public.audit_events e
      left join public.profiles p on p.id = e.actor_id
     where e.detail ->> 'institution_id' = p_institution::text
     order by e.created_at desc
     limit greatest(1, least(coalesce(p_limit, 30), 100));
end $$;
revoke all on function public.institution_activity(uuid, integer) from public;
grant execute on function public.institution_activity(uuid, integer) to authenticated;
