<#
.SYNOPSIS
  Takes a complete, downloadable backup of the LearnProof Development database (Windows PowerShell 5.1).

.DESCRIPTION
  READ-ONLY on the Supabase project: it only reads. Produces in -OutDir:
    fingerprint-before.json  counts and hashes of the database, before
    roles.sql, schema.sql, data.sql (includes Auth accounts), migration-history.sql
    storage-policies.sql     rules that protect uploaded files
    storage\centre-files\... the uploaded files themselves
    fingerprint-after.json   must equal "before" (proves nothing changed during the backup)
    SHA256SUMS               checksum of every file
  Needs: Docker Desktop running, the Supabase CLI (see the Windows guide), and once: supabase login.

  The folder contains children's personal data and password hashes. Keep it private (see the guide).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\backup\windows\take-backup.ps1
#>
[CmdletBinding()]
param(
  [string]$OutDir = (Join-Path $env:USERPROFILE ("LearnProof-Backups\dev-" + (Get-Date -Format "yyyyMMdd-HHmm"))),
  [string]$ProjectRef = "xgcwrtgjybxqsahkfjnw",
  [string]$Supabase = (Join-Path $env:LOCALAPPDATA "LearnProof-Tools\supabase.exe"),
  # Session pooler connection string from Supabase: Connect > Session pooler. Asked for if not given.
  [string]$DbUrl,
  # "linked" for the real project. "local" is only for testing these scripts against a local stack.
  [ValidateSet("linked", "local")][string]$StorageMode = "linked",
  [string]$PgImage = "postgres:17-alpine"
)
$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $PSScriptRoot   # scripts\backup

function Step($n, $text) { Write-Host ""; Write-Host "[$n] $text" -ForegroundColor Cyan }
function Run([string]$exe, [string[]]$argList) {
  & $exe @argList
  if ($LASTEXITCODE -ne 0) { throw "Command failed (exit $LASTEXITCODE): $exe $($argList[0]) $($argList[1])" }
}
function Write-Sums([string]$dir) {
  $root = (Resolve-Path $dir).Path.TrimEnd('\', '/')
  $lines = Get-ChildItem -Path $root -Recurse -File | Where-Object { $_.Name -ne "SHA256SUMS" } | Sort-Object FullName | ForEach-Object {
    $rel = $_.FullName.Substring($root.Length + 1).Replace('\', '/')
    "{0}  ./{1}" -f (Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash.ToLower(), $rel
  }
  [IO.File]::WriteAllLines((Join-Path $root "SHA256SUMS"), [string[]]$lines, (New-Object Text.UTF8Encoding($false)))
  return @($lines).Count
}

# 0. Checks before starting
Step 0 "Checking tools"
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw "Docker is not installed. Follow step 2 of the Windows guide." }
docker info --format "{{.ServerVersion}}" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Docker Desktop is not running. Start it, wait for 'Engine running', then try again." }
if (-not (Test-Path $Supabase)) { throw "Supabase CLI not found at $Supabase. Follow step 4 of the Windows guide." }
if (Test-Path $OutDir) { if (Get-ChildItem $OutDir -Force | Select-Object -First 1) { throw "$OutDir already exists and is not empty. Choose a new folder." } }
New-Item -ItemType Directory -Force -Path (Join-Path $OutDir "storage") | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
Write-Host "Backup folder: $OutDir"

# Connection details. The password is read hidden and never written to disk.
if (-not $DbUrl) {
  Write-Host ""
  Write-Host "In Supabase: open learnproof-dev, click Connect, choose 'Session pooler', copy the connection string."
  $DbUrl = Read-Host "Paste the connection string (it contains [YOUR-PASSWORD])"
}
$DbUrl = $DbUrl.Trim()
if ($DbUrl -notmatch '^postgres(ql)?://') { throw "That does not look like a connection string (it should start with postgresql://)." }
if ($StorageMode -eq "linked" -and $DbUrl -notmatch [regex]::Escape($ProjectRef)) { throw "That connection string is not for learnproof-dev ($ProjectRef). Stopping." }
$plainPw = ""
if ($DbUrl -match '\[YOUR-PASSWORD\]') {
  $sec = Read-Host "Database password (typing is hidden)" -AsSecureString
  $plainPw = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
  $urlNoPw = $DbUrl.Replace(':[YOUR-PASSWORD]', '')
  $fullUrl = $DbUrl.Replace('[YOUR-PASSWORD]', [uri]::EscapeDataString($plainPw))
} else { $urlNoPw = $DbUrl; $fullUrl = $DbUrl }

$env:PGPASSWORD = $plainPw
function Psql([string]$sqlFile, [string]$outName, [string]$options = "") {
  $a = @("run", "--rm", "-e", "PGPASSWORD", "-v", "${OutDir}:/out", "-v", "${ScriptDir}:/scripts:ro")
  if ($options) { $a += @("-e", "PGOPTIONS=$options") }
  $a += @($PgImage, "psql", $urlNoPw, "-X", "-At", "-v", "ON_ERROR_STOP=1", "-f", "/scripts/$sqlFile", "-o", "/out/$outName")
  Run "docker" $a
}

try {
  Step 1 "Fingerprint of the database before the backup (read-only)"
  Psql "fingerprint.sql" "fingerprint-before.json"

  Step 2 "Roles";                       Run $Supabase @("db", "dump", "--db-url", $fullUrl, "-f", (Join-Path $OutDir "roles.sql"), "--role-only")
  Step 3 "Schema";                      Run $Supabase @("db", "dump", "--db-url", $fullUrl, "-f", (Join-Path $OutDir "schema.sql"))
  Step 4 "Data, including Auth accounts"; Run $Supabase @("db", "dump", "--db-url", $fullUrl, "-f", (Join-Path $OutDir "data.sql"), "--data-only", "--use-copy")
  Step 5 "Migration history";           Run $Supabase @("db", "dump", "--db-url", $fullUrl, "-f", (Join-Path $OutDir "migration-history.sql"), "--data-only", "-s", "supabase_migrations")
  Step 6 "Rules that protect uploaded files"
  Psql "storage-policies-export.sql" "storage-policies.sql" "-c search_path="

  Step 7 "Uploaded files (centre-files)"
  if ($StorageMode -eq "linked") {
    $work = Join-Path $env:LOCALAPPDATA "LearnProof-Tools\link"
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    Push-Location $work
    try {
      if (-not (Test-Path "supabase")) { Run $Supabase @("init") }
      $env:SUPABASE_DB_PASSWORD = $plainPw
      Run $Supabase @("link", "--project-ref", $ProjectRef)
      Run $Supabase @("storage", "cp", "-r", "ss:///centre-files", (Join-Path $OutDir "storage"), "--experimental", "--linked")
    } finally { Remove-Item Env:SUPABASE_DB_PASSWORD -ErrorAction SilentlyContinue; Pop-Location }
  } else {
    Run $Supabase @("storage", "cp", "-r", "ss:///centre-files", (Join-Path $OutDir "storage"), "--experimental", "--local")
  }

  Step 8 "Fingerprint after the backup"
  Psql "fingerprint.sql" "fingerprint-after.json"
} finally {
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  $plainPw = $null; $fullUrl = $null
}

Step 9 "Checking the result"
$before = Get-Content -Raw (Join-Path $OutDir "fingerprint-before.json") | ConvertFrom-Json
$after = Get-Content -Raw (Join-Path $OutDir "fingerprint-after.json") | ConvertFrom-Json
$changed = @($before.PSObject.Properties.Name | Where-Object { $_ -ne "taken_at" -and (ConvertTo-Json -Compress -Depth 20 $before.$_) -ne (ConvertTo-Json -Compress -Depth 20 $after.$_) })
$files = @(Get-ChildItem (Join-Path $OutDir "storage") -Recurse -File)
$n = Write-Sums $OutDir
$sizes = Get-ChildItem $OutDir -File | ForEach-Object { "  {0,-26} {1,12:N0} bytes" -f $_.Name, $_.Length }

$summary = @(
  "LearnProof backup summary (no personal data in this file)",
  "Taken:            $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')",
  "Folder:           $OutDir",
  "Public tables:    $($before.tables_public)",
  "Sign-in accounts: $($before.row_counts.'auth.users')",
  "Students:         $($before.row_counts.'public.students')",
  "Migrations:       $(@($before.migrations).Count), last $(@($before.migrations)[-1])",
  "Stored files:     $(@($before.storage_objects).Count) in database, $($files.Count) downloaded",
  "Checksums:        $n files listed in SHA256SUMS",
  "Changed during backup: $(if ($changed.Count) { $changed -join ', ' } else { 'nothing' })",
  "Files:") + $sizes
[IO.File]::WriteAllLines((Join-Path $OutDir "backup-summary.txt"), [string[]]$summary, (New-Object Text.UTF8Encoding($false)))
Write-Host ""
$summary | ForEach-Object { Write-Host $_ }

if ($changed.Count -or $files.Count -ne @($before.storage_objects).Count) {
  Write-Host ""; Write-Host "BACKUP NOT OK: see the lines above. Send backup-summary.txt to Claude." -ForegroundColor Red; exit 1
}
Write-Host ""; Write-Host "BACKUP OK. Next: restore it with restore-to-local.ps1 (step 7 of the guide)." -ForegroundColor Green
