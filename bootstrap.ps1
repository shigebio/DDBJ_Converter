param([string] $Target = 'ddbj_mss_builder')
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$TargetPath = Join-Path (Get-Location).Path $Target
if (Test-Path -LiteralPath $TargetPath) { throw "Output directory already exists: $TargetPath" }
if (-not (Get-Command rails -ErrorAction SilentlyContinue)) { throw 'Install Rails 8.1.4 first' }
& rails _8.1.4_ new $Target --database=sqlite3 --skip-git
if ($LASTEXITCODE -ne 0) { throw "rails new failed ($LASTEXITCODE)" }
Copy-Item -Path (Join-Path $Root 'rails_overlay\*') -Destination $TargetPath -Recurse -Force
Write-Host "Rails generated: $TargetPath"
