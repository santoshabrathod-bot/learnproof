# Guide 05: Backup and restore test on Windows (PowerShell 5.1)

For the Product Owner's own Windows computer. Assumes nothing is installed. Every command is typed
into **Windows PowerShell** (Start menu → type "PowerShell" → open "Windows PowerShell"). Paste a
command with right-click, press Enter, and wait for the prompt (`PS C:\...>`) to come back before the next one.

**What this touches:** it only *reads* the hosted learnproof-dev database. The restore happens in a
throwaway copy inside Docker on this computer. Nothing is deployed, merged, or changed online.

Scripts (all in `scripts\backup\windows\`, tested end to end on 19 Dec 2026 with synthetic data:
backup OK, restore PASSED, 21 of 21 checks):

| Script | Does |
|---|---|
| `get-supabase-cli.ps1` | Downloads the Supabase tool, checks it against the official checksum |
| `take-backup.ps1` | Takes the backup (read-only on Supabase) |
| `restore-to-local.ps1` | Restores into a local throwaway copy, runs every check, writes `restore-report.txt` |

---

## Step 1. Check the computer (5 minutes)

1. Windows 10 (version 22H2) or Windows 11. Check: press Windows+R, type `winver`, Enter.
2. At least **8 GB RAM** and **20 GB free disk** on C:.
3. Virtualisation switched on: Ctrl+Shift+Esc → Performance → CPU → "Virtualization: **Enabled**".
   If it says Disabled, stop and tell Claude (it is a BIOS setting).
4. Separately: Supabase → learnproof-dev → Database → Backups. Screenshot showing the 17 Dec entry
   and the newest entry with their times.

## Step 2. Install Docker Desktop (15–30 minutes, one restart)

Docker runs the throwaway database copy, and the Supabase tool uses it to make the backup.
Docker Desktop is free for personal use and for businesses under 250 staff and US$10M revenue.
1. Download "Docker Desktop for Windows – x86_64" from https://docs.docker.com/desktop/setup/install/windows-install/
2. Run the installer with the default ticks ("Use WSL 2"). It installs the Windows parts it needs. Restart when asked.
3. Open Docker Desktop, accept the terms, skip sign-in. Wait until the bottom-left says **Engine running**.
4. Check in PowerShell: `docker run --rm hello-world` → it prints "Hello from Docker!".

## Step 3. Install Node.js (5 minutes)

Used by the restore checks.
1. Download the **LTS** Windows installer (.msi) from https://nodejs.org/en/download
2. Install with defaults. **Close and reopen PowerShell.**
3. Check: `node -v` → prints v22 or v24.

## Step 4. Get the scripts and the Supabase tool (5 minutes)

```powershell
New-Item -ItemType Directory -Force C:\LearnProof | Out-Null
cd C:\LearnProof
$ProgressPreference = "SilentlyContinue"
Invoke-WebRequest -UseBasicParsing "https://github.com/santoshabrathod-bot/learnproof/archive/refs/heads/claude/project-thread-vvu65f.zip" -OutFile learnproof.zip
Expand-Archive learnproof.zip -DestinationPath . -Force
cd C:\LearnProof\learnproof-claude-project-thread-vvu65f
powershell -ExecutionPolicy Bypass -File scripts\backup\windows\get-supabase-cli.ps1
```
The last line should print "Checksum matches the official Supabase release" and "Supabase CLI ready".
(`-ExecutionPolicy Bypass` lets this one script run without changing any Windows setting.)

## Step 5. Sign the Supabase tool in to your account (2 minutes)

```powershell
& "$env:LOCALAPPDATA\LearnProof-Tools\supabase.exe" login
```
A browser opens; approve it. The access token is stored in Windows Credential Manager.

## Step 6. Take the backup (5–10 minutes)

Have ready: the **database password** of learnproof-dev (Supabase → Project Settings → Database;
if nobody knows it, *resetting* it is a configuration change: ask Claude first).

```powershell
cd C:\LearnProof\learnproof-claude-project-thread-vvu65f
powershell -ExecutionPolicy Bypass -File scripts\backup\windows\take-backup.ps1
```
It asks for the **Session pooler** connection string (Supabase → learnproof-dev → **Connect** →
"Session pooler" → copy) and then the password (typing is hidden). It finishes with **BACKUP OK**
and the folder name, e.g. `C:\Users\<you>\LearnProof-Backups\dev-20261219-1030`.
Send Claude the file `backup-summary.txt` from that folder (counts only, no personal data).

## Step 7. Restore into the throwaway copy and run the checks (10–20 minutes; first run downloads ~2 GB)

```powershell
powershell -ExecutionPolicy Bypass -File scripts\backup\windows\restore-to-local.ps1 -BackupDir "$env:USERPROFILE\LearnProof-Backups\dev-20261219-1030"
```
(use your folder name). It ends with **RESULT: PASSED** or **NOT PASSED**. Send Claude
`restore-report.txt` from the new `restore-...` folder inside the backup folder. It holds only
PASS/FAIL lines and counts. If it stops with an error, send a screenshot of the last 20 lines.

What it checks: checksums; empty target; restore in one transaction; files re-uploaded; structure
equal to the backup (tables, functions, who may call them, policies, triggers, indexes, migrations);
every row count equal; no broken links; test accounts sign in with their restored passwords; wrong
password refused; a real parent and the centre owner sign in on the copy with a one-time admin link
(their passwords are never needed or changed); each parent sees only their own children; signed-out
visitors and unrelated parents see nothing; every stored file downloads with an identical checksum and
is refused to outsiders.

## Step 8. App check against the copy (10 minutes)

While the copy is still running:
```powershell
cd C:\LearnProof\learnproof-claude-project-thread-vvu65f
$env:NEXT_PUBLIC_SUPABASE_URL = "http://127.0.0.1:54321"
$env:NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY = "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH"
$env:NEXT_PUBLIC_SITE_URL = "http://localhost:3000"
npm run dev
```
(the key is the fixed, public key of every local Supabase copy, not a secret). Open
http://localhost:3000/login, sign in as `e2e-parent@learnproof.test` / `LearnProof-Test-1!`.
Reaching the parent home page proves the app works against the restored copy. Screenshot it,
then press Ctrl+C in PowerShell.

## Step 9. Clean up

```powershell
powershell -ExecutionPolicy Bypass -File scripts\backup\windows\restore-to-local.ps1 -StopOnly
```
This deletes the throwaway copy. **Keep the backup folder** and protect it as below.

---

## Where the backup is stored, what is in it, how to protect it

**Location:** `C:\Users\<you>\LearnProof-Backups\dev-<date-time>\`. This is outside Documents and
Desktop, so OneDrive does not sync it by default, and only your Windows account can open it.

| File | Contains | Sensitive? |
|---|---|---|
| `data.sql` | **All rows**: parent emails and names, children's names, class, date of birth, consent records, answers, audit log, **password hashes** (bcrypt) | **Yes: personal data of children** |
| `storage\centre-files\...` | Files centres uploaded (study material PDFs, scans) | Yes |
| `schema.sql`, `roles.sql`, `storage-policies.sql`, `migration-history.sql` | Structure and rules; no personal data; no passwords | Low (same as the code) |
| `fingerprint-*.json` | Counts and hashes, stored file names | Low |
| `SHA256SUMS`, `backup-summary.txt`, `restore-...\restore-report.txt` | Checksums, counts, PASS/FAIL | Safe to share |

Protect it:
1. **Encrypt the disk.** Settings → Privacy & security → **Device encryption** (or BitLocker on
   Windows Pro) → On. Keep the recovery key somewhere safe.
2. **Never** email it, put it on WhatsApp/Drive/OneDrive/GitHub, or paste parts of `data.sql` into chats.
3. **Off-site copy (recommended):** an encrypted archive (7-Zip → Add to archive → AES-256, long
   password) on a USB drive kept elsewhere. Where else it may live is your decision.
4. **Retention:** keep it until a newer verified backup exists and for at least 90 days before any
   migration it protected; then delete the folder and empty the Recycle Bin.
5. The database password and the Supabase sign-in token are never written into the backup folder.
