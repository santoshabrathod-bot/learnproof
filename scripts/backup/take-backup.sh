#!/usr/bin/env bash
# Takes a complete, independently downloadable backup of a LearnProof Supabase project.
# Run on the Product Owner's computer. Needs: Supabase CLI logged in and linked to the project
# (`supabase link --project-ref <ref>`), the database password, and psql.
# Usage: scripts/backup/take-backup.sh <output-folder>
# The folder will hold child data from that environment: keep it private, encrypted and off shared drives.
set -euo pipefail
OUT="${1:?usage: take-backup.sh <output-folder>}"
DB_URL="${SUPABASE_DB_URL:?set SUPABASE_DB_URL to the direct database connection string (Settings > Database)}"
mkdir -p "$OUT/storage"
cd "$(dirname "$0")/../.."
echo "1/7 fingerprint of the source (before)"; psql "$DB_URL" -At -f scripts/backup/fingerprint.sql > "$OUT/fingerprint-before.json"
echo "2/7 roles";               supabase db dump --linked -f "$OUT/roles.sql" --role-only
echo "3/7 schema";              supabase db dump --linked -f "$OUT/schema.sql"
echo "4/7 data (incl. Auth)";   supabase db dump --linked -f "$OUT/data.sql" --use-copy --data-only
echo "5/7 migration history";   supabase db dump --linked -f "$OUT/migration-history.sql" --data-only -s supabase_migrations
echo "6/7 storage policies";    PGOPTIONS="-c search_path=" psql "$DB_URL" -At -f scripts/backup/storage-policies-export.sql > "$OUT/storage-policies.sql"
echo "7/7 storage files";       supabase storage cp -r ss:///centre-files "$OUT/storage" --experimental --linked
psql "$DB_URL" -At -f scripts/backup/fingerprint.sql > "$OUT/fingerprint-after.json"
( cd "$OUT" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS )
echo "Done. Compare fingerprint-before.json and fingerprint-after.json: identical means nothing changed during the backup."
