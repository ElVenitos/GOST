# tests/smoke.ps1 — приёмочный smoke-тест GOST.exe.
# Проверяет: version, doctor, build с титульником и без, --result, --profile,
# settings set/show/profiles/use/delete (с откатом), линтер check.
#
# Usage:   powershell -NoProfile -ExecutionPolicy Bypass -File tests\smoke.ps1
# Exit:    0 — все проверки пройдены, 1 — есть провалы.
#
# Файл хранится в UTF-8 с BOM (PS 5.1 иначе читает кириллицу как ANSI).
param([string]$Exe = "")

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$root = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($Exe)) { $Exe = Join-Path $root "GOST.exe" }
if (-not (Test-Path -LiteralPath $Exe)) {
    Write-Host "FAIL: GOST.exe не найден: $Exe" -ForegroundColor Red
    exit 1
}

Add-Type -AssemblyName System.IO.Compression.FileSystem

$script:Failed = 0
$script:N = 0
function Ok([string]$name) { Write-Host ("  OK   " + $name) -ForegroundColor Green }
function Bad([string]$name, [string]$detail) {
    $script:Failed++
    Write-Host ("  FAIL " + $name + $(if ($detail) { " — " + $detail } else { "" })) -ForegroundColor Red
}
function Check([string]$name, [bool]$cond, [string]$detail) {
    if ($cond) { Ok $name } else { Bad $name $detail }
}

# WinExe: запускаем через Start-Process с перехватом stdout/stderr в файлы.
$work = Join-Path $env:TEMP ("gost_smoke_" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $work | Out-Null

function Run-Gost([string[]]$gostArgs) {
    $script:N++
    $outF = Join-Path $work ("stdout_" + $script:N + ".txt")
    $errF = Join-Path $work ("stderr_" + $script:N + ".txt")
    $quoted = @()
    foreach ($a in $gostArgs) {
        if ($a -match '\s') { $quoted += ('"' + $a + '"') } else { $quoted += $a }
    }
    $p = Start-Process -FilePath $Exe -ArgumentList $quoted -Wait -PassThru -NoNewWindow `
        -RedirectStandardOutput $outF -RedirectStandardError $errF
    $out = ""
    if (Test-Path -LiteralPath $outF) { $out = [System.IO.File]::ReadAllText($outF, [System.Text.Encoding]::UTF8) }
    $err = ""
    if (Test-Path -LiteralPath $errF) { $err = [System.IO.File]::ReadAllText($errF, [System.Text.Encoding]::UTF8) }
    return @{ Exit = $p.ExitCode; Out = $out; Err = $err }
}

function Get-ZipText([string]$zip, [string]$entryName) {
    $z = [System.IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $e = $z.GetEntry($entryName)
        if ($null -eq $e) { return $null }
        $sr = New-Object System.IO.StreamReader($e.Open(), [System.Text.Encoding]::UTF8)
        try { return $sr.ReadToEnd() } finally { $sr.Dispose() }
    } finally { $z.Dispose() }
}
function Test-ZipEntry([string]$zip, [string]$entryName) {
    $z = [System.IO.Compression.ZipFile]::OpenRead($zip)
    try { return ($null -ne $z.GetEntry($entryName)) } finally { $z.Dispose() }
}

# Бэкап настроек для проверок с изменением и откатом.
$settingsF = Join-Path $root "gost-settings.json"
$profilesF = Join-Path $root "gost-profiles.json"
# Чистый чекаут (CI): личных настроек нет — сеим из примера.
if (-not (Test-Path -LiteralPath $settingsF)) {
    Copy-Item -LiteralPath (Join-Path $root "gost-settings.example.json") -Destination $settingsF -Force
}
if (-not (Test-Path -LiteralPath $profilesF)) {
    Copy-Item -LiteralPath (Join-Path $root "gost-profiles.example.json") -Destination $profilesF -Force
}
$bakS = Join-Path $work "settings.bak.json"
$bakP = Join-Path $work "profiles.bak.json"
Copy-Item -LiteralPath $settingsF -Destination $bakS -Force
if (Test-Path -LiteralPath $profilesF) { Copy-Item -LiteralPath $profilesF -Destination $bakP -Force }
function Restore-Settings {
    Copy-Item -LiteralPath $bakS -Destination $settingsF -Force
    if (Test-Path -LiteralPath $bakP) { Copy-Item -LiteralPath $bakP -Destination $profilesF -Force }
}

$cfg = [System.IO.File]::ReadAllText($settingsF, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
$wt = [string]$cfg.titlepage.work_title
$grp = [string]$cfg.titlepage.group
$md = Join-Path $root "test_report.md"

try {
    Write-Host "[1] version"
    $r = Run-Gost @('version')
    Check "version: код 0" ($r.Exit -eq 0) $r.Err
    Check "version: вывод" ($r.Out -match 'GOST\s+\d+\.\d+') $r.Out

    Write-Host "[2] doctor --json"
    $r = Run-Gost @('doctor','--json')
    Check "doctor: код 0" ($r.Exit -eq 0) ("код=" + $r.Exit + " " + $r.Err)
    try {
        $d = $r.Out | ConvertFrom-Json
        Check "doctor: ok=true" ($d.ok -eq $true) ""
        $bad = @($d.checks | Where-Object { $_.status -eq 'fail' })
        Check "doctor: нет FAIL" ($bad.Count -eq 0) (($bad | ForEach-Object { $_.name }) -join '; ')
    } catch { Bad "doctor: разбор JSON" $_.Exception.Message }

    Write-Host "[3] build с титульником (--no-pdf --out --json --result)"
    $tmpOut = Join-Path $work "out"
    $resF = Join-Path $work "result.json"
    $r = Run-Gost @('build','--input',$md,'--no-pdf','--out',$tmpOut,'--json','--result',$resF)
    Check "build: код 0" ($r.Exit -eq 0) ("код=" + $r.Exit + " " + $r.Err + " " + $r.Out)
    Check "build: --result записан" (Test-Path -LiteralPath $resF) "нет файла $resF"
    $j = $null
    try { $j = [System.IO.File]::ReadAllText($resF, [System.Text.Encoding]::UTF8) | ConvertFrom-Json } catch { }
    Check "build: JSON валиден" ($null -ne $j) "не парсится"
    if ($null -ne $j) {
        Check "build: ok=true" ($j.ok -eq $true) ""
        $docx = [string]$j.docx
        Check "build: DOCX существует" ((Test-Path -LiteralPath $docx) -and (Test-Path -LiteralPath (Join-Path $tmpOut ([System.IO.Path]::GetFileName($docx))))) $docx
        Check "титульник: эмблема в DOCX" (Test-ZipEntry $docx 'word/media/gost_emblem.png') "нет word/media/gost_emblem.png"
        $docXml = Get-ZipText $docx 'word/document.xml'
        Check "титульник: работа в тексте" ($docXml.Contains($wt)) "нет «$wt»"
        Check "титульник: группа в тексте" ($docXml.Contains($grp)) "нет «$grp»"
    }

    Write-Host "[4] build с --no-titlepage"
    $tmpOut2 = Join-Path $work "out2"
    $r = Run-Gost @('build','--input',$md,'--no-pdf','--no-titlepage','--out',$tmpOut2,'--json')
    Check "build2: код 0" ($r.Exit -eq 0) ("код=" + $r.Exit + " " + $r.Err)
    $j2 = $null
    try { $j2 = $r.Out | ConvertFrom-Json } catch { }
    if ($null -ne $j2) {
        $docx2 = [string]$j2.docx
        Check "титульник2: эмблемы нет" (-not (Test-ZipEntry $docx2 'word/media/gost_emblem.png')) "эмблема всё-таки есть"
        $docXml2 = Get-ZipText $docx2 'word/document.xml'
        if (-not [string]::IsNullOrWhiteSpace($wt)) {
            Check "титульник2: текста титульника нет" (-not $docXml2.Contains($wt)) "титульник вставлен"
        }
    } else { Bad "build2: разбор JSON" "" }

    Write-Host "[5] settings set/show (с откатом)"
    $r = Run-Gost @('settings','set','toc_title','SMOKE-ТОЛК')
    Check "set: код 0" ($r.Exit -eq 0) $r.Err
    $r = Run-Gost @('settings','show','--json')
    $s = $null
    try { $s = $r.Out | ConvertFrom-Json } catch { }
    Check "set: значение видно" ($null -ne $s -and $s.toc_title -eq 'SMOKE-ТОЛК') $(if ($s) { [string]$s.toc_title } else { "нет вывода" })

    Write-Host "[6] profiles/use/delete (с откатом)"
    $r = Run-Gost @('settings','profiles','--json')
    $pr = $null
    try { $pr = $r.Out | ConvertFrom-Json } catch { }
    $first = ""
    if ($null -ne $pr -and $pr.profiles.Count -gt 0) { $first = [string]$pr.profiles[0] }
    Check "profiles: список непустой" ($first.Length -gt 0) "профилей нет"
    if ($first.Length -gt 0) {
        $r = Run-Gost @('settings','use',$first)
        Check "use: код 0" ($r.Exit -eq 0) $r.Err
        $r = Run-Gost @('settings','delete',$first)
        Check "delete: код 0" ($r.Exit -eq 0) $r.Err
    }
    Restore-Settings
    $r = Run-Gost @('settings','show','--json')
    $s2 = $null
    try { $s2 = $r.Out | ConvertFrom-Json } catch { }
    Check "откат: toc_title восстановлен" ($null -ne $s2 -and $s2.toc_title -eq $cfg.toc_title) $(if ($s2) { [string]$s2.toc_title } else { "нет вывода" })

    Write-Host "[7] check (линтер)"
    $r = Run-Gost @('check',$md,'--json')
    $c = $null
    try { $c = $r.Out | ConvertFrom-Json } catch { }
    Check "check: чистый файл OK" ($null -ne $c -and $c.ok -eq $true) $(if ($c) { ($c.errors -join '; ') } else { "нет вывода" })
    $badMd = Join-Path $work "bad.md"
    $badText = @'
# 1. ТЕСТ

Цена $5 и одиночный $ без пары.

```python
код без закрывающей строки
'@
    [System.IO.File]::WriteAllText($badMd, $badText, (New-Object System.Text.UTF8Encoding($false)))
    $r = Run-Gost @('check',$badMd,'--json')
    $c2 = $null
    try { $c2 = $r.Out | ConvertFrom-Json } catch { }
    Check "check: битый файл не OK" ($null -ne $c2 -and $c2.ok -eq $false) ""
    Check "check: проблемы найдены" ($null -ne $c2 -and ($c2.errors.Count -ge 1 -or $c2.warnings.Count -ge 1)) ""

    Write-Host "[8] build --profile (настройки не трогает)"
    $before = (Get-FileHash -LiteralPath $settingsF -Algorithm SHA256).Hash
    $r = Run-Gost @('build','--input',$md,'--no-pdf','--no-titlepage','--profile',$first,'--json')
    Check "profile: код 0" ($r.Exit -eq 0) ("код=" + $r.Exit + " " + $r.Err + " " + $r.Out)
    $after = (Get-FileHash -LiteralPath $settingsF -Algorithm SHA256).Hash
    Check "profile: gost-settings.json не изменён" ($before -eq $after) ""
    $r = Run-Gost @('build','--input',$md,'--no-pdf','--profile','НЕТ-ТАКОГО-ПРОФИЛЯ')
    Check "profile: неизвестный профиль → код 2" ($r.Exit -eq 2) ("код=" + $r.Exit)
}
finally {
    Restore-Settings
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:Failed -gt 0) {
    Write-Host ("ИТОГ: ПРОВАЛ — проверок с ошибкой: " + $script:Failed) -ForegroundColor Red
    exit 1
}
Write-Host "ИТОГ: все проверки пройдены" -ForegroundColor Green
exit 0