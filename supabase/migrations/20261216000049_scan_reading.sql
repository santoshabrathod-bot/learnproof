-- Reading scanned files with AI vision. Only the owner (or the author of a draft) can start it, only when the centre owner
-- switched outside AI on; every send is logged. The text it finds is stored on the file and shown for correction.

create or replace function public.attachments_list(p_kind text, p_parents uuid[]) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'parent', coalesce(a.material_id, a.paper_id), 'name', a.file_name,
           'mime', a.mime_type, 'size', a.size_bytes, 'path', a.path,
           'can_remove', a.uploaded_by = auth.uid() or public.attachment_can_write(a.kind, coalesce(a.material_id, a.paper_id)),
           'text_chars', coalesce(length(a.extracted_text), 0))
         order by a.created_at), '[]'::jsonb)
  from public.attachments a
  where a.kind = p_kind and coalesce(a.material_id, a.paper_id) = any (p_parents) and public.attachment_can_read(a.id)
$$;

create function public.attachment_text_get(p_id uuid) returns text
language sql stable security definer set search_path = '' as $$
  select a.extracted_text from public.attachments a where a.id = p_id and a.kind = 'material' and public.attachment_can_write(a.kind, a.material_id)
$$;

-- Step before sending a file to the AI to be read: checks the caller and the centre's switch, logs the send.
create function public.attachment_ai_read(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a public.attachments;
begin
  select * into a from public.attachments where id = p_id;
  if a.id is null or a.kind <> 'material' or a.institution_id is null or not public.attachment_can_write(a.kind, a.material_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not (select ai_material_ok from public.institutions where id = a.institution_id) then
    raise exception 'Outside AI is switched off for this centre.';
  end if;
  insert into public.audit_events (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'ai.file_sent', 'attachments', a.id, jsonb_build_object('institution_id', a.institution_id));
  return jsonb_build_object('path', a.path, 'mime', a.mime_type);
end $$;

revoke execute on function public.attachment_text_get(uuid), public.attachment_ai_read(uuid) from public, anon;
grant execute on function public.attachment_text_get(uuid), public.attachment_ai_read(uuid) to authenticated;
