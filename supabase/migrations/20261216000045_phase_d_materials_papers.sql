-- Phase D (first part): study material from three sources with review, a centre's own question papers marked the
-- conventional way (teacher enters marks), basic analysis worked out by fixed rules, and solved answers that a
-- teacher reviews. Outside AI is off by default for a centre's own material. Nothing here changes a child's profile.

alter table public.institutions add column ai_material_ok boolean not null default false;

create function public.set_institution_ai(p_institution uuid, p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_owner(p_institution) then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.institutions set ai_material_ok = p_on where id = p_institution;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), case when p_on then 'institution.ai_on' else 'institution.ai_off' end, 'institutions', p_institution,
          jsonb_build_object('institution_id', p_institution));
end $$;

-- ---------- study material: school, tuition centre or the LearnProof team ----------
create table public.study_materials (
  id uuid primary key default gen_random_uuid(),
  source text not null check (source in ('school', 'tuition', 'platform')),
  institution_id uuid references public.institutions (id) on delete cascade,
  class_level smallint not null check (class_level between 5 and 12),
  topic_id uuid references public.topics (id) on delete set null,
  title text not null check (char_length(title) between 3 and 120),
  body text not null check (char_length(body) between 20 and 20000),
  status text not null default 'draft' check (status in ('draft', 'in_review', 'approved', 'retired')),
  author_id uuid not null references public.profiles (id) on delete cascade,
  reviewed_by uuid references public.profiles (id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  check ((source = 'platform') = (institution_id is null))
);
create index study_materials_inst_idx on public.study_materials (institution_id, status);
alter table public.study_materials enable row level security;
revoke all on public.study_materials from anon, authenticated;

create function public.material_add(p_institution uuid, p_class int, p_topic uuid, p_title text, p_body text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_src text; v_id uuid;
begin
  if p_institution is null then
    if not public.is_admin() then raise exception 'not allowed' using errcode = '42501'; end if;
    v_src := 'platform';
  else
    if not public.is_member(p_institution) then raise exception 'not allowed' using errcode = '42501'; end if;
    v_src := case (select kind from public.institutions where id = p_institution) when 'school' then 'school' else 'tuition' end;
  end if;
  insert into public.study_materials (source, institution_id, class_level, topic_id, title, body, author_id)
  values (v_src, p_institution, p_class, p_topic, trim(p_title), trim(p_body), auth.uid()) returning id into v_id;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'material.added', 'study_materials', v_id, jsonb_build_object('institution_id', p_institution));
  return v_id;
end $$;

create function public.material_submit(p_material uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.study_materials set status = 'in_review' where id = p_material and author_id = auth.uid() and status = 'draft';
  if not found then raise exception 'not allowed' using errcode = '42501'; end if;
end $$;

-- Decision by the centre owner, or for LearnProof material by an admin who is not the author.
create function public.material_decide(p_material uuid, p_approve boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.study_materials;
begin
  select * into m from public.study_materials where id = p_material;
  if m.id is null or m.status <> 'in_review' then raise exception 'not in review'; end if;
  if m.institution_id is null then
    if not public.is_admin() or m.author_id = auth.uid() then raise exception 'not allowed' using errcode = '42501'; end if;
  elsif not public.is_owner(m.institution_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  update public.study_materials set status = case when p_approve then 'approved' else 'draft' end,
         reviewed_by = auth.uid(), reviewed_at = now() where id = p_material;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), case when p_approve then 'material.approved' else 'material.sent_back' end, 'study_materials', p_material,
          jsonb_build_object('institution_id', m.institution_id));
end $$;

create function public.material_retire(p_material uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.study_materials;
begin
  select * into m from public.study_materials where id = p_material;
  if m.id is null or not (m.author_id = auth.uid() or (m.institution_id is not null and public.is_owner(m.institution_id)) or (m.institution_id is null and public.is_admin())) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  update public.study_materials set status = 'retired' where id = p_material;
end $$;

-- A centre sees its own material (owner: all; teacher: approved plus their own). Approved LearnProof material is shared with every centre.
create function public.materials_for_centre(p_institution uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member(p_institution) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', m.id, 'source', m.source, 'title', m.title, 'class_level', m.class_level,
      'status', m.status, 'mine', m.author_id = auth.uid(), 'author', p.full_name, 'created_at', m.created_at,
      'excerpt', left(m.body, 160)) order by m.created_at desc)
    from public.study_materials m join public.profiles p on p.id = m.author_id
   where m.status <> 'retired'
     and ((m.institution_id = p_institution and (public.is_owner(p_institution) or m.status = 'approved' or m.author_id = auth.uid()))
          or (m.institution_id is null and m.status = 'approved'))), '[]'::jsonb);
end $$;

-- ---------- a centre's own papers, marked the conventional way ----------
create table public.centre_papers (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions (id) on delete cascade,
  batch_id uuid references public.batches (id) on delete set null,
  title text not null check (char_length(title) between 3 and 120),
  class_level smallint not null check (class_level between 5 and 12),
  created_by uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);
create table public.paper_questions (
  id uuid primary key default gen_random_uuid(),
  paper_id uuid not null references public.centre_papers (id) on delete cascade,
  position smallint not null check (position > 0),
  prompt text not null check (char_length(prompt) between 3 and 1000),
  max_marks numeric(5, 2) not null check (max_marks > 0 and max_marks <= 50),
  solution text check (solution is null or char_length(solution) <= 2000),
  solution_source text check (solution_source in ('teacher', 'ai_draft')),
  solution_reviewed boolean not null default false,
  unique (paper_id, position)
);
create table public.paper_marks (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.paper_questions (id) on delete cascade,
  student_id uuid not null references public.students (id) on delete cascade,
  marks numeric(5, 2) not null check (marks >= 0),
  entered_by uuid not null references public.profiles (id) on delete cascade,
  entered_at timestamptz not null default now(),
  unique (question_id, student_id)
);
alter table public.centre_papers enable row level security;
alter table public.paper_questions enable row level security;
alter table public.paper_marks enable row level security;
revoke all on public.centre_papers, public.paper_questions, public.paper_marks from anon, authenticated;

create function public.paper_can_manage(p_paper uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.centre_papers p where p.id = p_paper
    and ((p.batch_id is null and public.is_owner(p.institution_id))
      or (p.batch_id is not null and (public.is_owner(p.institution_id) or public.teaches_batch(p.batch_id)))))
$$;

-- p_questions: [{"prompt": "...", "marks": 2}, ...]
create function public.paper_create(p_institution uuid, p_batch uuid, p_title text, p_class int, p_questions jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid; q jsonb; i int := 0;
begin
  if not public.is_member(p_institution) then raise exception 'not allowed' using errcode = '42501'; end if;
  if p_batch is not null and public.batch_institution(p_batch) is distinct from p_institution then raise exception 'not allowed' using errcode = '42501'; end if;
  if not public.is_owner(p_institution) and (p_batch is null or not public.teaches_batch(p_batch)) then
    raise exception 'teachers can create papers only for their own batches' using errcode = '42501';
  end if;
  if jsonb_typeof(p_questions) <> 'array' or jsonb_array_length(p_questions) not between 1 and 60 then raise exception 'a paper needs 1 to 60 questions'; end if;
  insert into public.centre_papers (institution_id, batch_id, title, class_level, created_by)
  values (p_institution, p_batch, trim(p_title), p_class, auth.uid()) returning id into v_id;
  for q in select * from jsonb_array_elements(p_questions) loop
    i := i + 1;
    insert into public.paper_questions (paper_id, position, prompt, max_marks)
    values (v_id, i, trim(q->>'prompt'), (q->>'marks')::numeric);
  end loop;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'paper.created', 'centre_papers', v_id, jsonb_build_object('institution_id', p_institution));
  return v_id;
end $$;

-- p_marks: {"<question id>": 1.5, ...}. Only for a child the teacher may see, never above a question's maximum.
create function public.paper_enter_marks(p_paper uuid, p_student uuid, p_marks jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare k text; v numeric; q public.paper_questions; p public.centre_papers;
begin
  if not public.paper_can_manage(p_paper) then raise exception 'not allowed' using errcode = '42501'; end if;
  select * into p from public.centre_papers where id = p_paper;
  if not public.educator_can_view(p_student, null)
     or not exists (select 1 from public.student_enrollments e where e.student_id = p_student and e.institution_id = p.institution_id
                      and e.status = 'active' and (p.batch_id is null or e.batch_id = p.batch_id)) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  for k, v in select key, value::numeric from jsonb_each_text(p_marks) loop
    select * into q from public.paper_questions where id = k::uuid and paper_id = p_paper;
    if q.id is null then raise exception 'unknown question'; end if;
    if v < 0 or v > q.max_marks then raise exception 'marks must be from 0 to %', q.max_marks; end if;
    insert into public.paper_marks (question_id, student_id, marks, entered_by) values (q.id, p_student, v, auth.uid())
    on conflict (question_id, student_id) do update set marks = excluded.marks, entered_by = auth.uid(), entered_at = now();
  end loop;
end $$;

-- Basic analysis by fixed rules: totals, question averages, the questions most children lost marks on.
create function public.paper_summary(p_paper uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare p public.centre_papers;
begin
  if not public.paper_can_manage(p_paper) then raise exception 'not allowed' using errcode = '42501'; end if;
  select * into p from public.centre_papers where id = p_paper;
  return jsonb_build_object(
    'paper', jsonb_build_object('id', p.id, 'title', p.title, 'class_level', p.class_level, 'batch_id', p.batch_id, 'institution_id', p.institution_id),
    'questions', coalesce((
      select jsonb_agg(jsonb_build_object('id', q.id, 'position', q.position, 'prompt', q.prompt, 'max_marks', q.max_marks,
        'solution', q.solution, 'solution_source', q.solution_source, 'solution_reviewed', q.solution_reviewed,
        'answered', coalesce(a.n, 0), 'avg_percent', a.pct) order by q.position)
      from public.paper_questions q
      left join lateral (select count(*)::int n, round(100 * avg(m.marks / q.max_marks), 0) pct
                           from public.paper_marks m where m.question_id = q.id
                            and public.educator_can_view(m.student_id, null)) a on true
      where q.paper_id = p_paper), '[]'::jsonb),
    'students', coalesce((
      select jsonb_agg(jsonb_build_object('student_id', s.id, 'name', s.full_name, 'marks', t.total, 'out_of', t.mx,
        'entered', t.n, 'marks_by_question', t.by_q) order by s.full_name)
      from public.student_enrollments e join public.students s on s.id = e.student_id
      left join lateral (
        select sum(m.marks) total, sum(q.max_marks) mx, count(*)::int n, jsonb_object_agg(q.id, m.marks) by_q
          from public.paper_marks m join public.paper_questions q on q.id = m.question_id
         where q.paper_id = p_paper and m.student_id = s.id) t on true
      where e.institution_id = p.institution_id and e.status = 'active' and (p.batch_id is null or e.batch_id = p.batch_id)
        and public.educator_can_view(s.id, null)), '[]'::jsonb));
end $$;

-- Solved answers: a teacher writes one, or an AI draft is stored for review. Only a reviewed solution reaches a parent.
create function public.paper_solution_set(p_question uuid, p_solution text, p_source text, p_reviewed boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_paper uuid;
begin
  select paper_id into v_paper from public.paper_questions where id = p_question;
  if v_paper is null or not public.paper_can_manage(v_paper) then raise exception 'not allowed' using errcode = '42501'; end if;
  if p_source not in ('teacher', 'ai_draft') then raise exception 'unknown source'; end if;
  update public.paper_questions set solution = trim(p_solution), solution_source = p_source,
         solution_reviewed = (p_source = 'teacher' and p_reviewed) where id = p_question;
end $$;

create function public.paper_solution_approve(p_question uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_paper uuid;
begin
  select paper_id into v_paper from public.paper_questions where id = p_question and solution is not null;
  if v_paper is null or not public.paper_can_manage(v_paper) then raise exception 'not allowed' using errcode = '42501'; end if;
  update public.paper_questions set solution_reviewed = true where id = p_question;
end $$;

-- What may leave the server for solved-answer drafts: only question wording, and only if the owner switched this on.
create function public.paper_for_ai(p_paper uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare p public.centre_papers;
begin
  if not public.paper_can_manage(p_paper) then raise exception 'not allowed' using errcode = '42501'; end if;
  select * into p from public.centre_papers where id = p_paper;
  if not (select ai_material_ok from public.institutions where id = p.institution_id) then
    raise exception 'outside AI is switched off for this centre';
  end if;
  return jsonb_build_object('class_level', p.class_level, 'questions', coalesce((
    select jsonb_agg(jsonb_build_object('id', q.id, 'n', q.position, 'prompt', q.prompt, 'marks', q.max_marks) order by q.position)
      from public.paper_questions q where q.paper_id = p_paper and (q.solution is null or q.solution_source = 'ai_draft')), '[]'::jsonb));
end $$;

create function public.papers_for_centre(p_institution uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member(p_institution) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', p.id, 'title', p.title, 'class_level', p.class_level, 'batch', b.name,
      'created_at', p.created_at) order by p.created_at desc)
    from public.centre_papers p left join public.batches b on b.id = p.batch_id
   where p.institution_id = p_institution and public.paper_can_manage(p.id)), '[]'::jsonb);
end $$;

-- A parent sees their own child's marks and the reviewed solutions.
create function public.papers_for_parent(p_student uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_parent_of(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('paper', p.title, 'centre', i.name, 'when', p.created_at, 'marks', t.total, 'out_of', t.mx,
      'questions', t.qs) order by p.created_at desc)
    from public.centre_papers p join public.institutions i on i.id = p.institution_id
    join lateral (
      select sum(m.marks) total, sum(q.max_marks) mx,
             jsonb_agg(jsonb_build_object('position', q.position, 'prompt', q.prompt, 'marks', m.marks, 'max', q.max_marks,
               'solution', case when q.solution_reviewed then q.solution end) order by q.position) qs
        from public.paper_marks m join public.paper_questions q on q.id = m.question_id
       where q.paper_id = p.id and m.student_id = p_student) t on t.total is not null), '[]'::jsonb);
end $$;

revoke execute on function public.set_institution_ai(uuid, boolean), public.material_add(uuid, int, uuid, text, text), public.material_submit(uuid),
  public.material_decide(uuid, boolean), public.material_retire(uuid), public.materials_for_centre(uuid), public.paper_can_manage(uuid),
  public.paper_create(uuid, uuid, text, int, jsonb), public.paper_enter_marks(uuid, uuid, jsonb), public.paper_summary(uuid),
  public.paper_solution_set(uuid, text, text, boolean), public.paper_solution_approve(uuid), public.paper_for_ai(uuid),
  public.papers_for_centre(uuid), public.papers_for_parent(uuid) from public, anon;
grant execute on function public.set_institution_ai(uuid, boolean), public.material_add(uuid, int, uuid, text, text), public.material_submit(uuid),
  public.material_decide(uuid, boolean), public.material_retire(uuid), public.materials_for_centre(uuid),
  public.paper_create(uuid, uuid, text, int, jsonb), public.paper_enter_marks(uuid, uuid, jsonb), public.paper_summary(uuid),
  public.paper_solution_set(uuid, text, text, boolean), public.paper_solution_approve(uuid), public.paper_for_ai(uuid),
  public.papers_for_centre(uuid), public.papers_for_parent(uuid) to authenticated;
