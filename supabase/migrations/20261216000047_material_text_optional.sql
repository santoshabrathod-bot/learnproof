-- Material text is optional when a file is attached, and is no longer capped at 20,000 characters.
do $$
declare c text;
begin
  for c in select conname from pg_constraint where conrelid = 'public.study_materials'::regclass and contype = 'c'
             and pg_get_constraintdef(oid) like '%char_length(body)%' loop
    execute format('alter table public.study_materials drop constraint %I', c);
  end loop;
end $$;
alter table public.study_materials add constraint study_materials_body_len check (char_length(body) <= 1000000);
