<#
.SYNOPSIS
  Restores a LearnProof backup into a LOCAL, EMPTY, throwaway Supabase stack on this computer and verifies it
  (Windows PowerShell 5.1). It never connects to any hosted Supabase project.

.DESCRIPTION
  1. Checks every file against SHA256SUMS.
  2. Starts a fresh local Supabase stack in Docker (wipes any earlier restore-target stack first).
  3. Restores roles, schema, file-protection rules, data and migration history in ONE transaction,
     with the default-permissions fix first (otherwise every function opens to signed-out users).
  4. Re-uploads the stored files.
  5. Compares the restored copy's fingerprint with the backup's, checks every foreign key,
     and runs the recovery checks (sign-in, privacy rules, files).
  Writes restore-report.txt into a new "restore-<time>" folder inside the backup folder. The report holds
  only PASS/FAIL lines and counts: it is safe to share. Leaves the local stack running for the app check;
  stop it with -StopOnly.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\backup\windows\restore-to-local.ps1 -BackupDir "$env:USERPROFILE\LearnProof-Backups\dev-20261219-1030"
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\backup\windows\restore-to-local.ps1 -StopOnly
#>
[CmdletBinding()]
param(
  [string]$BackupDir,
  [string]$TargetDir = (Join-Path $env:LOCALAPPDATA "LearnProof-Tools\restore-target"),
  [string]$Supabase = (Join-Path $env:LOCALAPPDATA "LearnProof-Tools\supabase.exe"),
  [switch]$StopOnly
)
$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $PSScriptRoot          # scripts\backup
$RepoDir = Split-Path -Parent (Split-Path -Parent $ScriptDir)
$Exclude = "realtime,studio,edge-runtime,logflare,vector,imgproxy,postgres-meta,mailpit,supavisor"
$Utf8 = New-Object Text.UTF8Encoding($false)

function Step($n, $text) { Write-Host ""; Write-Host "[$n] $text" -ForegroundColor Cyan }
function Run([string]$exe, [string[]]$argList) {
  & $exe @argList
  if ($LASTEXITCODE -ne 0) { throw "Command failed (exit $LASTEXITCODE): $exe $($argList[0]) $($argList[1])" }
}
function Stop-Target {
  if (Test-Path (Join-Path $TargetDir "supabase")) {
    Push-Location $TargetDir
    try { & $Supabase stop --no-backup | Out-Host } finally { Pop-Location }
  }
}

if (-not (Test-Path $Supabase)) { throw "Supabase CLI not found at $Supabase. Follow step 4 of the Windows guide." }
if ($StopOnly) { Stop-Target; Write-Host "Local restore stack stopped and its data deleted."; exit 0 }
if (-not $BackupDir) { throw "Give -BackupDir: the folder made by take-backup.ps1." }
$BackupDir = (Resolve-Path $BackupDir).Path
docker info --format "{{.ServerVersion}}" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Docker Desktop is not running. Start it, wait for 'Engine running', then try again." }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { throw "Node.js is not installed. Follow step 3 of the Windows guide." }

$ResultDir = Join-Path $BackupDir ("restore-" + (Get-Date -Format "yyyyMMdd-HHmm"))
New-Item -ItemType Directory -Force -Path $ResultDir | Out-Null
$report = New-Object Collections.Generic.List[string]
function Note([string]$line) { $report.Add($line); Write-Host $line }
Note "LearnProof restore report (no personal data in this file)"
Note "Run at: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')   Backup folder: $(Split-Path -Leaf $BackupDir)"
$failures = 0

# 1. Checksums
Step 1 "Checking every backup file against SHA256SUMS"
$bad = 0; $listed = 0
foreach ($line in [IO.File]::ReadAllLines((Join-Path $BackupDir "SHA256SUMS"))) {
  if (-not $line.Trim()) { continue }
  $listed++
  $want, $rel = $line -split '  \./', 2
  $path = Join-Path $BackupDir ($rel.Replace('/', [IO.Path]::DirectorySeparatorChar))
  if (-not (Test-Path -LiteralPath $path) -or (Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash.ToLower() -ne $want) { $bad++; Write-Host "  MISMATCH: $rel" -ForegroundColor Red }
}
Note ("{0}  checksums: {1} files, {2} mismatched" -f $(if ($bad) { "FAIL" } else { "PASS" }), $listed, $bad)
if ($bad) { throw "Backup files are damaged or changed. Stopping before any restore." }

# 2. Fresh local stack
Step 2 "Starting an empty local Supabase stack (first run downloads about 2 GB)"
Stop-Target
if (Test-Path $TargetDir) { Remove-Item -Recurse -Force $TargetDir }
New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
Push-Location $TargetDir
try {
  Run $Supabase @("init")
  Run $Supabase @("start", "-x", $Exclude)
  $status = (& $Supabase status -o json | Out-String) | ConvertFrom-Json
} finally { Pop-Location }
$db = @(docker ps --filter "name=supabase_db_" --format "{{.Names}}")
if ($db.Count -ne 1) { throw "Expected one local database container, found $($db.Count): $($db -join ', '). Stop other local Supabase stacks first." }
$db = $db[0]
function DbSql([string[]]$psqlArgs) {
  $a = @("exec", "-e", "PGPASSWORD=postgres", $db, "psql", "-h", "127.0.0.1", "-U", "postgres", "-d", "postgres", "-X") + $psqlArgs
  & docker @a
}
$tables = (DbSql @("-At", "-c", "select count(*) from pg_tables where schemaname='public'") | Out-String).Trim()
if ($tables -ne "0") { throw "The local target is not empty ($tables tables). Stopping." }
Note "PASS  target is a new, empty local database (container $db)"

# 3. Restore
Step 3 "Removing empty COPY blocks from data.sql"
$dataOut = Join-Path $TargetDir "data.restore.sql"
$w = New-Object IO.StreamWriter($dataOut, $false, $Utf8); $w.NewLine = "`n"
$buf = New-Object Collections.Generic.List[string]; $inCopy = $false; $removed = 0
foreach ($line in [IO.File]::ReadLines((Join-Path $BackupDir "data.sql"), $Utf8)) {
  if (-not $inCopy -and $line.StartsWith("COPY ")) { $inCopy = $true; $buf.Clear(); $buf.Add($line); continue }
  if ($inCopy) {
    $buf.Add($line)
    if ($line -eq "\.") { $inCopy = $false; if ($buf.Count -eq 2) { $removed++ } else { foreach ($b in $buf) { $w.WriteLine($b) } } }
    continue
  }
  $w.WriteLine($line)
}
$w.Close()
Write-Host "  removed $removed empty COPY blocks"

Step 4 "Restoring into the local database in one transaction"
Run "docker" @("exec", $db, "mkdir", "-p", "/tmp/restore")
$copy = @{
  "pre-restore.sql" = (Join-Path $ScriptDir "pre-restore.sql"); "post-restore.sql" = (Join-Path $ScriptDir "post-restore.sql")
  "fingerprint.sql" = (Join-Path $ScriptDir "fingerprint.sql"); "fk-orphans.sql" = (Join-Path $ScriptDir "fk-orphans.sql")
  "roles.sql" = (Join-Path $BackupDir "roles.sql"); "schema.sql" = (Join-Path $BackupDir "schema.sql")
  "storage-policies.sql" = (Join-Path $BackupDir "storage-policies.sql"); "migration-history.sql" = (Join-Path $BackupDir "migration-history.sql")
  "data.restore.sql" = $dataOut
}
foreach ($k in $copy.Keys) { Run "docker" @("cp", $copy[$k], "${db}:/tmp/restore/$k") }
$restoreLog = Join-Path $ResultDir "restore-psql.log"
$a = @("--single-transaction", "-q", "-v", "ON_ERROR_STOP=1",
  "-f", "/tmp/restore/pre-restore.sql", "-f", "/tmp/restore/roles.sql", "-f", "/tmp/restore/schema.sql",
  "-f", "/tmp/restore/storage-policies.sql", "-f", "/tmp/restore/post-restore.sql",
  "-c", "SET session_replication_role = replica",
  "-f", "/tmp/restore/data.restore.sql", "-f", "/tmp/restore/migration-history.sql")
$ErrorActionPreference = "Continue"
$out = DbSql $a 2>&1 | ForEach-Object { "$_" }
$code = $LASTEXITCODE
$ErrorActionPreference = "Stop"
[IO.File]::WriteAllLines($restoreLog, [string[]]@($out), $Utf8)
if ($code -ne 0) {
  Note "FAIL  database restore (exit $code). Last lines:"; @($out) | Select-Object -Last 5 | ForEach-Object { Note "      $_" }
  [IO.File]::WriteAllLines((Join-Path $ResultDir "restore-report.txt"), $report, $Utf8)
  throw "Restore failed; nothing else was run. Send $ResultDir\restore-report.txt to Claude."
}
Note "PASS  database restore (one transaction, exit 0)"

# 4. Files
Step 5 "Re-uploading stored files"
$keys = @{}; foreach ($p in $status.PSObject.Properties) { $keys[$p.Name] = "$($p.Value)" }
$apiUrl = $keys["API_URL"]; $anon = $keys["PUBLISHABLE_KEY"]; $service = $keys["SECRET_KEY"]
if (-not $anon) { $anon = $keys["ANON_KEY"] }; if (-not $service) { $service = $keys["SERVICE_ROLE_KEY"] }
if (-not $apiUrl -or -not $anon -or -not $service) { throw "Could not read the local stack's keys from 'supabase status'." }
if (-not (Test-Path (Join-Path $RepoDir "node_modules\@supabase\supabase-js"))) {
  Write-Host "  installing the project's JavaScript packages (one time, a few minutes)"
  Push-Location $RepoDir; try { Run "npm" @("ci", "--ignore-scripts", "--no-audit", "--no-fund") } finally { Pop-Location }
}
$env:API_URL = $apiUrl; $env:ANON_KEY = $anon; $env:SERVICE_KEY = $service
$env:STORAGE_DIR = Join-Path $BackupDir "storage"; $env:FINGERPRINT = Join-Path $BackupDir "fingerprint-before.json"
$up = & node (Join-Path $ScriptDir "restore-storage.mjs") (Join-Path $BackupDir "storage") "centre-files" | Out-String
if ($LASTEXITCODE -ne 0) { $failures++; Note "FAIL  re-upload stored files: $($up.Trim())" } else { Note "PASS  re-upload stored files: $($up.Trim())" }

# 5. Fingerprint, foreign keys
Step 6 "Comparing the restored copy with the backup's fingerprint"
DbSql @("-At", "-f", "/tmp/restore/fingerprint.sql", "-o", "/tmp/restore/fingerprint-restored.json") | Out-Null
Run "docker" @("cp", "${db}:/tmp/restore/fingerprint-restored.json", (Join-Path $ResultDir "fingerprint-restored.json"))
$src = Get-Content -Raw (Join-Path $BackupDir "fingerprint-before.json") | ConvertFrom-Json
$dst = Get-Content -Raw (Join-Path $ResultDir "fingerprint-restored.json") | ConvertFrom-Json
$diff = @()
foreach ($k in $src.PSObject.Properties.Name) {
  if ($k -eq "taken_at" -or $k -eq "row_counts") { continue }
  if ((ConvertTo-Json -Compress -Depth 20 $src.$k) -ne (ConvertTo-Json -Compress -Depth 20 $dst.$k)) { $diff += $k }
}
$rowDiff = @(); $onlyOneSide = @(); $rowsSrc = 0; $rowsDst = 0
$names = @($src.row_counts.PSObject.Properties.Name) + @($dst.row_counts.PSObject.Properties.Name) | Sort-Object -Unique
foreach ($t in $names) {
  $s = $src.row_counts.$t; $d = $dst.row_counts.$t
  if ($null -eq $s -or $null -eq $d) { if ([int]("0" + $s) + [int]("0" + $d) -gt 0) { $rowDiff += $t } else { $onlyOneSide += $t }; continue }
  $rowsSrc += [int64]$s; $rowsDst += [int64]$d
  if ([int64]$s -ne [int64]$d) { $rowDiff += $t }
}
Note ("{0}  structure: tables {1}, functions {2}, signed-out callable {3}, policies {4}, triggers {5}, indexes {6}, migrations {7}{8}" -f `
  $(if ($diff.Count) { "FAIL" } else { "PASS" }), $dst.tables_public, $dst.functions_public, $dst.anon_executable, $dst.policies, $dst.triggers, $dst.indexes, @($dst.migrations).Count,
  $(if ($diff.Count) { "  DIFFERENT: " + ($diff -join ", ") } else { "  (all equal to backup)" }))
Note ("{0}  rows: {1} restored, {2} in backup{3}" -f $(if ($rowDiff.Count) { "FAIL" } else { "PASS" }), $rowsDst, $rowsSrc, $(if ($rowDiff.Count) { "  DIFFERENT: " + ($rowDiff -join ", ") } else { "" }))
if ($onlyOneSide.Count) { Note ("INFO  empty tables present on one side only (version difference, no data): " + ($onlyOneSide -join ", ")) }
if ($diff.Count -or $rowDiff.Count) { $failures++ }

$fk = (DbSql @("-At", "-F", "|", "-f", "/tmp/restore/fk-orphans.sql") | Out-String).Trim()
$orphans, $fkCount = $fk -split '\|', 2
if ($orphans -eq "[]") { Note "PASS  relationships: 0 broken links across $fkCount foreign keys" } else { $failures++; Note "FAIL  relationships: $orphans" }

# 6. Behaviour checks
Step 7 "Recovery checks: sign-in, privacy rules, stored files"
$checks = & node (Join-Path $ScriptDir "restore-checks.mjs") 2>&1 | ForEach-Object { "$_" }
if ($LASTEXITCODE -ne 0) { $failures++ }
foreach ($c in $checks) { Note "      $c" }

Note ""
if ($failures) { Note "RESULT: NOT PASSED ($failures problem area(s)). Send this file to Claude." }
else { Note "RESULT: PASSED. The local copy is a complete, working restore of the backup." }
[IO.File]::WriteAllLines((Join-Path $ResultDir "restore-report.txt"), $report, $Utf8)
Remove-Item $dataOut -ErrorAction SilentlyContinue
Write-Host ""
Write-Host "Report saved: $ResultDir\restore-report.txt" -ForegroundColor Green
Write-Host "The local copy is still running for the app check (guide step 8). Stop it afterwards with -StopOnly."
foreach ($v in "API_URL", "ANON_KEY", "SERVICE_KEY", "STORAGE_DIR", "FINGERPRINT") { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
if ($failures) { exit 1 }
