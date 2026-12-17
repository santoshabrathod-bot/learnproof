-- Figures and diagrams captured from a centre's uploaded material.
-- The AI looks at the pages (only if the owner switched outside AI on; attachment_ai_read checks and logs it) and redraws each
-- figure as a simple, safe SVG with a caption. The owner sees every figure and can remove it. A practice item may use one.
-- Families never read this table: a figure reaches a child only inside a published item's play section.
create table public.material_figures (
  id uuid primary key default gen_random_uuid(),
  material_id uuid not null references public.study_materials(id) on delete cascade,
  attachment_id uuid not null references public.attachments(id) on delete cascade,
  page integer not null check (page between 1 and 500),
  label text not null check (char_length(label) between 1 and 80),
  caption text not null check (char_length(caption) between 5 and 600),
  svg text not null check (char_length(svg) between 40 and 16000 and left(svg, 4) = '<svg'),
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);
create index material_figures_material_idx on public.material_figures (material_id);
alter table public.material_figures enable row level security;
revoke all on public.material_figures from anon, authenticated;

-- Owner (or the author of a draft) adds a figure to a file of theirs. At most 60 per material.
create function public.material_figure_add(p_attachment uuid, p_page integer, p_label text, p_caption text, p_svg text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare a public.attachments; v_id uuid;
begin
  select * into a from public.attachments where id = p_attachment;
  if a.id is null or a.kind <> 'material' or not public.attachment_can_write(a.kind, a.material_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if (select count(*) from public.material_figures where material_id = a.material_id) >= 60 then
    raise exception 'This material already has 60 figures. Remove some first.';
  end if;
  insert into public.material_figures (material_id, attachment_id, page, label, caption, svg, created_by)
  values (a.material_id, a.id, p_page, trim(p_label), trim(p_caption), p_svg, auth.uid())
  returning id into v_id;
  return v_id;
end $$;

create function public.material_figure_remove(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare f public.material_figures;
begin
  select * into f from public.material_figures where id = p_id;
  if f.id is null or not public.attachment_can_write('material', f.material_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  delete from public.material_figures where id = p_id;
end $$;

-- Before a new capture run on a file: clear what an earlier run found on it (items already drafted keep their own copy).
create function public.material_figures_reset(p_attachment uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare a public.attachments;
begin
  select * into a from public.attachments where id = p_attachment;
  if a.id is null or a.kind <> 'material' or not public.attachment_can_write(a.kind, a.material_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  delete from public.material_figures where attachment_id = p_attachment;
end $$;

-- Members of the centre can see its figures (to review them and to draft items that use them).
create function public.material_figures_for(p_materials uuid[]) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', f.id, 'material_id', f.material_id, 'attachment_id', f.attachment_id, 'page', f.page,
      'label', f.label, 'caption', f.caption, 'svg', f.svg) order by f.page, f.created_at)
    from public.material_figures f
    join public.study_materials m on m.id = f.material_id
    where f.material_id = any (p_materials) and m.status <> 'retired'
      and m.institution_id is not null and public.is_member(m.institution_id)
  ), '[]'::jsonb);
end $$;

revoke execute on function public.material_figure_add(uuid, integer, text, text, text), public.material_figure_remove(uuid),
  public.material_figures_reset(uuid), public.material_figures_for(uuid[]) from public, anon;
grant execute on function public.material_figure_add(uuid, integer, text, text, text), public.material_figure_remove(uuid),
  public.material_figures_reset(uuid), public.material_figures_for(uuid[]) to authenticated;
