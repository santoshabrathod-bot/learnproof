-- LearnProof Phase 1 · 0005 access control: helpers, RLS policies, RPCs.
-- Reads go through RLS. Multi-table writes go through security-definer RPCs
-- that check the caller themselves; tables have no direct insert policies
-- unless listed here.

-- ---------- helpers ----------
create or replace function public.my_role() returns public.user_role
language sql stable security definer set search_path = '' as $$
  select role from public.profiles where id = auth.uid()
$$;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin')
$$;

create or replace function public.my_parent_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select id from public.parents where profile_id = auth.uid()
$$;

create or replace function public.my_student_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select id from public.students where profile_id = auth.uid()
$$;

create or replace function public.is_parent_of(p_student uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.student_parent_links l
    join public.parents p on p.id = l.parent_id
    where l.student_id = p_student and l.status = 'active' and p.profile_id = auth.uid())
$$;

create or replace function public.is_member(p_institution uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.institution_members
    where institution_id = p_institution and profile_id = auth.uid() and status = 'active')
$$;

create or replace function public.is_owner(p_institution uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.institution_members
    where institution_id = p_institution and profile_id = auth.uid() and status = 'active' and role = 'owner')
$$;

-- Educator access: active enrolment in a centre the caller belongs to, with an
-- unrevoked share grant covering the subject (null subject = any grant).
create or replace function public.educator_can_view(p_student uuid, p_subject uuid default null) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.student_enrollments e
    join public.institution_members m on m.institution_id = e.institution_id
    join public.enrollment_share_grants g on g.enrollment_id = e.id and g.revoked_at is null
    where e.student_id = p_student and e.status = 'active'
      and m.profile_id = auth.uid() and m.status = 'active'
      and (p_subject is null or g.subject_id is null or g.subject_id = p_subject))
$$;

create or replace function public.can_view_student(p_student uuid, p_subject uuid default null) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_admin()
    or exists (select 1 from public.students where id = p_student and profile_id = auth.uid())
    or public.is_parent_of(p_student)
    or public.educator_can_view(p_student, p_subject)
$$;

create or replace function public.can_act_for_student(p_student uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.students where id = p_student and profile_id = auth.uid())
    or public.is_parent_of(p_student)
$$;

create or replace function public.gen_code() returns text
language plpgsql volatile set search_path = '' as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  result text := '';
  b bytea := extensions.gen_random_bytes(8);
begin
  for i in 0..7 loop
    result := result || substr(alphabet, (get_byte(b, i) % 32) + 1, 1);
  end loop;
  return result;
end $$;

-- ---------- enable RLS everywhere ----------
alter table public.profiles enable row level security;
alter table public.parents enable row level security;
alter table public.students enable row level security;
alter table public.student_parent_links enable row level security;
alter table public.consent_records enable row level security;
alter table public.link_invites enable row level security;
alter table public.audit_events enable row level security;
alter table public.curriculum_boards enable row level security;
alter table public.academic_years enable row level security;
alter table public.curriculum_versions enable row level security;
alter table public.classes enable row level security;
alter table public.subjects enable row level security;
alter table public.class_subjects enable row level security;
alter table public.chapters enable row level security;
alter table public.topics enable row level security;
alter table public.learning_outcomes enable row level security;
alter table public.student_topics enable row level security;
alter table public.institutions enable row level security;
alter table public.institution_members enable row level security;
alter table public.batches enable row level security;
alter table public.student_enrollments enable row level security;
alter table public.enrollment_share_grants enable row level security;
alter table public.institution_invites enable row level security;
alter table public.app_config enable row level security;
alter table public.plans enable row level security;

-- ---------- identity ----------
create policy profiles_select on public.profiles for select to authenticated using (
  id = auth.uid() or public.is_admin()
  or exists (select 1 from public.institution_members a join public.institution_members b
             on a.institution_id = b.institution_id
             where a.profile_id = auth.uid() and a.status = 'active' and b.profile_id = profiles.id));
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

create policy parents_select on public.parents for select to authenticated using (
  profile_id = auth.uid() or public.is_admin());

create policy students_select on public.students for select to authenticated using (
  public.can_view_student(id));

create policy spl_select on public.student_parent_links for select to authenticated using (
  public.is_admin() or parent_id = public.my_parent_id()
  or student_id = public.my_student_id());

create policy consent_select on public.consent_records for select to authenticated using (
  public.is_admin() or public.is_parent_of(student_id) or student_id = public.my_student_id());

create policy link_invites_select on public.link_invites for select to authenticated using (
  created_by = auth.uid() or public.is_admin());

create policy audit_select on public.audit_events for select to authenticated using (public.is_admin());

-- ---------- curriculum: readable by signed-in users, writable by admins ----------
create policy boards_read on public.curriculum_boards for select to authenticated using (true);
create policy years_read on public.academic_years for select to authenticated using (true);
create policy versions_read on public.curriculum_versions for select to authenticated using (true);
create policy classes_read on public.classes for select to authenticated using (true);
create policy subjects_read on public.subjects for select to authenticated using (true);
create policy class_subjects_read on public.class_subjects for select to authenticated using (true);
create policy chapters_read on public.chapters for select to authenticated using (true);
create or replace function public.topic_subject(p_topic uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select c.subject_id from public.topics t join public.chapters c on c.id = t.chapter_id where t.id = p_topic
$$;

-- Custom topics under review are visible to anyone who can see a student who registered them.
create or replace function public.topic_visible_via_student(p_topic uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.student_topics st where st.topic_id = p_topic
                 and public.can_view_student(st.student_id, public.topic_subject(p_topic)))
$$;

create policy topics_read on public.topics for select to authenticated using (
  status = 'active' or created_by = auth.uid() or public.is_admin()
  or public.topic_visible_via_student(id));
create policy outcomes_read on public.learning_outcomes for select to authenticated using (true);

create policy boards_admin on public.curriculum_boards for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy years_admin on public.academic_years for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy versions_admin on public.curriculum_versions for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy classes_admin on public.classes for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy subjects_admin on public.subjects for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy class_subjects_admin on public.class_subjects for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy chapters_admin on public.chapters for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy topics_admin on public.topics for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy outcomes_admin on public.learning_outcomes for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy student_topics_select on public.student_topics for select to authenticated using (
  public.can_view_student(student_id, public.topic_subject(topic_id)));

-- ---------- institutions ----------
create policy institutions_select on public.institutions for select to authenticated using (
  public.is_admin() or public.is_member(id)
  or exists (select 1 from public.student_enrollments e where e.institution_id = institutions.id
             and public.can_act_for_student(e.student_id)));
create policy institutions_update on public.institutions for update to authenticated
  using (public.is_owner(id)) with check (public.is_owner(id));

create policy members_select on public.institution_members for select to authenticated using (
  public.is_admin() or public.is_member(institution_id));
create policy members_update_owner on public.institution_members for update to authenticated
  using (public.is_owner(institution_id) and profile_id <> auth.uid())
  with check (public.is_owner(institution_id) and role = 'teacher');

create policy batches_select on public.batches for select to authenticated using (
  public.is_admin() or public.is_member(institution_id));
create policy batches_insert on public.batches for insert to authenticated with check (public.is_member(institution_id));
create policy batches_update on public.batches for update to authenticated
  using (public.is_member(institution_id)) with check (public.is_member(institution_id));

create policy enrollments_select on public.student_enrollments for select to authenticated using (
  public.is_admin() or public.can_act_for_student(student_id)
  or (status = 'active' and public.is_member(institution_id)));
-- Teachers may move an enrolled student between their own batches.
create policy enrollments_update_batch on public.student_enrollments for update to authenticated
  using (status = 'active' and public.is_member(institution_id))
  with check (status = 'active' and public.is_member(institution_id)
    and (batch_id is null or exists (select 1 from public.batches b where b.id = batch_id and b.institution_id = student_enrollments.institution_id)));

create policy grants_select on public.enrollment_share_grants for select to authenticated using (
  exists (select 1 from public.student_enrollments e where e.id = enrollment_id
    and (public.is_admin() or public.can_act_for_student(e.student_id) or public.is_member(e.institution_id))));

create policy invites_select on public.institution_invites for select to authenticated using (
  public.is_member(institution_id) or public.is_admin());

-- ---------- config ----------
create policy config_read on public.app_config for select to authenticated using (true);
create policy config_admin_insert on public.app_config for insert to authenticated with check (public.is_admin());
create policy plans_read on public.plans for select to anon, authenticated using (is_active or public.is_admin());
create policy plans_admin on public.plans for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Only teachers may change batch_id on an enrolment; nothing else.
create or replace function public.guard_enrollment_update()
returns trigger language plpgsql as $$
begin
  if coalesce(auth.role(), '') = 'service_role' or current_setting('learnproof.rpc', true) = 'on' then
    return new;
  end if;
  if (new.student_id, new.institution_id, new.status, new.started_at, new.ended_at, new.approved_by_parent_id)
     is distinct from (old.student_id, old.institution_id, old.status, old.started_at, old.ended_at, old.approved_by_parent_id) then
    raise exception 'only the batch can be changed directly' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger enrollments_guard before update on public.student_enrollments for each row execute function public.guard_enrollment_update();

-- ---------- RPCs ----------
create or replace function public.require_role(p_role public.user_role) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if public.my_role() is distinct from p_role then
    raise exception 'this action needs a % account', p_role using errcode = '42501';
  end if;
end $$;

create or replace function public.current_policy_version() returns text
language sql stable security definer set search_path = '' as $$
  select value #>> '{}' from public.app_config_current where key = 'consent.policy_version'
$$;

create or replace function public.attest_adult() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('parent');
  update public.parents set adult_attested_at = coalesce(adult_attested_at, now()) where profile_id = auth.uid();
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'parent.adult_attested', 'parents', public.my_parent_id());
end $$;

create or replace function public.require_attested_parent() returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare v_parent uuid;
begin
  perform public.require_role('parent');
  select id into v_parent from public.parents where profile_id = auth.uid() and adult_attested_at is not null;
  if v_parent is null then
    raise exception 'confirm you are an adult parent or guardian first' using errcode = '42501';
  end if;
  return v_parent;
end $$;

create or replace function public.grant_platform_consent(p_student uuid, p_parent uuid, p_method text, p_policy text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.consent_records (student_id, parent_id, purpose, policy_version, decision, method)
  values (p_student, p_parent, 'platform_use', p_policy, 'granted', p_method),
         (p_student, p_parent, 'ai_evaluation', p_policy, 'granted', p_method);
  update public.students set consent_status = 'granted' where id = p_student;
end $$;
revoke all on function public.grant_platform_consent(uuid, uuid, text, text) from public;

-- Parent creates a child record and consents in one step.
create or replace function public.create_child(
  p_full_name text, p_class_level smallint, p_date_of_birth date, p_relationship text, p_policy_version text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_parent uuid; v_student uuid;
begin
  v_parent := public.require_attested_parent();
  if p_policy_version is distinct from public.current_policy_version() then
    raise exception 'consent notice is out of date; reload and review it' using errcode = '22023';
  end if;
  insert into public.students (full_name, class_level, date_of_birth, created_by)
  values (trim(p_full_name), p_class_level, p_date_of_birth, auth.uid())
  returning id into v_student;
  insert into public.student_parent_links (student_id, parent_id, relationship, status, verified_at)
  values (v_student, v_parent, coalesce(p_relationship, 'parent'), 'active', now());
  perform public.grant_platform_consent(v_student, v_parent, 'parent_created_child', p_policy_version);
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'student.created_by_parent', 'students', v_student);
  return v_student;
end $$;

-- Parent gets a one-time code the child uses to claim the record with their own login.
create or replace function public.create_student_claim_code(p_student uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare v_code text;
begin
  perform public.require_attested_parent();
  if not public.is_parent_of(p_student) then
    raise exception 'not your child' using errcode = '42501';
  end if;
  if exists (select 1 from public.students where id = p_student and profile_id is not null) then
    raise exception 'this child already has a login' using errcode = '22023';
  end if;
  v_code := public.gen_code();
  insert into public.link_invites (kind, code, student_id, created_by) values ('student_claim', v_code, p_student, auth.uid());
  return v_code;
end $$;

create or replace function public.claim_student_record(p_code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_inv public.link_invites;
begin
  perform public.require_role('student');
  if public.my_student_id() is not null then
    raise exception 'your account already has a student record' using errcode = '22023';
  end if;
  select * into v_inv from public.link_invites
   where code = upper(trim(p_code)) and kind = 'student_claim' and used_at is null and expires_at > now()
   for update;
  if v_inv.id is null then
    raise exception 'code not valid or expired' using errcode = '22023';
  end if;
  update public.students set profile_id = auth.uid() where id = v_inv.student_id and profile_id is null;
  if not found then
    raise exception 'this record is already claimed' using errcode = '22023';
  end if;
  update public.link_invites set used_at = now(), used_by = auth.uid() where id = v_inv.id;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'student.claimed', 'students', v_inv.student_id);
  return v_inv.student_id;
end $$;

-- A student signing up on their own. Consent stays pending until a parent links.
create or replace function public.create_own_student_record(p_class_level smallint, p_date_of_birth date)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_student uuid;
begin
  perform public.require_role('student');
  if public.my_student_id() is not null then
    raise exception 'your account already has a student record' using errcode = '22023';
  end if;
  insert into public.students (profile_id, full_name, class_level, date_of_birth, created_by)
  select auth.uid(), full_name, p_class_level, p_date_of_birth, auth.uid() from public.profiles where id = auth.uid()
  returning id into v_student;
  return v_student;
end $$;

create or replace function public.create_parent_link_code() returns text
language plpgsql security definer set search_path = '' as $$
declare v_student uuid; v_code text;
begin
  perform public.require_role('student');
  v_student := public.my_student_id();
  if v_student is null then
    raise exception 'set up your student profile first' using errcode = '22023';
  end if;
  v_code := public.gen_code();
  insert into public.link_invites (kind, code, student_id, created_by) values ('parent_link', v_code, v_student, auth.uid());
  return v_code;
end $$;

create or replace function public.redeem_parent_link_code(p_code text, p_relationship text, p_policy_version text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_parent uuid; v_inv public.link_invites;
begin
  v_parent := public.require_attested_parent();
  if p_policy_version is distinct from public.current_policy_version() then
    raise exception 'consent notice is out of date; reload and review it' using errcode = '22023';
  end if;
  select * into v_inv from public.link_invites
   where code = upper(trim(p_code)) and kind = 'parent_link' and used_at is null and expires_at > now()
   for update;
  if v_inv.id is null then
    raise exception 'code not valid or expired' using errcode = '22023';
  end if;
  insert into public.student_parent_links (student_id, parent_id, relationship, status, verified_at)
  values (v_inv.student_id, v_parent, coalesce(p_relationship, 'parent'), 'active', now())
  on conflict (student_id, parent_id) do update set status = 'active', verified_at = now();
  perform public.grant_platform_consent(v_inv.student_id, v_parent, 'parent_invite_code', p_policy_version);
  update public.link_invites set used_at = now(), used_by = auth.uid() where id = v_inv.id;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'parent.linked', 'students', v_inv.student_id);
  return v_inv.student_id;
end $$;

create or replace function public.create_institution(p_name text, p_city text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_inst uuid;
begin
  perform public.require_role('educator');
  insert into public.institutions (name, city, created_by) values (trim(p_name), nullif(trim(p_city), ''), auth.uid())
  returning id into v_inst;
  insert into public.institution_members (institution_id, profile_id, role) values (v_inst, auth.uid(), 'owner');
  insert into public.audit_events (actor_id, action, entity, entity_id) values (auth.uid(), 'institution.created', 'institutions', v_inst);
  return v_inst;
end $$;

create or replace function public.create_institution_invite(
  p_institution uuid, p_kind text, p_batch uuid default null, p_max_uses integer default 1) returns text
language plpgsql security definer set search_path = '' as $$
declare v_code text;
begin
  if p_kind = 'teacher' and not public.is_owner(p_institution) then
    raise exception 'only the centre owner can invite teachers' using errcode = '42501';
  end if;
  if p_kind = 'student' and not public.is_member(p_institution) then
    raise exception 'not a member of this centre' using errcode = '42501';
  end if;
  if p_kind not in ('teacher', 'student') then
    raise exception 'unknown invite kind' using errcode = '22023';
  end if;
  if p_batch is not null and not exists (select 1 from public.batches where id = p_batch and institution_id = p_institution) then
    raise exception 'batch not in this centre' using errcode = '22023';
  end if;
  v_code := public.gen_code();
  insert into public.institution_invites (institution_id, kind, code, batch_id, created_by, max_uses)
  values (p_institution, p_kind, v_code, p_batch, auth.uid(), greatest(1, least(coalesce(p_max_uses, 1), 500)));
  return v_code;
end $$;

create or replace function public.redeem_teacher_invite(p_code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_inv public.institution_invites;
begin
  perform public.require_role('educator');
  select * into v_inv from public.institution_invites
   where code = upper(trim(p_code)) and kind = 'teacher' and expires_at > now() and use_count < max_uses
   for update;
  if v_inv.id is null then
    raise exception 'code not valid or expired' using errcode = '22023';
  end if;
  insert into public.institution_members (institution_id, profile_id, role)
  values (v_inv.institution_id, auth.uid(), 'teacher')
  on conflict (institution_id, profile_id) do update set status = 'active';
  update public.institution_invites set use_count = use_count + 1 where id = v_inv.id;
  return v_inv.institution_id;
end $$;

-- A parent enrols their child at a centre with the centre's code and agrees to
-- share results. Only a parent can do this, so sharing always has consent.
create or replace function public.redeem_student_invite(p_code text, p_student uuid, p_policy_version text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_parent uuid; v_inv public.institution_invites; v_enr uuid;
begin
  v_parent := public.require_attested_parent();
  if not public.is_parent_of(p_student) then
    raise exception 'not your child' using errcode = '42501';
  end if;
  if p_policy_version is distinct from public.current_policy_version() then
    raise exception 'consent notice is out of date; reload and review it' using errcode = '22023';
  end if;
  select * into v_inv from public.institution_invites
   where code = upper(trim(p_code)) and kind = 'student' and expires_at > now() and use_count < max_uses
   for update;
  if v_inv.id is null then
    raise exception 'code not valid or expired' using errcode = '22023';
  end if;
  perform set_config('learnproof.rpc', 'on', true);
  select id into v_enr from public.student_enrollments
   where student_id = p_student and institution_id = v_inv.institution_id and status = 'active';
  if v_enr is null then
    insert into public.student_enrollments (student_id, institution_id, batch_id, approved_by_parent_id)
    values (p_student, v_inv.institution_id, v_inv.batch_id, v_parent) returning id into v_enr;
  end if;
  if not exists (select 1 from public.enrollment_share_grants where enrollment_id = v_enr and revoked_at is null) then
    insert into public.enrollment_share_grants (enrollment_id, subject_id, granted_by_parent_id) values (v_enr, null, v_parent);
  end if;
  insert into public.consent_records (student_id, parent_id, purpose, policy_version, decision, method, context)
  values (p_student, v_parent, 'institution_sharing', p_policy_version, 'granted', 'parent_invite_code',
          jsonb_build_object('institution_id', v_inv.institution_id, 'enrollment_id', v_enr));
  update public.institution_invites set use_count = use_count + 1 where id = v_inv.id;
  perform set_config('learnproof.rpc', 'off', true);
  return v_enr;
end $$;

-- Parent or centre owner ends an enrolment. History stays with the student.
create or replace function public.end_enrollment(p_enrollment uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_enr public.student_enrollments; v_parent uuid;
begin
  select * into v_enr from public.student_enrollments where id = p_enrollment for update;
  if v_enr.id is null or v_enr.status <> 'active' then
    raise exception 'enrolment not active' using errcode = '22023';
  end if;
  if not (public.is_parent_of(v_enr.student_id) or public.is_owner(v_enr.institution_id)) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  v_parent := public.my_parent_id();
  perform set_config('learnproof.rpc', 'on', true);
  update public.student_enrollments set status = 'ended', ended_at = now() where id = p_enrollment;
  update public.enrollment_share_grants set revoked_at = now() where enrollment_id = p_enrollment and revoked_at is null;
  perform set_config('learnproof.rpc', 'off', true);
  if v_parent is not null then
    insert into public.consent_records (student_id, parent_id, purpose, policy_version, decision, method, context)
    values (v_enr.student_id, v_parent, 'institution_sharing', public.current_policy_version(), 'withdrawn', 'parent_settings',
            jsonb_build_object('institution_id', v_enr.institution_id, 'enrollment_id', p_enrollment));
  end if;
  insert into public.audit_events (actor_id, action, entity, entity_id) values (auth.uid(), 'enrollment.ended', 'student_enrollments', p_enrollment);
end $$;

-- Register a topic learned elsewhere. Student or linked parent; consent required.
create or replace function public.register_topic(
  p_student uuid, p_topic uuid, p_source public.learning_source, p_learned_on date, p_confidence smallint default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not public.can_act_for_student(p_student) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.students where id = p_student and consent_status = 'granted') then
    raise exception 'a parent must link and give consent before topics can be registered' using errcode = '42501';
  end if;
  if p_learned_on > current_date or p_learned_on < current_date - interval '3 years' then
    raise exception 'date learned must be within the last 3 years and not in the future' using errcode = '22023';
  end if;
  if not exists (select 1 from public.topics where id = p_topic and (status = 'active' or created_by = auth.uid())) then
    raise exception 'topic not found' using errcode = '22023';
  end if;
  insert into public.student_topics (student_id, topic_id, learning_source, learned_on, confidence, registered_by)
  values (p_student, p_topic, p_source, p_learned_on, p_confidence, auth.uid())
  on conflict (student_id, topic_id) do update
    set learning_source = excluded.learning_source, learned_on = excluded.learned_on,
        confidence = excluded.confidence, registered_by = excluded.registered_by
  returning id into v_id;
  return v_id;
end $$;

-- Manual entry when a topic is missing from the curriculum list.
create or replace function public.register_custom_topic(
  p_student uuid, p_chapter uuid, p_title text, p_source public.learning_source, p_learned_on date, p_confidence smallint default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_topic uuid;
begin
  if not public.can_act_for_student(p_student) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not exists (select 1 from public.chapters where id = p_chapter) then
    raise exception 'chapter not found' using errcode = '22023';
  end if;
  select id into v_topic from public.topics where chapter_id = p_chapter and lower(title) = lower(trim(p_title))
    and (status = 'active' or created_by = auth.uid()) limit 1;
  if v_topic is null then
    insert into public.topics (chapter_id, title, is_custom, status, created_by, sort_order)
    values (p_chapter, trim(p_title), true, 'pending_review', auth.uid(), 999) returning id into v_topic;
  end if;
  return public.register_topic(p_student, v_topic, p_source, p_learned_on, p_confidence);
end $$;

-- Anonymous visitors only read plan prices; everything else needs sign-in.
revoke all on all tables in schema public from anon;
grant select on public.plans to anon;

-- Lock down function execution: helpers are callable by signed-in users only.
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.my_role(), public.is_admin(), public.my_parent_id(), public.my_student_id(),
  public.is_parent_of(uuid), public.is_member(uuid), public.is_owner(uuid),
  public.educator_can_view(uuid, uuid), public.can_view_student(uuid, uuid), public.can_act_for_student(uuid),
  public.attest_adult(), public.create_child(text, smallint, date, text, text),
  public.create_student_claim_code(uuid), public.claim_student_record(text),
  public.create_own_student_record(smallint, date), public.create_parent_link_code(),
  public.redeem_parent_link_code(text, text, text), public.create_institution(text, text),
  public.create_institution_invite(uuid, text, uuid, integer), public.redeem_teacher_invite(text),
  public.redeem_student_invite(text, uuid, text), public.end_enrollment(uuid),
  public.register_topic(uuid, uuid, public.learning_source, date, smallint),
  public.register_custom_topic(uuid, uuid, text, public.learning_source, date, smallint),
  public.current_policy_version(), public.topic_subject(uuid), public.topic_visible_via_student(uuid)
to authenticated;
-- Trigger functions run as their owner; keep the auth trigger executable by the auth service.
grant execute on function public.handle_new_user() to supabase_auth_admin;
