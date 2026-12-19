# Backup and recovery (LearnProof V2.1.1, Phase 1 Priority One)

| Document | Purpose |
|---|---|
| [01-backup-recovery-sop.md](01-backup-recovery-sop.md) | What is protected, by what, how often, and who does it |
| [02-database-restore-sop.md](02-database-restore-sop.md) | Step-by-step restore into an isolated, empty environment |
| [03-pre-migration-backup-checklist.md](03-pre-migration-backup-checklist.md) | Gate to pass before any migration is applied to a hosted database |
| [04-recovery-verification-report-2026-12-19.md](04-recovery-verification-report-2026-12-19.md) | Evidence from the 19 Dec 2026 rehearsal and the readiness verdict |
| [05-windows-guide.md](05-windows-guide.md) | Step-by-step backup and restore test on Windows PowerShell 5.1 |
| [CHANGELOG.md](CHANGELOG.md) | Change log for these documents and scripts |

Scripts live in `scripts/backup/`. Nothing in this folder changes any hosted database; the only
scripts that touch a hosted project (`take-backup.sh`, `fingerprint.sql`,
`storage-policies-export.sql`) are read-only.

Labels used: **VERIFIED EXISTING**, **VERIFIED GAP**, **PROPOSED IMPLEMENTATION**, **UNVERIFIED**,
**PO DECISION**.
