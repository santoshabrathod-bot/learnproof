# Change log: backup and recovery

| Date (UTC) | Change | By |
|---|---|---|
| 2026-12-19 | Created SOP 01, SOP 02, checklist 03, report 04 and `scripts/backup/*`. Found and fixed the default-privileges / storage-policy trap in the standard restore. Verdict: NOT PASSED pending a real backup. | Claude (requested by PO) |
| 2026-12-19 | Added Windows PowerShell 5.1 scripts (`scripts/backup/windows/`), `restore-checks.mjs` for a real backup (no real passwords needed), and guide 05. Tested end to end on synthetic data: backup OK, restore PASSED, 21/21 checks. PO chose to run the real restore on their own computer. | Claude (requested by PO) |
