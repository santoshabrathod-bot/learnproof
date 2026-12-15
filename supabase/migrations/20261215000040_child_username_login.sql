-- Username sign-in for children who have no email address.
-- A parent creates the child's login (the server creates the auth user with the service key, no email is sent),
-- then attaches it to the child's record. Nothing here changes how adults sign in.
alter table public.profiles add column username text;
alter table public.profiles add column created_by_parent uuid references public.profiles (id);
alter table public.profiles add constraint profiles_username_format check (username is null or username ~ '^[a-z][a-z0-9_.]{2,19}$');
create unique index profiles_username_key on public.profiles (username) where username is not null;

-- Checks a parent may create a login for this child and the username is free. Returns the normalised username.
create function public.child_login_precheck(p_student uuid, p_username text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_user text := lower(trim(coalesce(p_username, '')));
begin
  perform public.require_attested_parent();
  if not public.is_parent_of(p_student) then
    raise exception 'not your child' using errcode = '42501';
  end if;
  if exists (select 1 from public.students where id = p_student and profile_id is not null) then
    raise exception 'this child already has a login' using errcode = '22023';
  end if;
  if v_user !~ '^[a-z][a-z0-9_.]{2,19}$' then
    raise exception 'username must be 3 to 20 letters, numbers, dots or underscores, starting with a letter' using errcode = '22023';
  end if;
  if exists (select 1 from public.profiles where username = v_user) then
    raise exception 'username already taken' using errcode = '22023';
  end if;
  return v_user;
end $$;

-- Joins a login the parent just created to the child's record. The login must be a student profile
-- marked as created by this parent and not linked to anyone yet.
create function public.attach_child_login(p_student uuid, p_profile uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_attested_parent();
  if not public.is_parent_of(p_student) then
    raise exception 'not your child' using errcode = '42501';
  end if;
  if not exists (select 1 from public.profiles where id = p_profile and role = 'student' and username is not null and created_by_parent = auth.uid()) then
    raise exception 'login not found' using errcode = '22023';
  end if;
  if exists (select 1 from public.students where profile_id = p_profile) then
    raise exception 'this login is already linked' using errcode = '22023';
  end if;
  update public.students set profile_id = p_profile where id = p_student and profile_id is null;
  if not found then
    raise exception 'this child already has a login' using errcode = '22023';
  end if;
  insert into public.audit_events (actor_id, action, entity, entity_id)
  values (auth.uid(), 'student.login_created_by_parent', 'students', p_student);
end $$;

revoke execute on function public.child_login_precheck(uuid, text), public.attach_child_login(uuid, uuid) from public, anon;
grant execute on function public.child_login_precheck(uuid, text), public.attach_child_login(uuid, uuid) to authenticated;
