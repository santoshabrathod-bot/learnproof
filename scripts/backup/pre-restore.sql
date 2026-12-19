-- Run on the EMPTY target before schema.sql. A new Supabase project grants anon/authenticated/service_role
-- rights on every new public object by default; pg_dump does not emit REVOKEs for those, so without this
-- step every function (177) becomes callable by signed-out users after restore. schema.sql re-creates
-- the source's own default privileges at its end.
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated, service_role;
