# SOP 02: Database restore (isolated environment)

Status: VERIFIED on synthetic data, 19 Dec 2026 (see report 04). Not yet run on a real Development backup.

**Rule: never restore into an existing hosted database.** Every rehearsal uses a local, empty,
throwaway Supabase stack. A restore into a hosted project is a separate decision needing written
PO approval, and goes into a *new, empty* project only.

## Prerequisites

Docker, Supabase CLI (3.x), `psql`, Node 20+, Python 3, a clone of the repository, and a backup
folder made by `scripts/backup/take-backup.sh`.

## One-command path

```
mkdir -p /tmp/restore-target && (cd /tmp/restore-target && supabase init)
scripts/backup/restore-to-local.sh <backup-folder> /tmp/restore-target
```

The script stops with a non-zero exit on any failure. It performs the manual steps below.

## Manual steps

1. **Check the files.** `cd <backup-folder> && sha256sum -c SHA256SUMS` — every line must say OK.
2. **Start an empty local stack.**
   `supabase start -x realtime,studio,edge-runtime,logflare,vector,imgproxy,postgres-meta,mailpit,supavisor`
   Confirm `select count(*) from pg_tables where schemaname='public'` returns 0.
3. **Remove empty COPY blocks** (otherwise the restore fails on tables owned by Supabase-internal
   roles, e.g. `storage.buckets_vectors`):
   `python3 -I scripts/backup/strip-empty-copy.py data.sql data.restore.sql`
4. **Restore in one transaction, in this exact order:**
   ```
   psql --single-transaction -v ON_ERROR_STOP=1 \
     -f scripts/backup/pre-restore.sql \      # revoke default grants FIRST (see SOP 01 §4)
     -f roles.sql -f schema.sql \
     -f storage-policies.sql \
     -f scripts/backup/post-restore.sql \     # creates supabase_migrations schema/table
     -c 'SET session_replication_role = replica' \
     -f data.restore.sql -f migration-history.sql \
     postgresql://postgres:postgres@127.0.0.1:54322/postgres
   ```
5. **Restore Storage files.**
   `API_URL=http://127.0.0.1:54321 SERVICE_KEY=<local secret key> node scripts/backup/restore-storage.mjs <backup>/storage centre-files`
6. **Verify structure and data.**
   - `psql -At -f scripts/backup/fingerprint.sql > fingerprint-restored.json` and compare with
     `fingerprint-before.json`. Every key except `taken_at` must be equal.
   - `psql -At -f scripts/backup/fk-orphans.sql` must report no orphans.
7. **Verify behaviour.** With the local URL and keys:
   `node scripts/backup/rehearsal-checks.mjs` (sign-in with restored password, wrong password
   rejected, parent sees own child only, other parent and signed-out callers denied, storage files
   download with matching checksums, signed-out and unrelated downloads denied).
   For a real backup, sign-in needs a known test account (e.g. the `e2e-*@learnproof.test` users);
   real users' passwords are never needed or asked for.
8. **Verify the app.** Point `NEXT_PUBLIC_SUPABASE_URL` / keys at the local stack, `npm run build`,
   start it, sign in as a test account, open the parent home page.
9. **Reset custom-role passwords** (not included in any backup) if the restored copy will be used.
10. **Destroy the throwaway stack**: `supabase stop --no-backup`, then delete the backup folder
    copy used for the rehearsal if it contained real data.

## Pass criteria

All of: checksums OK; restore exit 0; fingerprint equal on every key; zero FK orphans; behaviour
checks all pass; app builds and a test account signs in. Anything else is a FAIL: record it in a
verification report and do not proceed with any migration.
