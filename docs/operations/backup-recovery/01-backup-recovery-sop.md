# SOP 01: Backup and recovery

Status: PROPOSED IMPLEMENTATION (procedure rehearsed on synthetic data 19 Dec 2026; not yet run
against the real Development project). Owner: Product Owner (takes backups); engineering (verifies).

## 1. What must be protected

| Asset | Where it lives | Covered by Supabase daily backup? | Separate protection |
|---|---|---|---|
| Schema (tables, constraints, indexes, views, enums) | Postgres `public` | Yes (physical) | `schema.sql` |
| Functions, triggers, RLS policies, grants | Postgres `public` | Yes | `schema.sql` + `pre-restore.sql` (see §4) |
| Data in `public` | Postgres | Yes | `data.sql` |
| Auth accounts, password hashes, identities, user metadata | Postgres `auth` | Yes | `data.sql` (includes `auth` schema) |
| Custom roles | Postgres | Roles yes, **passwords no** | `roles.sql`; passwords must be reset after a restore |
| Storage policies on `storage.objects` | Postgres `storage` | Yes | `storage-policies.sql` (not in `db dump`) |
| Storage bucket rows and object metadata | Postgres `storage` | Yes | `data.sql` |
| **Storage files** (`centre-files` bucket) | Supabase Storage (S3) | **No** | `supabase storage cp` to `storage/` |
| Migration history (`supabase_migrations.schema_migrations`) | Postgres | Yes | `migration-history.sql` (**not** in the normal dumps) |
| Secrets (API keys, JWT secret, Netlify env vars) | Supabase / Netlify settings | No | Not backed up by design; recorded in a password manager by the PO |
| Application code and migrations | GitHub | n/a | Git history |

## 2. Supabase managed backups: what they are and are not (VERIFIED from Supabase docs)

- The organisation is on the **Pro plan** (VERIFIED EXISTING): daily backups, kept 7 days.
- On Postgres 15.8.1.079 and later these are **physical** backups. They **cannot be downloaded**.
  They can only be restored **in place**, over the same project, with downtime.
- They do **not** include Storage files, and do **not** include passwords of custom roles.
- Point-in-time recovery (PITR) is a paid add-on (~US$100/month for 7 days, needs Small compute).
  Status on learnproof-dev: UNVERIFIED (probably off). Enabling it is a **PO DECISION** (cost).
- A scheduled backup listed in the dashboard is **not** an independent, downloadable backup, and
  restoring it overwrites every change made since. It is a last resort, not our recovery plan.

## 3. Our backup: a logical, downloadable copy (PROPOSED IMPLEMENTATION)

Run `scripts/backup/take-backup.sh <folder>` on the PO's computer (Supabase CLI logged in and
linked; `SUPABASE_DB_URL` set to the direct connection string). It produces:

```
fingerprint-before.json   counts and hashes of the source, before
roles.sql                 supabase db dump --role-only
schema.sql                supabase db dump
data.sql                  supabase db dump --data-only --use-copy   (public + auth + storage rows)
migration-history.sql     supabase db dump --data-only -s supabase_migrations
storage-policies.sql      generated from pg_policies (storage schema)
storage/                  supabase storage cp -r ss:///centre-files --experimental
fingerprint-after.json    counts and hashes, after (must equal "before")
SHA256SUMS                checksum of every file
```

All commands are read-only on the source.

## 4. Known trap: a standard restore re-opens every function to signed-out users (VERIFIED)

Restoring `roles + schema + data` into a fresh Supabase project, as Supabase's own guide describes,
produced **177 functions executable by `anon` instead of 13**, a different table permission set, and
**no storage policies**. Cause: a fresh project's default privileges grant `anon`/`authenticated`
on every new object, and `pg_dump` emits no `REVOKE` for those grants; the `storage` schema is left
out of `db dump`. Fix, now part of the procedure:

1. `scripts/backup/pre-restore.sql` (revoke default privileges) runs **before** `schema.sql`.
2. `storage-policies.sql` runs after `schema.sql`.
3. The fingerprint of the restored copy must equal the source on every key, including
   `anon_executable`, `function_acl_md5`, `table_acl_md5` and `policies`.

## 5. Frequency and retention (PO DECISION, proposed defaults)

| When | What |
|---|---|
| Before every migration to a hosted DB | Full logical backup + checklist 03 |
| Weekly while in Development | Full logical backup |
| Production (when it exists) | Daily managed backup + weekly logical backup + PITR (decision) |
| Retention | Keep the last 4 weekly copies and every pre-migration copy for 90 days |

## 6. Where backups are kept (PO DECISION)

The backup holds children's personal data and password hashes. Proposed: an encrypted folder on
the PO's computer plus one encrypted off-site copy. **Not** in GitHub, **not** in shared chat
folders, unless the PO decides otherwise for a specific rehearsal.

## 7. Recovery options, best first

1. **Restore the logical backup into a new, empty project** (SOP 02), check it, then switch the app
   to it. The broken project is kept untouched for investigation.
2. **Roll back one migration** with its file in `supabase/rollbacks/` (each migration has one).
3. **Supabase dashboard restore / PITR** in place: overwrites the project; last resort; needs PO approval.

## 8. Responsibilities

- PO: takes backups (only they hold the database password), stores them, approves any restore.
- Engineering: maintains scripts, rehearses restores on throwaway stacks, reports with evidence.
- Nobody restores over an existing hosted database without explicit written approval.
