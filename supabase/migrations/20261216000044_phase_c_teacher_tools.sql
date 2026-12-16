-- Phase C (first part): batch heatmap with a minimum group size, teacher notes that go to the parent first,
-- a notice board, and question flags that appear only after enough attempts. Nothing here ranks children.

insert into public.app_config (key, version, value) values
  ('teacher.min_group', 1, '5'),
  ('questions.min_attempts', 1, '30');

-- ---------- batch heatmap: counts only, never names, and hidden for small groups ----------
create function public.batch_heatmap(p_batch uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_inst uuid := public.batch_institution(p_batch);
  v_min int := coalesce((select (value #>> '{}')::int from public.app_config where key = 'teacher.min_group' order by version desc limit 1), 5);
  v_total int;
begin
  if v_inst is null or not (public.is_owner(v_inst) or public.teaches_batch(p_batch)) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select count(*) into v_total from public.student_enrollments where batch_id = p_batch and status = 'active';
  return (
    with latest as (
      select distinct on (ar.student_id) ar.student_id, ar.id result_id
      from public.student_enrollments e
      join public.assessment_results ar on ar.student_id = e.student_id and ar.scoring_version = 'cognitive-v1'
      where e.batch_id = p_batch and e.status = 'active'
        and public.educator_can_view(e.student_id, public.topic_subject(ar.topic_id))
      order by ar.student_id, ar.created_at desc),
    per as (
      select ps.parameter_code, ps.band_code, count(*)::int c
      from latest l join public.parameter_scores ps on ps.result_id = l.result_id and ps.status = 'scored'
      group by ps.parameter_code, ps.band_code),
    tot as (select parameter_code, sum(c)::int n, jsonb_object_agg(band_code, c) bands from per group by parameter_code)
    select jsonb_build_object('students', v_total, 'with_results', (select count(*) from latest), 'min_group', v_min,
      'parameters', (
        select jsonb_agg(jsonb_build_object('code', cp.code, 'name', cp.short_name,
          'n', coalesce(t.n, 0), 'shown', coalesce(t.n, 0) >= v_min,
          'bands', case when coalesce(t.n, 0) >= v_min then t.bands end) order by cp.sort_order)
        from public.cognitive_parameters cp left join tot t on t.parameter_code = cp.code)));
end $$;
revoke execute on function public.batch_heatmap(uuid) from public, anon;
grant execute on function public.batch_heatmap(uuid) to authenticated;

-- ---------- teacher notes: to the parent first; the child sees one only if the parent releases it ----------
create table public.teacher_notes (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  institution_id uuid not null references public.institutions (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now(),
  parent_seen_at timestamptz,
  released_to_child_at timestamptz
);
create index teacher_notes_student_idx on public.teacher_notes (student_id, created_at desc);
alter table public.teacher_notes enable row level security;
revoke all on public.teacher_notes from anon, authenticated;

create function public.teacher_note_add(p_student uuid, p_body text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_inst uuid; v_id uuid;
begin
  select e.institution_id into v_inst
    from public.student_enrollments e
    join public.institution_members m on m.institution_id = e.institution_id and m.profile_id = auth.uid() and m.status = 'active'
   where e.student_id = p_student and e.status = 'active'
     and public.educator_can_view(p_student, null) limit 1;
  if v_inst is null then raise exception 'not allowed' using errcode = '42501'; end if;
  if (select count(*) from public.teacher_notes where student_id = p_student and author_id = auth.uid() and created_at > now() - interval '1 day') >= 3 then
    raise exception 'three notes a day is the most for one child';
  end if;
  insert into public.teacher_notes (student_id, institution_id, author_id, body)
  values (p_student, v_inst, auth.uid(), trim(p_body)) returning id into v_id;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'note.sent', 'teacher_notes', v_id, jsonb_build_object('institution_id', v_inst, 'student_id', p_student));
  return v_id;
end $$;

-- A parent reads the notes about their child. Reading marks them seen.
create function public.teacher_notes_for_parent(p_student uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_parent_of(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.teacher_notes set parent_seen_at = now() where student_id = p_student and parent_seen_at is null;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', n.id, 'body', n.body, 'created_at', n.created_at,
             'from', p.full_name, 'centre', i.name, 'released', n.released_to_child_at is not null) order by n.created_at desc)
    from public.teacher_notes n join public.profiles p on p.id = n.author_id join public.institutions i on i.id = n.institution_id
   where n.student_id = p_student), '[]'::jsonb);
end $$;

create function public.teacher_note_release(p_note uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare n public.teacher_notes;
begin
  select * into n from public.teacher_notes where id = p_note;
  if n.id is null or not public.is_parent_of(n.student_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.teacher_notes set released_to_child_at = coalesce(released_to_child_at, now()) where id = p_note;
end $$;

-- The child sees only notes their parent released.
create function public.teacher_notes_for_student(p_student uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.students where id = p_student and profile_id = auth.uid()) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', n.id, 'body', n.body, 'created_at', n.created_at, 'from', p.full_name) order by n.created_at desc)
    from public.teacher_notes n join public.profiles p on p.id = n.author_id
   where n.student_id = p_student and n.released_to_child_at is not null), '[]'::jsonb);
end $$;

-- The teacher sees what they sent, and whether the parent has read it.
create function public.teacher_notes_sent(p_institution uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member(p_institution) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', n.id, 'student', s.full_name, 'body', n.body, 'created_at', n.created_at,
             'seen', n.parent_seen_at is not null) order by n.created_at desc)
    from public.teacher_notes n join public.students s on s.id = n.student_id
   where n.institution_id = p_institution and n.author_id = auth.uid()), '[]'::jsonb);
end $$;

-- ---------- notice board ----------
create table public.notices (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions (id) on delete cascade,
  batch_id uuid references public.batches (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 80),
  body text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '30 days',
  removed_at timestamptz
);
create index notices_inst_idx on public.notices (institution_id, created_at desc);
alter table public.notices enable row level security;
revoke all on public.notices from anon, authenticated;

-- Owners may post to the whole centre or any batch; a teacher only to a batch they teach.
create function public.notice_post(p_institution uuid, p_batch uuid, p_title text, p_body text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not public.is_member(p_institution) then raise exception 'not allowed' using errcode = '42501'; end if;
  if p_batch is not null and public.batch_institution(p_batch) is distinct from p_institution then raise exception 'not allowed' using errcode = '42501'; end if;
  if not public.is_owner(p_institution) and (p_batch is null or not public.teaches_batch(p_batch)) then
    raise exception 'teachers can post only to their own batches' using errcode = '42501';
  end if;
  insert into public.notices (institution_id, batch_id, author_id, title, body)
  values (p_institution, p_batch, auth.uid(), trim(p_title), trim(p_body)) returning id into v_id;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'notice.posted', 'notices', v_id, jsonb_build_object('institution_id', p_institution));
  return v_id;
end $$;

create function public.notice_remove(p_notice uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare n public.notices;
begin
  select * into n from public.notices where id = p_notice;
  if n.id is null or not (n.author_id = auth.uid() or public.is_owner(n.institution_id)) then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.notices set removed_at = now() where id = p_notice and removed_at is null;
end $$;

-- Staff see the notices their role may see: owners all, teachers the centre-wide ones and their own batches.
create function public.notices_for_centre(p_institution uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member(p_institution) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', n.id, 'title', n.title, 'body', n.body, 'created_at', n.created_at,
             'batch', b.name, 'mine', n.author_id = auth.uid()) order by n.created_at desc)
    from public.notices n left join public.batches b on b.id = n.batch_id
   where n.institution_id = p_institution and n.removed_at is null and n.expires_at > now()
     and (public.is_owner(p_institution) or n.batch_id is null or public.teaches_batch(n.batch_id))), '[]'::jsonb);
end $$;

-- A parent sees the notices for the centre and batch their child is enrolled in.
create function public.notices_for_parent(p_student uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_parent_of(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', n.id, 'title', n.title, 'body', n.body, 'created_at', n.created_at,
             'centre', i.name, 'batch', b.name) order by n.created_at desc)
    from public.student_enrollments e
    join public.notices n on n.institution_id = e.institution_id and (n.batch_id is null or n.batch_id = e.batch_id)
    join public.institutions i on i.id = n.institution_id left join public.batches b on b.id = n.batch_id
   where e.student_id = p_student and e.status = 'active' and n.removed_at is null and n.expires_at > now()), '[]'::jsonb);
end $$;

-- ---------- question flags (admin): only after enough attempts, and only a flag, never an automatic change ----------
create function public.question_flags() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_min int := coalesce((select (value #>> '{}')::int from public.app_config where key = 'questions.min_attempts' order by version desc limit 1), 30);
begin
  if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('question_id', x.question_id, 'attempts', x.n, 'percent_full_marks', x.pct,
      'flag', case when x.pct >= 95 then 'very_easy' when x.pct <= 10 then 'very_hard' end) order by x.pct)
    from (select r.question_id, count(*)::int n, round(100.0 * count(*) filter (where r.marks >= r.max_marks) / count(*), 0) pct
            from public.cog_step_responses r group by r.question_id having count(*) >= v_min) x
   where x.pct >= 95 or x.pct <= 10), '[]'::jsonb);
end $$;

revoke execute on function public.teacher_note_add(uuid, text), public.teacher_notes_for_parent(uuid), public.teacher_note_release(uuid),
  public.teacher_notes_for_student(uuid), public.teacher_notes_sent(uuid), public.notice_post(uuid, uuid, text, text), public.notice_remove(uuid),
  public.notices_for_centre(uuid), public.notices_for_parent(uuid), public.question_flags() from public, anon;
grant execute on function public.teacher_note_add(uuid, text), public.teacher_notes_for_parent(uuid), public.teacher_note_release(uuid),
  public.teacher_notes_for_student(uuid), public.teacher_notes_sent(uuid), public.notice_post(uuid, uuid, text, text), public.notice_remove(uuid),
  public.notices_for_centre(uuid), public.notices_for_parent(uuid), public.question_flags() to authenticated;
