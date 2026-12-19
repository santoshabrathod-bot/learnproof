<#
.SYNOPSIS
  Downloads the Supabase command-line tool (v3.7.0) for Windows, checks it is the genuine file, and
  puts it in %LOCALAPPDATA%\LearnProof-Tools\supabase.exe. Changes nothing else on the computer.
#>
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$tools = Join-Path $env:LOCALAPPDATA "LearnProof-Tools"
New-Item -ItemType Directory -Force -Path $tools | Out-Null
if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") {
  $name = "supabase_3.7.0_windows_arm64.zip"; $sha = "637399ec0a1623ba8d386f3abae8fd07af6d3ba1f183a48569cb17d754ad96a4"
} else {
  $name = "supabase_3.7.0_windows_amd64.zip"; $sha = "5f3bb0b416ef19ac8a8eb29b7dae003cf2cf71c5636689d209d56d6690c59621"
}
$zip = Join-Path $tools $name
Write-Host "Downloading $name (about 65 MB)..."
Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/supabase/cli/releases/download/v3.7.0/$name" -OutFile $zip
$got = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLower()
if ($got -ne $sha) { Remove-Item $zip; throw "Checksum does not match the official release. The file was deleted. Tell Claude." }
Write-Host "Checksum matches the official Supabase release."
Expand-Archive -LiteralPath $zip -DestinationPath $tools -Force
Remove-Item $zip
& (Join-Path $tools "supabase.exe") --version
Write-Host "Supabase CLI ready: $(Join-Path $tools 'supabase.exe')" -ForegroundColor Green
