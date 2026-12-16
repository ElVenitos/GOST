# release.ps1 — полный цикл релиза GOST.
#   1) поднимает версию в src\AssemblyInfo.cs
#   2) собирает GOST.exe (src\build_exe.ps1) + приёмочный тест tests\smoke.ps1
#   3) пакует portable-архив dist\GOST-<версия>-portable.zip
#   4) коммит + тег v<версия> + push
#   5) GitHub-релиз через gh (нужна авторизация: gh auth login)
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File release.ps1 -Version 1.0.1 [-Notes "текст"]
param(
    [Parameter(Mandatory = $true)][string]$Version,
    [string]$Notes = ""
)
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

# 1) версия в AssemblyInfo.cs
$ai = Join-Path $root "src\AssemblyInfo.cs"
$txt = Get-Content $ai -Raw -Encoding UTF8
$txt = $txt -replace 'AssemblyVersion\("[^"]+"\)', ('AssemblyVersion("' + $Version + '")')
$txt = $txt -replace 'AssemblyFileVersion\("[^"]+"\)', ('AssemblyFileVersion("' + $Version + '")')
Set-Content $ai $txt -Encoding UTF8 -NoNewline
Write-Host ("version -> " + $Version)

# 2) зависимости + сборка
& (Join-Path $root "internal\fetch-deps.ps1")
if ($null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "fetch-deps failed (exit $LASTEXITCODE)" }
& (Join-Path $root "src\build_exe.ps1")
if ($null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "build_exe failed (exit $LASTEXITCODE)" }

# 2b) приёмочный smoke-тест: битая сборка не должна уйти в релиз
& (Join-Path $root "tests\smoke.ps1")
if ($LASTEXITCODE -ne 0) { throw "smoke tests failed (exit $LASTEXITCODE)" }

# 3) portable-архив (через чистый staging: без obj, internal\figures, логов и временных файлов)
$dist = Join-Path $root "dist"
if (-not (Test-Path $dist)) { New-Item -ItemType Directory -Path $dist | Out-Null }
$zip = Join-Path $dist ("GOST-" + $Version + "-portable.zip")
if (Test-Path $zip) { Remove-Item $zip -Force }
$stage = Join-Path $dist "stage"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Path $stage | Out-Null
robocopy $root $stage /E /XD "$root\src\obj" "$root\internal\figures" "$root\result_docx" "$root\result_pdf" "$root\dist" "$root\.git" /XF "last_run.log" "input.md" "~$*" "full*.png" "capture.ps1" | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed (exit $LASTEXITCODE)" }
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip -CompressionLevel Optimal
Remove-Item $stage -Recurse -Force
Write-Host ("zip: " + $zip + " (" + [Math]::Round((Get-Item $zip).Length / 1MB, 1) + " MB)")

# 4) git: коммит, тег, push
git add -A
if ($LASTEXITCODE -ne 0) { throw "git add failed (exit $LASTEXITCODE)" }
git commit -m ("release v" + $Version)
if ($LASTEXITCODE -ne 0) { throw "git commit failed (exit $LASTEXITCODE)" }
git tag ("v" + $Version)
if ($LASTEXITCODE -ne 0) { throw "git tag failed (exit $LASTEXITCODE)" }
$up = git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null
if ($LASTEXITCODE -ne 0) {
    git push -u origin main
    if ($LASTEXITCODE -ne 0) { throw "git push failed (exit $LASTEXITCODE)" }
    git push origin ("v" + $Version)
    if ($LASTEXITCODE -ne 0) { throw "git push (tag) failed (exit $LASTEXITCODE)" }
} else {
    git push
    if ($LASTEXITCODE -ne 0) { throw "git push failed (exit $LASTEXITCODE)" }
    git push origin ("v" + $Version)
    if ($LASTEXITCODE -ne 0) { throw "git push (tag) failed (exit $LASTEXITCODE)" }
}

# 5) GitHub-релиз
if (-not $Notes) { $Notes = ("Portable-архив GOST " + $Version + ": распакуй и запусти GOST.exe.") }
gh release create ("v" + $Version) $zip --title ("GOST " + $Version) --notes $Notes
if ($LASTEXITCODE -ne 0) { throw "gh release create failed (exit $LASTEXITCODE)" }
Write-Host ("release v" + $Version + " done")