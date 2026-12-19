# Report 04: Recovery verification, 19 Dec 2026

**Verdict: recovery readiness NOT PASSED.** The restore *procedure* is proven end to end on a
throwaway copy with synthetic data, and a serious trap in the standard procedure was found and
fixed. But **no real backup of learnproof-dev has been seen or restored**, so recoverability of the
real Development data is not demonstrated.

No hosted database was modified. Every write happened on local, throwaway stacks that have been or
will be destroyed. No real student data was copied anywhere.

## 1. The reported 17 Dec backup

| Question | Finding | Label |
|---|---|---|
| Does it exist? | No dump files in the project folder or uploads; no confirmation message after 17 Dec 14:35 UTC. | UNVERIFIED |
| Managed daily backup for 17 Dec? | Org is on Pro (daily, 7-day retention), so one *should* exist and would expire around **24 Dec**. The tools available here cannot list backups. | UNVERIFIED |
| Correct database? | Cannot tell without seeing it. | UNVERIFIED |
| Recoverable? | A managed backup can only be restored **in place** over learnproof-dev (downtime, overwrites everything since). It cannot be downloaded or test-restored elsewhere. | VERIFIED (Supabase docs) |
| Contents? | Managed backup: whole Postgres incl. Auth; **excludes Storage files and custom-role passwords**. | VERIFIED (Supabase docs) |

**PO action:** Dashboard → learnproof-dev → Database → Backups: note the 17 Dec entry and the
latest entry with exact UTC timestamps (screenshot). Then take a logical backup with
`scripts/backup/take-backup.sh` (SOP 01 §3).

## 2. Source fingerprint: learnproof-dev (read-only, 19 Dec 08:16 UTC) — VERIFIED EXISTING

80 public tables, RLS on all 80; constraints FK 173 / check 168 / unique 47 / PK 80, 0 unvalidated;
177 functions, **13 executable by signed-out users (`anon`)**; 89 policies; 61 triggers;
172 indexes; 3 views; 1 bucket with 2 files (452,992 and 9,119,544 bytes); 9 Auth users,
9 identities; **51 migrations, last 20261217062806 (material_figures); migration 52 not applied.**

Dev matches the repository: a local real-Supabase (Postgres 17) build of `main` + PR 22's
migration 51 has identical tables, constraints, grants, policies, triggers, indexes and enums.
Nine function bodies differ only by stripped comments; with comments and whitespace removed the
function hash is equal (4490c619…). All 51 repository migrations apply cleanly on real Supabase
Postgres 17 (CI only tests on Postgres 16 with a stub — VERIFIED GAP).

## 3. Rehearsal method

1. Built a local Supabase stack from the repository migrations (same schema as dev).
2. Seeded **synthetic** data only through the app's own functions: parents, a child, consent
   given and withdrawn, a centre, invite and redeem, a topic, an assessment, study material with
   2 uploaded files.
3. Took a backup with the same commands as `take-backup.sh`.
4. **Destroyed the source stack** (`supabase stop --no-backup`).
5. Restored into a separate, empty stack and verified.

## 4. Results

| Area | Result | Evidence |
|---|---|---|
| Standard Supabase restore (roles + schema + data) | **FAIL** — 177 functions callable signed-out (should be 13), table grants differ, 3 storage policies missing (86 vs 89) | fingerprint diff |
| Corrected restore (`pre-restore.sql` + `storage-policies.sql`) | PASS — exit 0, single transaction | restore log |
| Fingerprint, every key | PASS — equal (rows 801 = 801 across 117 tables; anon 13; policies 89; triggers 61; indexes 172; ACL hashes f45e4f71… / e97308ef…; Auth hash ecdca014…; 51 migrations) | `fp_source` vs `fp_target` |
| Relationships | PASS — 0 orphans across 173 foreign keys | `fk-orphans.sql` |
| Auth | PASS — restored password signs in; wrong password rejected | `rehearsal-checks.mjs` |
| Permissions | PASS — parent sees own child only; other parent and signed-out denied | same |
| Storage | PASS — both files restored, md5 equal (f5b83dbd…, a5316c7f…); signed-out and unrelated parent downloads denied | same |
| Functional checks total | **17 / 17 PASS** | same |
| Migration history | PASS — 51 rows restored (needs separate dump; normal dumps omit it) | fingerprint |
| App connectivity | PASS — `next build` against restored stack; browser sign-in as parent reached `/p` and showed the synthetic child | screenshot |
| Custom-role passwords | Not included in any backup by design; must be reset after a real restore | Supabase docs |

## 5. What remains for PASS

1. PO confirms managed-backup timestamps (screenshot).
2. PO takes a logical backup of learnproof-dev with `take-backup.sh`.
3. That backup is restored into a throwaway stack with SOP 02 and passes every criterion.
   **PO DECISION:** where that rehearsal happens. Either (a) the PO runs `restore-to-local.sh`
   on their own computer, or (b) the PO places the backup folder in the project's private files so
   it can be rehearsed here and deleted afterwards. Dev holds 9 accounts and 2 student records;
   the PO decides whether those are test or real people.

## 6. Live demonstration of S-01 (for the record)

On the restored copy, a signed-out call to `consent_state` returned `true`: anyone with a
student ID can read a child's consent answers. This is what migration 52 (P0-04) closes.
