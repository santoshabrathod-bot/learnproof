-- M8: practice badges. Earned by finishing workouts under fixed rules. They reward practice,
-- are never shown as ability, and never change the measured profile.

create table public.award_definitions (
  code text primary key check (code ~ '^[a-z_]+$'),
  name text not null,
  description text not null,
  rule jsonb not null,
  sort_order smallint not null unique
);
alter table public.award_definitions enable row level security;
create policy award_definitions_read on public.award_definitions for select to authenticated using (true);
create trigger award_definitions_immutable before update or delete on public.award_definitions for each row execute function public.reject_mutation();
insert into public.award_definitions (code, name, description, rule, sort_order) values
  ('eagle_eye', 'Eagle Eye', 'Finish 3 Sniper Mode workouts with at least 80%.', '{"template": "sniper_mode", "completions": 3, "min_percent": 80}', 1),
  ('mythbuster', 'MythBuster', 'Finish 3 MythBuster workouts with at least 80%.', '{"template": "mythbuster", "completions": 3, "min_percent": 80}', 2),
  ('logic_builder', 'Logic Builder', 'Finish 3 Domino Chain workouts with at least 80%.', '{"template": "domino_chain", "completions": 3, "min_percent": 80}', 3),
  ('solo_starter', 'Solo Starter', 'Solve an Un-Scaffold Ladder on your own, without hints or steps.', '{"template": "unscaffold_ladder", "completions": 1, "min_independent": 100}', 4),
  ('memory_streak', 'Memory Streak', 'Finish a 7-day sprint with at least 5 days done.', '{"sprint_days_done": 5}', 5);

create table public.student_awards (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  code text not null references public.award_definitions (code),
  earned_at timestamptz not null default now(),
  evidence jsonb not null default '{}'::jsonb,
  unique (student_id, code)
);
create trigger student_awards_append_only before update or delete on public.student_awards for each row execute function public.reject_mutation();
alter table public.student_awards enable row level security;
create policy student_awards_read on public.student_awards for select to authenticated using (public.can_view_student(student_id, null));
revoke all on public.student_awards from anon;
revoke insert, update, delete on public.student_awards from authenticated;

-- Checks every rule, records new badges, and returns all badges with the definitions that are still locked.
create function public.wk_awards(p_student uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare d public.award_definitions; v_n int; v_ok boolean;
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  for d in select * from public.award_definitions order by sort_order loop
    continue when exists (select 1 from public.student_awards where student_id = p_student and code = d.code);
    v_ok := false; v_n := 0;
    if d.rule ? 'template' then
      select count(*) into v_n from public.workout_attempts wa join public.content_items ci on ci.id = wa.content_id
        where wa.student_id = p_student and wa.status = 'completed' and ci.template_code = d.rule->>'template'
          and coalesce((wa.summary->>'percent')::numeric, 0) >= coalesce((d.rule->>'min_percent')::numeric, 0)
          and coalesce((wa.summary->>'independent_percent')::numeric, 0) >= coalesce((d.rule->>'min_independent')::numeric, 0);
      v_ok := v_n >= (d.rule->>'completions')::int;
    elsif d.rule ? 'sprint_days_done' then
      select count(*) into v_n from public.sprints s
        where s.student_id = p_student and s.status = 'completed' and coalesce((s.summary->>'days_done')::int, 0) >= (d.rule->>'sprint_days_done')::int;
      v_ok := v_n >= 1;
    end if;
    if v_ok then
      insert into public.student_awards (student_id, code, evidence) values (p_student, d.code, jsonb_build_object('count', v_n))
      on conflict do nothing;
    end if;
  end loop;
  return coalesce((
    select jsonb_agg(jsonb_build_object('code', x.code, 'name', x.name, 'description', x.description,
      'earned', a.id is not null, 'earned_at', a.earned_at) order by x.sort_order)
    from public.award_definitions x left join public.student_awards a on a.code = x.code and a.student_id = p_student
  ), '[]'::jsonb);
end $$;
revoke execute on function public.wk_awards(uuid) from public, anon;
grant execute on function public.wk_awards(uuid) to authenticated;
