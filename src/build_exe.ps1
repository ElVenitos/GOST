# build_exe.ps1 — собирает GOST.exe (WPF, .NET Framework 4.8) системным MSBuild.
# Результат: GOST.exe в корне папки (рядом с internal\).
$ErrorActionPreference = "Stop"
# clean obj\ before build: stale artifacts are sometimes locked by other processes
$objDir = Join-Path $PSScriptRoot "obj"
if (Test-Path $objDir) { Remove-Item $objDir -Recurse -Force -ErrorAction SilentlyContinue }
$msbuild = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe"
if (-not (Test-Path $msbuild)) { $msbuild = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\MSBuild.exe" }
if (-not (Test-Path $msbuild)) { throw "MSBuild v4 not found" }
& $msbuild (Join-Path $PSScriptRoot "GOST.csproj") /p:Configuration=Release /p:Platform=AnyCPU /v:m /nologo
if ($LASTEXITCODE -ne 0) { throw "MSBuild failed (exit $LASTEXITCODE)" }
$exe = Join-Path (Split-Path -Parent $PSScriptRoot) "GOST.exe"
if (-not (Test-Path $exe)) { throw "GOST.exe not produced" }
$root = Split-Path -Parent $PSScriptRoot
$ico = Join-Path $PSScriptRoot "app.ico"
if (Test-Path $ico) { Copy-Item $ico (Join-Path $root "app.ico") -Force }
Write-Host ("Built: " + $exe + " (" + (Get-Item $exe).Length + " bytes)")