-- Phase B: rewards. Points and levels worked out by the server from finished practice, a forgiving streak,
-- gifts a parent sets for a child, and a 48 hour rematch against the child's own earlier score.
-- Nothing here changes the diagnostic profile, and nothing ranks one child against another.

insert into public.app_config (key, version, value) values
  ('rewards.xp', 1, '{"base": 10, "per_ten_percent": 2, "daily_cap": 5, "levels": [0, 50, 120, 220, 350, 520, 730, 980, 1280, 1630]}'),
  ('rewards.streak', 1, '{"max_gap_days": 2}'),
  ('rewards.ghost', 1, '{"hours": 48}');

-- ---------- points, level and streak (worked out, never stored or sent by the client) ----------
create or replace function public.rw_summary(p_student uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  c jsonb := (select value from public.app_config where key = 'rewards.xp' order by version desc limit 1);
  s jsonb := (select value from public.app_config where key = 'rewards.streak' order by version desc limit 1);
  v_xp int := 0; v_level int := 1; v_prev int := 0; v_next int; v_gap int := (s->>'max_gap_days')::int;
  v_streak int := 0; v_last date; r record; v_cur date; v_today date := (now() at time zone 'Asia/Kolkata')::date;
  n int; i int;
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  -- Only the first few finished workouts each day earn points, so grinding gains nothing.
  select coalesce(sum((c->>'base')::int + least(10, floor(coalesce((a.summary->>'percent')::numeric, 0) / 10))::int * (c->>'per_ten_percent')::int), 0)
    into v_xp
    from (select wa.summary, row_number() over (partition by (wa.completed_at at time zone 'Asia/Kolkata')::date order by wa.completed_at) rn
            from public.workout_attempts wa where wa.student_id = p_student and wa.status = 'completed') a
   where a.rn <= (c->>'daily_cap')::int;
  n := jsonb_array_length(c->'levels');
  for i in 1..n loop
    if v_xp >= (c->'levels'->>(i - 1))::int then v_level := i; v_prev := (c->'levels'->>(i - 1))::int; end if;
  end loop;
  v_next := case when v_level < n then (c->'levels'->>v_level)::int else null end;
  -- Streak: days with finished practice. One missed day does not break it (gap of up to max_gap_days).
  for r in select distinct (completed_at at time zone 'Asia/Kolkata')::date d from public.workout_attempts
            where student_id = p_student and status = 'completed' order by 1 desc loop
    if v_cur is null then
      exit when v_today - r.d > v_gap;
      v_streak := 1; v_cur := r.d; v_last := r.d;
    else
      exit when v_cur - r.d > v_gap;
      v_streak := v_streak + 1; v_cur := r.d;
    end if;
  end loop;
  return jsonb_build_object('xp', v_xp, 'level', v_level, 'level_floor', v_prev, 'next_level_xp', v_next,
    'streak', v_streak, 'last_practice', v_last,
    'streak_at_risk', v_last is not null and v_today - v_last >= 1);
end $$;
revoke execute on function public.rw_summary(uuid) from public, anon;
grant execute on function public.rw_summary(uuid) to authenticated;

-- ---------- rematch against your own earlier score, within 48 hours ----------
create or replace function public.rw_ghosts(p_student uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_hours int := (select (value->>'hours')::int from public.app_config where key = 'rewards.ghost' order by version desc limit 1);
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('content_id', x.content_id, 'percent', x.pct, 'previous_percent', x.prev_pct,
             'completed_at', x.completed_at, 'expires_at', x.completed_at + make_interval(hours => v_hours),
             'active', x.completed_at + make_interval(hours => v_hours) > now()))
    from (select distinct on (content_id) content_id, completed_at,
                 coalesce((summary->>'percent')::numeric, 0) pct,
                 case when prev_at is not null and completed_at - prev_at <= make_interval(hours => v_hours) then prev_pct end prev_pct
            from (select wa.content_id, wa.completed_at, wa.summary,
                         lag(wa.completed_at) over w prev_at, lag((wa.summary->>'percent')::numeric) over w prev_pct
                    from public.workout_attempts wa where wa.student_id = p_student and wa.status = 'completed'
                  window w as (partition by wa.content_id order by wa.completed_at)) q
           order by content_id, completed_at desc) x
  ), '[]'::jsonb);
end $$;
revoke execute on function public.rw_ghosts(uuid) from public, anon;
grant execute on function public.rw_ghosts(uuid) to authenticated;

-- ---------- gifts a parent sets for a child ----------
create table public.parent_gifts (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students (id) on delete cascade,
  created_by uuid not null references public.profiles (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 80),
  unlock_level smallint not null check (unlock_level between 2 and 10),
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  removed_at timestamptz
);
create index parent_gifts_student_idx on public.parent_gifts (student_id);
alter table public.parent_gifts enable row level security;
revoke all on public.parent_gifts from anon, authenticated;

create function public.rw_gift_add(p_student uuid, p_title text, p_level int) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.require_attested_parent();
  if not public.is_parent_of(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  if (select count(*) from public.parent_gifts where student_id = p_student and claimed_at is null and removed_at is null) >= 10 then
    raise exception 'ten waiting gifts is the most';
  end if;
  insert into public.parent_gifts (student_id, created_by, title, unlock_level)
  values (p_student, auth.uid(), trim(p_title), p_level) returning id into v_id;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'gift.created', 'parent_gifts', v_id, jsonb_build_object('student_id', p_student));
  return v_id;
end $$;

create function public.rw_gift_remove(p_gift uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare g public.parent_gifts;
begin
  perform public.require_attested_parent();
  select * into g from public.parent_gifts where id = p_gift;
  if g.id is null or not public.is_parent_of(g.student_id) then raise exception 'not allowed' using errcode = '42501'; end if;
  if g.claimed_at is not null then raise exception 'this gift was already opened'; end if;
  update public.parent_gifts set removed_at = now() where id = p_gift and removed_at is null;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'gift.removed', 'parent_gifts', p_gift, jsonb_build_object('student_id', g.student_id));
end $$;

-- The child sees a waiting gift only as "a surprise at Level N"; the title shows once it is opened. Parents see everything.
create function public.rw_gifts(p_student uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_level int; v_parent boolean := public.is_parent_of(p_student);
begin
  if not public.can_act_for_student(p_student) then raise exception 'not allowed' using errcode = '42501'; end if;
  v_level := (public.rw_summary(p_student)->>'level')::int;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', g.id, 'unlock_level', g.unlock_level, 'unlocked', v_level >= g.unlock_level,
             'claimed', g.claimed_at is not null, 'claimed_at', g.claimed_at,
             'title', case when v_parent or g.claimed_at is not null then g.title end) order by g.unlock_level, g.created_at)
    from public.parent_gifts g where g.student_id = p_student and g.removed_at is null), '[]'::jsonb);
end $$;

create function public.rw_gift_claim(p_gift uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare g public.parent_gifts; v_level int;
begin
  select * into g from public.parent_gifts where id = p_gift and removed_at is null;
  if g.id is null or not exists (select 1 from public.students where id = g.student_id and profile_id = auth.uid()) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  v_level := (public.rw_summary(g.student_id)->>'level')::int;
  if v_level < g.unlock_level then raise exception 'this gift opens at level %', g.unlock_level; end if;
  update public.parent_gifts set claimed_at = coalesce(claimed_at, now()) where id = p_gift;
  return g.title;
end $$;

revoke execute on function public.rw_gift_add(uuid, text, int), public.rw_gift_remove(uuid), public.rw_gifts(uuid), public.rw_gift_claim(uuid) from public, anon;
grant execute on function public.rw_gift_add(uuid, text, int), public.rw_gift_remove(uuid), public.rw_gifts(uuid), public.rw_gift_claim(uuid) to authenticated;
