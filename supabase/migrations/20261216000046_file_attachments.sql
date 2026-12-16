-- Files (syllabus, notes, question papers) attached to study material and to a centre's papers.
-- Files live in one private storage bucket. Nobody reads or writes a file directly: the storage rules ask the
-- functions below, which use the same visibility rules as the material and paper they belong to.

create table public.attachments (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('material', 'paper')),
  material_id uuid references public.study_materials (id) on delete cascade,
  paper_id uuid references public.centre_papers (id) on delete cascade,
  institution_id uuid references public.institutions (id) on delete cascade, -- null = LearnProof team file
  path text not null unique,
  file_name text not null check (char_length(file_name) between 1 and 150),
  mime_type text not null,
  size_bytes integer not null check (size_bytes > 0 and size_bytes <= 10485760),
  uploaded_by uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  check ((kind = 'material' and material_id is not null and paper_id is null)
      or (kind = 'paper' and paper_id is not null and material_id is null))
);
create index attachments_material_idx on public.attachments (material_id);
create index attachments_paper_idx on public.attachments (paper_id);
alter table public.attachments enable row level security;
revoke all on public.attachments from anon, authenticated;

-- May the caller attach to (or remove from) this parent?
create function public.attachment_can_write(p_kind text, p_parent uuid) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare m public.study_materials;
begin
  if p_kind = 'material' then
    select * into m from public.study_materials where id = p_parent;
    if m.id is null or m.status = 'retired' then return false; end if;
    if m.institution_id is null then return public.is_admin() and m.author_id = auth.uid(); end if;
    return public.is_owner(m.institution_id) or (m.author_id = auth.uid() and m.status = 'draft' and public.is_member(m.institution_id));
  elsif p_kind = 'paper' then
    return public.paper_can_manage(p_parent);
  end if;
  return false;
end $$;

-- May the caller open this file? Same visibility as the material or paper it belongs to.
create function public.attachment_can_read(p_id uuid) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare a public.attachments; m public.study_materials; p public.centre_papers;
begin
  select * into a from public.attachments where id = p_id;
  if a.id is null then return false; end if;
  if a.kind = 'material' then
    select * into m from public.study_materials where id = a.material_id;
    if m.id is null or m.status = 'retired' then return false; end if;
    if m.institution_id is null then
      return (m.status = 'approved' and exists (select 1 from public.institution_members x where x.profile_id = auth.uid() and x.status = 'active'))
          or public.is_admin();
    end if;
    return public.is_member(m.institution_id)
       and (public.is_owner(m.institution_id) or m.status = 'approved' or m.author_id = auth.uid());
  end if;
  select * into p from public.centre_papers where id = a.paper_id;
  if p.id is null then return false; end if;
  return public.is_owner(p.institution_id)
      or (p.batch_id is null and public.is_member(p.institution_id))
      or (p.batch_id is not null and public.teaches_batch(p.batch_id));
end $$;

-- Used by the storage rules (they only know the object path).
create function public.attachment_path_readable(p_path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select public.attachment_can_read(a.id) from public.attachments a where a.path = p_path), false)
$$;
create function public.attachment_path_uploadable(p_path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.attachments a where a.path = p_path and a.uploaded_by = auth.uid())
$$;
create function public.attachment_path_removable(p_path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.attachments a where a.path = p_path
    and (a.uploaded_by = auth.uid() or public.attachment_can_write(a.kind, coalesce(a.material_id, a.paper_id))))
$$;

-- Step 1 of an upload: the database checks everything and gives the path to upload to.
create function public.attachment_register(p_kind text, p_parent uuid, p_name text, p_mime text, p_size integer) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_id uuid := gen_random_uuid(); v_inst uuid; v_path text; v_clean text;
begin
  if not public.attachment_can_write(p_kind, p_parent) then raise exception 'not allowed' using errcode = '42501'; end if;
  if p_mime not in ('application/pdf', 'image/png', 'image/jpeg', 'text/plain',
                    'application/vnd.openxmlformats-officedocument.wordprocessingml.document') then
    raise exception 'This file type is not allowed. Use PDF, Word (.docx), text, PNG or JPG.';
  end if;
  if p_size is null or p_size < 1 or p_size > 10485760 then raise exception 'Files can be up to 10 MB.'; end if;
  if (select count(*) from public.attachments where coalesce(material_id, paper_id) = p_parent) >= 10 then
    raise exception 'Up to 10 files each.';
  end if;
  if p_kind = 'material' then select institution_id into v_inst from public.study_materials where id = p_parent;
  else select institution_id into v_inst from public.centre_papers where id = p_parent; end if;
  v_clean := left(regexp_replace(coalesce(p_name, 'file'), '[^A-Za-z0-9._-]+', '_', 'g'), 100);
  v_path := coalesce(v_inst::text, 'platform') || '/' || v_id::text || '/' || v_clean;
  insert into public.attachments (id, kind, material_id, paper_id, institution_id, path, file_name, mime_type, size_bytes, uploaded_by)
  values (v_id, p_kind, case when p_kind = 'material' then p_parent end, case when p_kind = 'paper' then p_parent end,
          v_inst, v_path, left(p_name, 150), p_mime, p_size, auth.uid());
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'file.attached', 'attachments', v_id, jsonb_build_object('institution_id', v_inst, 'kind', p_kind));
  return jsonb_build_object('id', v_id, 'path', v_path);
end $$;

create function public.attachment_remove(p_id uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare a public.attachments;
begin
  select * into a from public.attachments where id = p_id;
  if a.id is null then return null; end if;
  if not (a.uploaded_by = auth.uid() or public.attachment_can_write(a.kind, coalesce(a.material_id, a.paper_id))) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  delete from public.attachments where id = p_id;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'file.removed', 'attachments', p_id, jsonb_build_object('institution_id', a.institution_id));
  return a.path;
end $$;

-- Files the caller may open, for a list of materials or papers.
create function public.attachments_list(p_kind text, p_parents uuid[]) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'parent', coalesce(a.material_id, a.paper_id), 'name', a.file_name,
           'mime', a.mime_type, 'size', a.size_bytes, 'path', a.path, 'can_remove', a.uploaded_by = auth.uid() or public.attachment_can_write(a.kind, coalesce(a.material_id, a.paper_id)))
         order by a.created_at), '[]'::jsonb)
  from public.attachments a
  where a.kind = p_kind and coalesce(a.material_id, a.paper_id) = any (p_parents) and public.attachment_can_read(a.id)
$$;

revoke execute on function public.attachment_can_write(text, uuid), public.attachment_can_read(uuid), public.attachment_path_readable(text),
  public.attachment_path_uploadable(text), public.attachment_path_removable(text), public.attachment_register(text, uuid, text, text, integer),
  public.attachment_remove(uuid), public.attachments_list(text, uuid[]) from public, anon;
grant execute on function public.attachment_can_write(text, uuid), public.attachment_can_read(uuid), public.attachment_path_readable(text),
  public.attachment_path_uploadable(text), public.attachment_path_removable(text), public.attachment_register(text, uuid, text, text, integer),
  public.attachment_remove(uuid), public.attachments_list(text, uuid[]) to authenticated;

-- The private bucket and its rules. Skipped on a plain Postgres test database that has no storage schema.
do $$
begin
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('centre-files', 'centre-files', false, 10485760,
      array['application/pdf', 'image/png', 'image/jpeg', 'text/plain', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'])
    on conflict (id) do nothing;
    execute $p$create policy centre_files_read on storage.objects for select to authenticated
      using (bucket_id = 'centre-files' and public.attachment_path_readable(name))$p$;
    execute $p$create policy centre_files_write on storage.objects for insert to authenticated
      with check (bucket_id = 'centre-files' and public.attachment_path_uploadable(name))$p$;
    execute $p$create policy centre_files_delete on storage.objects for delete to authenticated
      using (bucket_id = 'centre-files' and public.attachment_path_removable(name))$p$;
  end if;
end $$;
