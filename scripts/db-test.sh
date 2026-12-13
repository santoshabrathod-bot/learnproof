#!/usr/bin/env bash
# Applies all migrations to a fresh database and runs the RLS test suite.
# Needs a Postgres server; set PGHOST/PGPORT/PGUSER as usual.
set -euo pipefail
cd "$(dirname "$0")/.."
DB="${TEST_DB:-learnproof_test}"
psql -q -v ON_ERROR_STOP=1 -d postgres -c "drop database if exists $DB" -c "create database $DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f supabase/tests/00_supabase_stub.sql
for f in supabase/migrations/*.sql; do
  echo "migrate: $f"
  psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f"
done
for f in supabase/tests/[1-9]*.sql; do
  echo "test: $f"
  psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f"
done
echo "database tests passed"
