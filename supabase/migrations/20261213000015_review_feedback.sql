-- LearnProof Phase 3 · 0015 written feedback on wrong answers.
-- The text is written by an AI model on the server, checked against the stored answer key
-- by the application, and saved once. It never changes a score. The model and prompt version
-- are kept with it so a later change can be traced.

create table public.review_feedback (
  assessment_id uuid primary key references public.assessments (id) on delete cascade,
  student_id uuid not null references public.students (id) on delete cascade,
  topic_id uuid not null references public.topics (id) on delete restrict,
  items jsonb not null,            -- [{"n": 3, "question_id": "...", "text": "...", "status": "validated"|"needs_review"}]
  model text not null,
  prompt_version text not null,
  validation_status text not null check (validation_status in ('validated', 'needs_review')),
  generated_at timestamptz not null default now()
);
create trigger feedback_append_only before update or delete on public.review_feedback for each row execute function public.reject_mutation();
alter table public.review_feedback enable row level security;
create policy feedback_select on public.review_feedback for select to authenticated
  using (public.can_view_student(student_id, public.topic_subject(topic_id)));
revoke all on public.review_feedback from anon;
revoke insert, update, delete on public.review_feedback from authenticated;

create or replace function public.save_review_feedback(p_assessment uuid, p_items jsonb, p_model text, p_prompt text)
returns void language plpgsql security definer set search_path = '' as $$
declare a public.assessments%rowtype;
begin
  select * into a from public.assessments where id = p_assessment;
  if not found or not public.can_act_for_student(a.student_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if a.status <> 'completed' then
    raise exception 'the report is not ready' using errcode = '22023';
  end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 50 then
    raise exception 'invalid feedback' using errcode = '22023';
  end if;
  insert into public.review_feedback (assessment_id, student_id, topic_id, items, model, prompt_version, validation_status)
  values (p_assessment, a.student_id, a.topic_id, p_items, left(p_model, 80), left(p_prompt, 40),
    case when exists (select 1 from jsonb_array_elements(p_items) i where i->>'status' <> 'validated')
         then 'needs_review' else 'validated' end)
  on conflict (assessment_id) do nothing;
end $$;
revoke execute on function public.save_review_feedback(uuid, jsonb, text, text) from public, anon, authenticated;
grant execute on function public.save_review_feedback(uuid, jsonb, text, text) to authenticated;
