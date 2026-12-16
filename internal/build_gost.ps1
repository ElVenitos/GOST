param(
    [switch]$FromClipboard,
    [string]$InputFile = "",
    [switch]$NoPdf,
    [switch]$NoTitlepage,
    [string]$ResultJson = "",
    [string]$SettingsFile = "",
    [string]$Style = "gost"
)

$ErrorActionPreference = "Continue"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$dir      = Split-Path -Parent $PSScriptRoot
$internal = Join-Path $dir "internal"
$outDir   = Join-Path $dir "result_docx"
$pdfDir   = Join-Path $dir "result_pdf"
$logFile  = Join-Path $internal "last_run.log"

# Force UTF-8 console I/O so Cyrillic never breaks (PS 5.1 console defaults to cp866/cp1251).
try {
    [Console]::InputEncoding = [System.Text.Encoding]::UTF8
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [System.Text.Encoding]::UTF8
} catch { }

# Write text to last_run.log as explicit UTF-8 WITHOUT BOM.
# (PS 5.1 "Out-File -Encoding UTF8" prepends a BOM; this .NET writer does not.)
function Write-RunLog {
    param($Text)
    $enc = New-Object System.Text.UTF8Encoding($false)
    if ($null -eq $Text) { $Text = "" }
    $s = $Text | Out-String
    [System.IO.File]::AppendAllText($logFile, $s, $enc)
}
function Init-RunLog {
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($logFile, ("=== GOST build " + (Get-Date -Format "yyyy-MM-dd HH:mm:ss") + " ===" + [Environment]::NewLine), $enc)
}
Init-RunLog

# Machine-readable result contract (used by GOST.exe --json and the GUI):
# {"ok":bool,"docx":path,"pdf":path,"pdf_requested":bool,"warnings":[...],"log":path}
$script:WarnList = New-Object System.Collections.Generic.List[string]
function Warn {
    param([string]$m)
    $script:WarnList.Add($m)
    Write-Host $m -ForegroundColor Yellow
}
function Write-ResultJson {
    param([bool]$Ok, [string]$Docx, [string]$Pdf)
    if ([string]::IsNullOrWhiteSpace($ResultJson)) { return }
    $warns = @()
    if ($script:WarnList.Count -gt 0) { $warns = $script:WarnList.ToArray() }
    $obj = [ordered]@{
        ok            = $Ok
        docx          = $Docx
        pdf           = $Pdf
        pdf_requested = (-not $NoPdf)
        warnings      = $warns
        log           = $logFile
    }
    $json = $obj | ConvertTo-Json -Depth 4
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($ResultJson, $json, $enc)
}

$luaFilter = Join-Path $internal "gost-clean.lua"
# Style: "gost" (default, classic GOST reference doc) or "alt" (alternative layout).
# NOTE: the local variable must NOT be named $style — PowerShell is case-insensitive
# and it would overwrite the $Style parameter itself.
$styleName = "gost"
if (-not [string]::IsNullOrWhiteSpace($Style) -and $Style.Trim().ToLowerInvariant() -eq "alt") { $styleName = "alt" }
$refDoc    = if ($styleName -eq "alt") { Join-Path $internal "gost-template-alt.docx" } else { Join-Path $internal "gost-template.docx" }
$tmpl      = Join-Path $internal "gost.openxml"
# Lets gost-clean.lua (and anything else) know which style is being built.
$env:GOST_STYLE = $styleName

# Build-time Russian strings live in gost-settings.json (UTF-8) so this .ps1 stays
# pure ASCII and PowerShell 5.1 can never misread it (it reads BOM-less .ps1 as ANSI/cp1251).
# -SettingsFile lets GOST.exe build --profile pass a merged temp copy without
# touching the on-disk gost-settings.json.
$settingsPath = Join-Path $dir "gost-settings.json"
if (-not [string]::IsNullOrWhiteSpace($SettingsFile) -and (Test-Path -LiteralPath $SettingsFile)) {
    $settingsPath = $SettingsFile
}
# Fresh install / CI: no personal gost-settings.json yet — seed it from the
# generic example so the build has toc_title and titlepage defaults.
if (-not (Test-Path -LiteralPath $settingsPath)) {
    $exampleSettings = Join-Path $dir "gost-settings.example.json"
    if (Test-Path -LiteralPath $exampleSettings) {
        Copy-Item -LiteralPath $exampleSettings -Destination $settingsPath -Force
        Write-RunLog "[settings] created from gost-settings.example.json"
    }
}
$tocTitle = ""
if (Test-Path -LiteralPath $settingsPath) {
    try {
        $cfgText = [System.IO.File]::ReadAllText($settingsPath, [System.Text.Encoding]::UTF8)
        $cfg = $cfgText | ConvertFrom-Json
        if ($cfg.PSObject.Properties['toc_title']) { $tocTitle = [string]$cfg.toc_title }
    } catch {
        $msg = "ERROR: cannot parse gost-settings.json: " + $_.Exception.Message
        Write-RunLog $msg
        Write-Host $msg -ForegroundColor Red
        Write-ResultJson $false "" ""
        exit 1
    }
}
if ([string]::IsNullOrWhiteSpace($tocTitle)) {
    $msg = 'ERROR: toc_title is missing or empty in gost-settings.json. Add a top-level "toc_title" key (the table-of-contents heading) and retry.'
    Write-RunLog $msg
    Write-Host $msg -ForegroundColor Red
    Write-ResultJson $false "" ""
    exit 1
}

# Resolve pandoc: bundled copy first (portability), then PATH, then standard
# install locations.
$pandocExe = $null
$bundledPandoc = Join-Path $internal "bin\pandoc.exe"
if (Test-Path -LiteralPath $bundledPandoc) {
    $pandocExe = $bundledPandoc
} else {
    $pandocCmd = Get-Command pandoc -ErrorAction SilentlyContinue
    if ($pandocCmd) {
        $pandocExe = $pandocCmd.Source
    } else {
        $pandocCandidates = @()
        if ($env:LOCALAPPDATA) { $pandocCandidates += (Join-Path $env:LOCALAPPDATA "Pandoc\pandoc.exe") }
        if ($env:ProgramFiles) { $pandocCandidates += (Join-Path $env:ProgramFiles "Pandoc\pandoc.exe") }
        foreach ($cand in $pandocCandidates) {
            if (Test-Path -LiteralPath $cand) { $pandocExe = $cand; break }
        }
    }
}
if (-not $pandocExe) {
    $msg = "ERROR: pandoc not found. Expected a bundled copy at internal\bin\pandoc.exe, or pandoc in PATH, or %LOCALAPPDATA%\Pandoc\pandoc.exe, or %ProgramFiles%\Pandoc\pandoc.exe. Install pandoc from https://pandoc.org and retry."
    Write-RunLog $msg
    Write-Host $msg -ForegroundColor Red
    Write-ResultJson $false "" ""
    exit 1
}
Write-Host "Using pandoc: $pandocExe"

function Clean-MarkdownText {
    param([string]$text)
    if ([string]::IsNullOrWhiteSpace($text)) { return "" }

    $text = $text -replace "`r`n", "`n" -replace "`r", "`n"

    # Strip a leading YAML front matter block (--- ... --- or --- ... ...).
    $text = $text -replace '(?s)^\s*---\s*\n.*?\n(?:---|\.\.\.)\s*\n', ''

    $trimmed = $text.Trim()
    if ($trimmed -match '^```(?:markdown|md)\s*\n([\s\S]*?)\n```$') {
        $text = $Matches[1]
    }

    $lines = $text -split "`n"
    $outLines = New-Object System.Collections.Generic.List[string]
    $inFence = $false

    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line -match '^\s*(```|~~~)') {
            $inFence = -not $inFence
            $outLines.Add($line)
            continue
        }
        if (-not $inFence -and $line -match '^\s*([-*_])(\s*\1){2,}\s*$') {
            continue
        }
        $outLines.Add($line)
    }

    return ($outLines -join "`r`n")
}

$src = $null
try {
    if ($FromClipboard) {
        $raw = Get-Clipboard -Raw -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($raw)) {
            Warn "Clipboard is empty!"
            Write-ResultJson $false "" ""
            exit 1
        }
        $cleaned = Clean-MarkdownText $raw
        $src = Join-Path $env:TEMP ("ai_report_" + [Guid]::NewGuid().ToString("N") + ".md")
        [System.IO.File]::WriteAllText($src, $cleaned, [System.Text.UTF8Encoding]::new($false))
        $resourcePath = $internal
    }
    else {
        $srcOrig = if ([string]::IsNullOrWhiteSpace($InputFile)) {
            Join-Path $internal "input.md"
        } else {
            if (-not (Test-Path -LiteralPath $InputFile)) {
                Write-Host "File not found: $InputFile" -ForegroundColor Red
                Write-ResultJson $false "" ""
                exit 1
            }
            (Resolve-Path -LiteralPath $InputFile -ErrorAction Stop).Path
        }

        if (-not (Test-Path -LiteralPath $srcOrig)) {
            Write-Host "File not found: $srcOrig" -ForegroundColor Red
            Write-ResultJson $false "" ""
            exit 1
        }

        $srcFolder = Split-Path $srcOrig -Parent
        $raw = [System.IO.File]::ReadAllText($srcOrig, [System.Text.Encoding]::UTF8)
        $cleaned = Clean-MarkdownText $raw

        $src = Join-Path $env:TEMP ("gost_src_" + [Guid]::NewGuid().ToString("N") + ".md")
        [System.IO.File]::WriteAllText($src, $cleaned, [System.Text.UTF8Encoding]::new($false))
        $resourcePath = "$srcFolder;$internal"
    }

    if (-not (Test-Path -LiteralPath $outDir)) {
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
    }
    $out = Join-Path $outDir ("otchet_" + (Get-Date -Format "yyyy-MM-dd_HH-mm-ss") + ".docx")

    $pandocArgs = @(
        $src,
        "-f", "markdown+lists_without_preceding_blankline+tex_math_single_backslash",
        "-o", $out,
        "--reference-doc", $refDoc,
        "--template", $tmpl,
        "--syntax-highlighting=none",
        "--toc",
        "--toc-depth=3",
        "-M", "toc-title=$tocTitle",
        "--resource-path", $resourcePath
    )

    if (Test-Path -LiteralPath $luaFilter) {
        $pandocArgs += @("--lua-filter", $luaFilter)
    }

    Write-RunLog "[style] $styleName"
    Write-RunLog "[pandoc] $pandocExe"
    $pandocOut = & $pandocExe @pandocArgs 2>&1
    $code = $LASTEXITCODE

    if ($pandocOut) {
        Write-RunLog $pandocOut
        $pandocOut | ForEach-Object {
            $line = $_.ToString()
            Write-Host $line
            if ($line -match '^\[WARNING\]') { $script:WarnList.Add($line) }
        }
    } else {
        Write-RunLog "OK: $out"
    }

    Remove-Item -LiteralPath $src -Force -ErrorAction SilentlyContinue

    if ($code -ne 0 -or -not (Test-Path -LiteralPath $out)) {
        Write-Host "Pandoc error (exit code $code). See $logFile" -ForegroundColor Red
        Write-ResultJson $false "" ""
        exit 1
    }

    # Alt style: per-table post-processing (cantSplit rows, repeating header,
    # zebra striping, vertical centering). GOST style output is left untouched.
    if ($styleName -eq "alt") {
        $altScript = Join-Path $internal "alt-post.py"
        $pyExe2 = $null
        $bundledPy2 = Join-Path $internal "python\python.exe"
        if (Test-Path -LiteralPath $bundledPy2) {
            $pyExe2 = $bundledPy2
        } else {
            foreach ($c in @(Get-Command python -All -ErrorAction SilentlyContinue)) {
                if ($c.Source -notlike '*\WindowsApps\python.exe') { $pyExe2 = $c.Source; break }
            }
        }
        if ($pyExe2 -and (Test-Path -LiteralPath $altScript)) {
            $env:PYTHONUTF8 = "1"
            $env:PYTHONIOENCODING = "utf-8"
            $altOut = & $pyExe2 $altScript $out 2>&1
            if ($altOut) { Write-RunLog $altOut }
            if ($LASTEXITCODE -ne 0) { Warn "alt table post-processing failed (exit $LASTEXITCODE)" }
        } else {
            Warn "alt-post.py or python not found; alt table extras skipped."
        }
    }

    # Title page (inserted into the finished DOCX when enabled in gost-settings.json).
    $tpScript = Join-Path $internal "add_titlepage.py"
    if ($NoTitlepage) {
        Write-RunLog "[titlepage] skipped (-NoTitlepage)"
    }
    elseif ((Test-Path -LiteralPath $settingsPath) -and (Test-Path -LiteralPath $tpScript)) {
        Write-RunLog "[titlepage]"
        # Resolve python: bundled embeddable copy first (portability), then PATH,
        # skipping the Microsoft Store stub (*\WindowsApps\python.exe) which is
        # not a real interpreter.
        $pyExe = $null
        $bundledPy = Join-Path $internal "python\python.exe"
        if (Test-Path -LiteralPath $bundledPy) {
            $pyExe = $bundledPy
        } else {
            foreach ($c in @(Get-Command python -All -ErrorAction SilentlyContinue)) {
                if ($c.Source -notlike '*\WindowsApps\python.exe') { $pyExe = $c.Source; break }
            }
        }
        if (-not $pyExe) {
            Warn "python not found (expected internal\python\python.exe or a real python.exe in PATH); titlepage step skipped."
        } else {
            Write-Host "Using python: $pyExe"
            # Process-local UTF-8 env so add_titlepage.py never depends on system settings.
            $env:PYTHONUTF8 = "1"
            $env:PYTHONIOENCODING = "utf-8"
            $tpOut = & $pyExe $tpScript $out $settingsPath 2>&1
            $tpCode = $LASTEXITCODE
            if ($tpOut) {
                Write-RunLog $tpOut
                $tpOut | ForEach-Object { Write-Host $_.ToString() }
            }
            if ($tpCode -ne 0) {
                Warn "titlepage insertion failed (exit $tpCode)"
            }
        }
    }

    # Clear the TOC field's "dirty" flag (w:dirty="true") BEFORE calling Word COM:
    # otherwise Word shows the modal question "Update fields in this document?"
    # and the COM instance never closes it, so the export would hang forever.
    # The original XML is kept in $origXml so the flag can be put back below if
    # the Word COM step fails (e.g. no MS Word on this machine) or PDF is skipped.
    $origXml = $null
    $cleanXml = $null
    $zip = [System.IO.Compression.ZipFile]::Open($out, [System.IO.Compression.ZipArchiveMode]::Update)
    try {
        $entry = $zip.GetEntry('word/document.xml')
        $sr = New-Object System.IO.StreamReader($entry.Open())
        try { $origXml = $sr.ReadToEnd() } finally { $sr.Dispose() }
        if ($origXml.Contains('w:dirty="true"')) {
            $cleanXml = $origXml -replace '\s+w:dirty="true"', ''
            $ws = $entry.Open()
            $ws.SetLength(0)
            $sw = New-Object System.IO.StreamWriter($ws, (New-Object System.Text.UTF8Encoding($false)))
            try { $sw.Write($cleanXml); $sw.Flush() } finally { $sw.Dispose() }
        } else {
            $cleanXml = $origXml
        }
    } finally { $zip.Dispose() }

    # Word COM (separate process with timeout): update fields (fills the TABLE OF
    # CONTENTS), re-save the docx and export PDF. Separate process because during the
    # build (after pandoc/python) Word COM calls sometimes hang forever.
    $pdf = ""
    $wordOk = $false
    Write-RunLog "[word/pdf]"
    if ($NoPdf) {
        Write-Host "PDF export skipped (-NoPdf)."
    }
    else {
        if (-not (Test-Path -LiteralPath $pdfDir)) {
            New-Item -ItemType Directory -Path $pdfDir -Force -ErrorAction Stop | Out-Null
        }
        $pdf = Join-Path $pdfDir ([System.IO.Path]::GetFileNameWithoutExtension($out) + ".pdf")

        $ppScript = Join-Path $internal "export_word_pdf.ps1"
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "powershell"
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$ppScript`" -Docx `"$out`" -Pdf `"$pdf`""
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardOutput = $true
        $pp = [System.Diagnostics.Process]::Start($psi)
        try {
            $errTask = $pp.StandardError.ReadToEndAsync()
            $outTask = $pp.StandardOutput.ReadToEndAsync()
            if (-not $pp.WaitForExit(120000)) {
                try { $pp.Kill() } catch { }
                if (Test-Path -LiteralPath $pdf) { try { Remove-Item -LiteralPath $pdf -Force -ErrorAction SilentlyContinue } catch { } }
                Warn "PDF export timed out (Word did not finish); DOCX is ready, PDF missing"
            }
            else {
                $pp.WaitForExit()
                $errTxt = $errTask.GetAwaiter().GetResult()
                $outTxt = $outTask.GetAwaiter().GetResult()
                if ($pp.ExitCode -eq 0 -and (Test-Path -LiteralPath $pdf)) {
                    $wordOk = $true
                }
                else {
                    if (-not [string]::IsNullOrWhiteSpace($errTxt)) { Write-RunLog $errTxt }
                    if (-not [string]::IsNullOrWhiteSpace($outTxt)) { Write-RunLog $outTxt }
                    if (Test-Path -LiteralPath $pdf) { try { Remove-Item -LiteralPath $pdf -Force -ErrorAction SilentlyContinue } catch { } }
                    Warn "PDF export failed (MS Word not installed or COM error); DOCX is ready, PDF missing"
                }
            }
        } finally {
            $pp.Dispose()
        }
    }

    if (-not $wordOk) {
        # Word did not run (not installed, COM error, timeout, or -NoPdf): put the
        # original w:dirty="true" flag back into word/document.xml, so that when the
        # user opens the DOCX manually Word itself offers to update the table of
        # contents instead of showing a stale TOC.
        # Guard: only restore $origXml if Word did NOT already re-save $out (otherwise
        # overwriting word/document.xml with pre-Word XML mismatches rIds and corrupts the DOCX).
        if ($origXml -and $origXml.Contains('w:dirty="true"')) {
            $zip = [System.IO.Compression.ZipFile]::Open($out, [System.IO.Compression.ZipArchiveMode]::Update)
            try {
                $entry = $zip.GetEntry('word/document.xml')
                $curXml = $null
                $sr = New-Object System.IO.StreamReader($entry.Open())
                try { $curXml = $sr.ReadToEnd() } finally { $sr.Dispose() }
                if ($curXml -eq $cleanXml) {
                    $ws = $entry.Open()
                    $ws.SetLength(0)
                    $sw = New-Object System.IO.StreamWriter($ws, (New-Object System.Text.UTF8Encoding($false)))
                    try { $sw.Write($origXml); $sw.Flush() } finally { $sw.Dispose() }
                }
            } finally { $zip.Dispose() }
        }
        if (-not $NoPdf) {
            Write-Host "NOTE: DOCX is ready, but without MS Word there is no PDF. The TOC field is marked dirty again: when you open the DOCX in Word it will ask to update fields - answer Yes (or press Ctrl+A then F9 manually)." -ForegroundColor Yellow
        }
    }

    Write-Host "Done: $out" -ForegroundColor Green
    if ($pdf -and (Test-Path -LiteralPath $pdf)) {
        Write-Host "Done: $pdf" -ForegroundColor Green
    }
    Write-ResultJson $true $out $pdf
}
catch {
    Write-RunLog ($_ | Out-String)
    Write-Host ("ERROR: " + $_.Exception.Message) -ForegroundColor Red
    Write-ResultJson $false "" ""
    exit 1
}
finally {
    if ($src -and (Test-Path -LiteralPath $src)) {
        Remove-Item -LiteralPath $src -Force -ErrorAction SilentlyContinue
    }
}