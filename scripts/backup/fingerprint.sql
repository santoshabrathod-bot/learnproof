-- Read-only fingerprint of a LearnProof database: used to check a backup or a restore against its source.
-- Safe on any environment: SELECT only, no temporary objects.
select json_build_object(
 'row_counts', (select json_object_agg(s||'.'||t, n order by s, t) from (
    select n.nspname s, c.relname t,
      (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', n.nspname, c.relname), false, true, '')))[1]::text::bigint n
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where c.relkind in ('r','p') and n.nspname in ('public','auth','storage')
      and c.relname not in ('schema_migrations','migrations')) x),
 'tables_public', (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r'),
 'rls_on_public', (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and c.relrowsecurity),
 'constraints', (select json_object_agg(contype, n) from (select contype, count(*) n from pg_constraint c join pg_namespace s on s.oid=c.connamespace where s.nspname='public' group by 1) x),
 'constraints_not_validated', (select count(*) from pg_constraint c join pg_namespace s on s.oid=c.connamespace where s.nspname='public' and not convalidated),
 'functions_public', (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'),
 'functions_md5', (select md5(string_agg(p.proname||'('||pg_get_function_identity_arguments(p.oid)||')'||md5(regexp_replace(regexp_replace(p.prosrc,'--[^\n]*','','g'),'\s+','','g'))||p.prosecdef::text||coalesce(array_to_string(p.proconfig,','),''), '|' order by p.proname, pg_get_function_identity_arguments(p.oid))) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'),
 'function_acl_md5', (select md5(string_agg(p.proname||'('||pg_get_function_identity_arguments(p.oid)||')'||coalesce((select string_agg(a::text, ',' order by a::text) from unnest(p.proacl) a),'default'), '|' order by p.proname, pg_get_function_identity_arguments(p.oid))) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'),
 'anon_executable', (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and has_function_privilege('anon', p.oid, 'EXECUTE')),
 'table_acl_md5', (select md5(string_agg(c.relname||coalesce((select string_agg(a::text, ',' order by a::text) from unnest(c.relacl) a),'default'), '|' order by c.relname)) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind in ('r','v')),
 'policies', (select count(*) from pg_policies where schemaname in ('public','storage')),
 'policies_md5', (select md5(string_agg(schemaname||tablename||policyname||cmd||coalesce(qual,'')||coalesce(with_check,'')||array_to_string(roles,','), '|' order by schemaname, tablename, policyname)) from pg_policies where schemaname in ('public','storage')),
 'triggers', (select count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and not t.tgisinternal),
 'triggers_md5', (select md5(string_agg(pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)) from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and not t.tgisinternal),
 'indexes', (select count(*) from pg_indexes where schemaname='public'),
 'indexes_md5', (select md5(string_agg(indexdef, '|' order by indexname)) from pg_indexes where schemaname='public'),
 'views', (select count(*) from pg_views where schemaname='public'),
 'enums_md5', (select md5(string_agg(t.typname||':'||e.enumlabel, '|' order by t.typname, e.enumsortorder)) from pg_type t join pg_enum e on e.enumtypid=t.oid join pg_namespace n on n.oid=t.typnamespace where n.nspname='public'),
 'buckets', (select json_agg(json_build_object('id',id,'public',public,'limit',file_size_limit) order by id) from storage.buckets),
 'storage_objects', (select json_agg(json_build_object('bucket',bucket_id,'name',name,'size',metadata->>'size','etag',metadata->>'eTag') order by name) from storage.objects),
 'auth_users_md5', (select md5(string_agg(id::text||email||coalesce(encrypted_password,'')||coalesce(raw_user_meta_data::text,''), '|' order by id)) from auth.users),
 'migrations', (select json_agg(version order by version) from supabase_migrations.schema_migrations)
) as fingerprint;
