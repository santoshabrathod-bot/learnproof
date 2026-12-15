-- M7: 7-day sprint. About 12 minutes a day, planned from the rule-based recommender.
-- Plans are fixed once made for a day. Done means a completed workout attempt after the plan was made.

insert into public.app_config (key, version, value) values ('workout.sprint', 1, '{"days": 7, "minutes_per_day": 12}');

create table public.sprints (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  status text not null default 'active' check (status in ('active', 'completed', 'abandoned')),
  start_date date not null default current_date,
  days smallint not null default 7 check (days between 3 and 14),
  minutes_per_day smallint not null default 12 check (minutes_per_day between 5 and 60),
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  closed_at timestamptz,
  summary jsonb
);
create unique index sprints_one_active on public.sprints (student_id) where status = 'active';

create table public.sprint_items (
  id uuid primary key default gen_random_uuid(),
  sprint_id uuid not null references public.sprints (id) on delete cascade,
  day_no smallint not null check (day_no >= 1),
  position smallint not null check (position >= 1),
  content_id uuid not null references public.content_items (id) on delete restrict,
  reason text not null,
  planned_at timestamptz not null default now(),
  unique (sprint_id, day_no, position)
);
create trigger sprint_items_append_only before update or delete on public.sprint_items for each row execute function public.reject_mutation();

alter table public.sprints enable row level security;
alter table public.sprint_items enable row level security;
create policy sprints_admin on public.sprints for select to authenticated using (public.is_admin());
create policy sprint_items_admin on public.sprint_items for select to authenticated using (public.is_admin());
revoke all on public.sprints, public.sprint_items from anon;
revoke insert, update, delete on public.sprints, public.sprint_items from authenticated;

create function public.wk_sprint_start(p_student uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare cfg jsonb := public.config_value('workout.sprint'); v_id uuid;
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  if not exists (select 1 from public.students where id = p_student and consent_status = 'granted') then
    raise exception 'a parent must link and give consent before an assessment can start' using errcode = '42501';
  end if;
  select id into v_id from public.sprints where student_id = p_student and status = 'active';
  if v_id is not null then return v_id; end if;
  if jsonb_array_length(public.wk_recommend(p_student)) = 0 then
    raise exception 'take a cognitive check first' using errcode = '22023';
  end if;
  insert into public.sprints (student_id, days, minutes_per_day, created_by)
  values (p_student, coalesce((cfg->>'days')::smallint, 7), coalesce((cfg->>'minutes_per_day')::smallint, 12), auth.uid())
  returning id into v_id;
  return v_id;
end $$;

create function public.wk_sprint_current(p_student uuid) returns uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  return (select id from public.sprints where student_id = p_student and status = 'active');
end $$;

-- Plans today if needed, then returns the sprint overview. Volatile because it may write the day's plan.
create function public.wk_sprint_today(p_sprint uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  sp public.sprints; v_day int; v_planned int; v_total int := 0; rec jsonb; v_pos int := 0;
  v_days jsonb := '[]'::jsonb; d int; v_items int; v_done int; v_streak int := 0; v_run int := 0; v_state text; v_items_json jsonb;
  v_minutes int := 0;
begin
  select * into sp from public.sprints where id = p_sprint;
  if not found or not public.can_act_for_student(sp.student_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  v_day := (current_date - sp.start_date) + 1;
  if sp.status = 'active' and v_day between 1 and sp.days then
    select count(*) into v_planned from public.sprint_items where sprint_id = p_sprint and day_no = v_day;
    if v_planned = 0 then
      for rec in select x from jsonb_array_elements(public.wk_recommend(sp.student_id)) x loop
        exit when v_total >= sp.minutes_per_day;
        v_pos := v_pos + 1;
        insert into public.sprint_items (sprint_id, day_no, position, content_id, reason)
        values (p_sprint, v_day, v_pos, (rec->>'content_id')::uuid, rec->>'reason');
        v_total := v_total + greatest(coalesce((rec->>'minutes')::int, 4), 1);
      end loop;
    end if;
  end if;
  for d in 1..sp.days loop
    select count(*), count(*) filter (where exists (
        select 1 from public.workout_attempts wa where wa.student_id = sp.student_id and wa.content_id = si.content_id
          and wa.status = 'completed' and wa.completed_at >= si.planned_at))
      into v_items, v_done from public.sprint_items si where si.sprint_id = p_sprint and si.day_no = d;
    v_state := case when v_items > 0 and v_done = v_items then 'done' when d = v_day then 'today' when d > v_day then 'upcoming' else 'missed' end;
    v_days := v_days || jsonb_build_object('day_no', d, 'date', sp.start_date + (d - 1), 'planned', v_items, 'done', v_done, 'state', v_state);
    if v_state = 'done' then v_run := v_run + 1; elsif d < v_day then v_run := 0; end if;
  end loop;
  v_streak := v_run;
  select coalesce(jsonb_agg(jsonb_build_object(
      'content_id', si.content_id, 'title', ci.title, 'template_name', t.name, 'parameter', ci.parameter_code,
      'minutes', round(t.default_seconds / 60.0), 'topic', tp.title, 'reason', si.reason, 'unreviewed', ci.approved_version is null,
      'done', exists (select 1 from public.workout_attempts wa where wa.student_id = sp.student_id and wa.content_id = si.content_id
                       and wa.status = 'completed' and wa.completed_at >= si.planned_at),
      'open_attempt', (select wa.id from public.workout_attempts wa where wa.student_id = sp.student_id and wa.content_id = si.content_id and wa.status = 'in_progress')
    ) order by si.position), '[]'::jsonb), coalesce(sum(round(t.default_seconds / 60.0)), 0)
    into v_items_json, v_minutes
    from public.sprint_items si join public.content_items ci on ci.id = si.content_id
      join public.workout_templates t on t.code = ci.template_code join public.topics tp on tp.id = ci.topic_id
    where si.sprint_id = p_sprint and si.day_no = least(greatest(v_day, 1), sp.days);
  return jsonb_build_object('sprint', p_sprint, 'status', sp.status, 'day_no', least(greatest(v_day, 1), sp.days),
    'days', sp.days, 'ended', v_day > sp.days, 'minutes_per_day', sp.minutes_per_day, 'minutes_today', v_minutes,
    'items', v_items_json, 'strip', v_days, 'streak', v_streak, 'summary', sp.summary);
end $$;

create function public.wk_sprint_close(p_sprint uuid, p_status text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare sp public.sprints; v_sum jsonb; ov jsonb; v_done int;
begin
  select * into sp from public.sprints where id = p_sprint for update;
  if not found or not public.can_act_for_student(sp.student_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  if sp.status <> 'active' then raise exception 'this sprint is finished' using errcode = '22023'; end if;
  if p_status not in ('completed', 'abandoned') then raise exception 'bad status' using errcode = '22023'; end if;
  if p_status = 'completed' and current_date < sp.start_date + sp.days - 1 then
    raise exception 'sprint is not over yet' using errcode = '22023';
  end if;
  ov := public.wk_sprint_today(p_sprint);
  select count(*) into v_done from jsonb_array_elements(ov->'strip') x where x->>'state' = 'done';
  v_sum := jsonb_build_object('days_done', v_done, 'days', sp.days, 'workouts_done',
      (select count(*) from public.sprint_items si where si.sprint_id = p_sprint and exists (
         select 1 from public.workout_attempts wa where wa.student_id = sp.student_id and wa.content_id = si.content_id
           and wa.status = 'completed' and wa.completed_at >= si.planned_at)),
      'note', 'Sprint practice. It does not change the profile; a reassessment does.');
  update public.sprints set status = p_status, closed_at = now(), summary = v_sum where id = p_sprint;
  return v_sum;
end $$;

revoke execute on function public.wk_sprint_start(uuid), public.wk_sprint_current(uuid), public.wk_sprint_today(uuid),
  public.wk_sprint_close(uuid, text) from public, anon;
grant execute on function public.wk_sprint_start(uuid), public.wk_sprint_current(uuid), public.wk_sprint_today(uuid),
  public.wk_sprint_close(uuid, text) to authenticated;
