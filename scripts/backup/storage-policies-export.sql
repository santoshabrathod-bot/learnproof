-- Prints CREATE POLICY statements for every policy in the storage schema. `supabase db dump`
-- leaves the storage schema out, so these policies must be captured separately at backup time.
-- Run with PGOPTIONS="-c search_path=" so function names come out schema-qualified.
-- Read-only. Run against the SOURCE project and save the single output value as storage-policies.sql.
select string_agg(format('create policy %I on %I.%I as %s for %s to %s%s%s;',
         policyname, schemaname, tablename, permissive, cmd, array_to_string(roles, ', '),
         case when qual is not null then ' using (' || qual || ')' else '' end,
         case when with_check is not null then ' with check (' || with_check || ')' else '' end),
       E'\n' order by policyname)
from pg_policies where schemaname = 'storage';
