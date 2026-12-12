# fetch-deps.ps1 — докачивает встроенные зависимости (pandoc, python), если их нет.
# Нужен только при сборке из исходников; в релиз-архиве всё уже лежит в папке.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$bin = Join-Path $root "internal\bin"
$py = Join-Path $root "internal\python"
$pandocExe = Join-Path $bin "pandoc.exe"
$pyExe = Join-Path $py "python.exe"

if (-not (Test-Path $pandocExe)) {
    $url = "https://github.com/jgm/pandoc/releases/download/3.14/pandoc-3.14-windows-x86_64.zip"
    $zip = Join-Path $env:TEMP "gost_pandoc.zip"
    $dir = Join-Path $env:TEMP "gost_pandoc_x"
    Write-Host "pandoc.exe not found — downloading pandoc 3.14..."
    if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
    Invoke-WebRequest $url -OutFile $zip -UseBasicParsing
    Expand-Archive $zip $dir -Force
    $exe = Get-ChildItem $dir -Recurse -Filter pandoc.exe | Select-Object -First 1
    if (-not $exe) { throw "pandoc.exe not found in archive" }
    if (-not (Test-Path $bin)) { New-Item -ItemType Directory -Path $bin | Out-Null }
    Copy-Item $exe.FullName $pandocExe -Force
    Remove-Item $zip, $dir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "pandoc OK"
} else { Write-Host "pandoc OK (already present)" }

if (-not (Test-Path $pyExe)) {
    $url = "https://www.python.org/ftp/python/3.12.10/python-3.12.10-embed-amd64.zip"
    $zip = Join-Path $env:TEMP "gost_python.zip"
    Write-Host "python not found — downloading python 3.12 embeddable..."
    Invoke-WebRequest $url -OutFile $zip -UseBasicParsing
    if (-not (Test-Path $py)) { New-Item -ItemType Directory -Path $py | Out-Null }
    Expand-Archive $zip $py -Force
    Remove-Item $zip -Force -ErrorAction SilentlyContinue
    Write-Host "python OK"
} else { Write-Host "python OK (already present)" }