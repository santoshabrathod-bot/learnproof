# Checklist 03: Before applying any migration to a hosted database

Copy this into the PR or approval request and tick every line with evidence. **Any unticked line
means STOP.**

| # | Check | Evidence to attach |
|---|---|---|
| 1 | Written PO approval for *this* migration on *this* environment | Link to the message |
| 2 | Migration history read from the target; last applied version recorded | `select version, name from supabase_migrations.schema_migrations order by version desc limit 5` |
| 3 | The previous migration is applied | Same query |
| 4 | The migration being applied is **not** already applied | Same query |
| 5 | The file is byte-identical to the reviewed PR commit | `sha256sum` of file at PR head vs file to apply |
| 6 | A rollback file exists and was tested (down then up) on an isolated copy | Test log |
| 7 | Managed backup present in Dashboard → Database → Backups, timestamp within 24 h | Screenshot / timestamp (UTC) |
| 8 | Fresh **logical** backup taken with `take-backup.sh` today; `SHA256SUMS` written; fingerprint before = after | Folder name, file sizes, fingerprint summary |
| 9 | That backup was restored into an isolated stack and passed SOP 02 | Verification report |
| 10 | Security and regression tests pass on the isolated copy with the migration applied | Test counts |
| 11 | Fingerprint of the target taken immediately before applying, equal to item 8 | JSON |
| 12 | Someone is available to roll back for 30 minutes after applying | Name |

After applying: re-run the fingerprint, run the migration's own checks, and record the result in
the change log.
