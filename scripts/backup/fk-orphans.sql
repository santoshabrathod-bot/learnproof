-- Counts rows whose foreign key points at a missing parent, for every FK in public (single-column and multi-column).
-- A restore loaded with session_replication_role = replica skips FK checks, so this proves integrity afterwards.
select coalesce(json_agg(json_build_object('fk', conname, 'orphans', n)) filter (where n > 0), '[]'::json) as orphans, count(*) as fks_checked
from (
  select c.conname,
    (xpath('/row/n/text()', query_to_xml(format(
      'select count(*) as n from %s ch where (%s) is not null and not exists (select 1 from %s pa where (%s) = (%s))',
      c.conrelid::regclass,
      (select string_agg(format('ch.%I', a.attname), ',' order by k.ord) from unnest(c.conkey) with ordinality k(att, ord) join pg_attribute a on a.attrelid=c.conrelid and a.attnum=k.att),
      c.confrelid::regclass,
      (select string_agg(format('pa.%I', a.attname), ',' order by k.ord) from unnest(c.confkey) with ordinality k(att, ord) join pg_attribute a on a.attrelid=c.confrelid and a.attnum=k.att),
      (select string_agg(format('ch.%I', a.attname), ',' order by k.ord) from unnest(c.conkey) with ordinality k(att, ord) join pg_attribute a on a.attrelid=c.conrelid and a.attnum=k.att)
    ), false, true, '')))[1]::text::bigint n
  from pg_constraint c join pg_namespace s on s.oid = c.connamespace
  where c.contype = 'f' and s.nspname = 'public') x;
