#!/usr/bin/env bash
# Restores a backup folder (from take-backup.sh) into a LOCAL, EMPTY Supabase stack and verifies it.
# Never point this at a hosted project. Needs Docker, the Supabase CLI, psql, node, python3.
# Usage: scripts/backup/restore-to-local.sh <backup-folder> <empty-local-supabase-project-dir>
set -euo pipefail
BK="$(cd "${1:?backup folder}" && pwd)"; TGT="${2:?empty local project dir}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
U="postgresql://postgres:postgres@127.0.0.1:54322/postgres"; export PGPASSWORD=postgres
( cd "$BK" && sha256sum -c --quiet SHA256SUMS ) && echo "checksums OK"
( cd "$TGT" && supabase start -x realtime,studio,edge-runtime,logflare,vector,imgproxy,postgres-meta,mailpit,supavisor >/dev/null )
test "$(psql -At "$U" -c "select count(*) from pg_tables where schemaname='public'")" = "0" || { echo "target is not empty: stop"; exit 1; }
python3 -I "$REPO/scripts/backup/strip-empty-copy.py" "$BK/data.sql" "$BK/data.restore.sql"
psql -q --single-transaction -v ON_ERROR_STOP=1 \
  -f "$REPO/scripts/backup/pre-restore.sql" -f "$BK/roles.sql" -f "$BK/schema.sql" \
  -f "$BK/storage-policies.sql" -f "$REPO/scripts/backup/post-restore.sql" \
  -c 'SET session_replication_role = replica' -f "$BK/data.restore.sql" -f "$BK/migration-history.sql" "$U"
KEY="$(cd "$TGT" && supabase status -o json | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["SECRET_KEY"])')"
( cd "$REPO" && API_URL=http://127.0.0.1:54321 SERVICE_KEY="$KEY" node scripts/backup/restore-storage.mjs "$BK/storage" centre-files )
psql -At "$U" -f "$REPO/scripts/backup/fingerprint.sql" > "$BK/fingerprint-restored.json"
psql -At "$U" -f "$REPO/scripts/backup/fk-orphans.sql"
python3 -I - "$BK/fingerprint-before.json" "$BK/fingerprint-restored.json" <<'PY'
import json, sys
a, b = (json.load(open(p)) for p in sys.argv[1:3])
skip = {"taken_at"}
diff = [k for k in a if k not in skip and a[k] != b.get(k)]
print("fingerprint keys that differ:", diff or "none")
sys.exit(1 if diff else 0)
PY
