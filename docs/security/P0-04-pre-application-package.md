# P0-04 pre-application verification package (migration 52)

Migration: `supabase/migrations/20261217000052_lock_privileged_functions.sql`
(PR 23, branch `claude/project-thread-188rd2`, head `cdcf8bbdbf75365d4b5fdfd565a26f1ebe213b0b`,
unchanged since 2026-12-17T14:19:28Z). Target: **learnproof-dev only.**

**Status: NOT READY TO REQUEST APPROVAL.** Checks 5 and 6 fail because no real backup has been verified.

| # | Check | Result | Evidence |
|---|---|---|---|
| 1 | Migration history verified | PASS | 51 rows in `supabase_migrations.schema_migrations` (19 Dec, read-only) |
| 2 | Migration 51 applied | PASS | last version 20261217062806 `material_figures` |
| 3 | Migration 52 not applied | PASS | not in history; 13 functions still callable signed-out |
| 4 | File matches reviewed PR 23 | PASS | sha256 `b3992ff8…946e` (up), `8e70fd39…4c6a94e` (down); PR head unchanged |
| 5 | Backup available | **FAIL** | no managed-backup timestamp seen; no logical backup exists |
| 6 | Isolated restore test | **PARTIAL** | procedure PASS on synthetic data (report 04); real dev backup not yet restored |
| 7 | Security and regression tests | PASS | see below |

## Check 7 detail

- Plain Postgres 16 test DB: `main` 594 checks pass; PR 23 branch 625 pass (31 new in test 58).
- Real Supabase (Postgres 17) restored copy with migration 52 applied:
  - signed-out callable functions 13 → **0**; all other schema keys unchanged.
  - 19 of 22 API checks pass; the other 3 are trigger functions, which the API never exposes;
    the catalogue confirms `anon` and `authenticated` have no EXECUTE on them.
  - Still works: parent `set_consent`, owner profile update and activity log, batch creation
    firing its trigger, `ai_allowed_for_assessment`.
  - Still denied: another parent's consent, a parent acting on a centre.
- Rollback: down then up both succeed. After down, function and table permissions equal dev's
  current values exactly (order-insensitive hashes `054efbf8…` / `54d61300…`).

## Next step

When checks 5 and 6 pass, request explicit approval to apply migration 52 to learnproof-dev,
following checklist 03. Not authorised now: applying it, merging PR 23, deploying.
