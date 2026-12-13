-- Append-only history may only be deleted by the erasure process (account deletion),
-- which sets learnproof.erasure for its own transaction. Ordinary roles have no
-- DELETE policy on these tables, so they cannot reach this path.
create or replace function public.reject_mutation()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' and current_setting('learnproof.erasure', true) = 'on' then
    return old;
  end if;
  raise exception '% is append-only', tg_table_name using errcode = '42501';
end $$;
