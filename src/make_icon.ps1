# make_icon.ps1 — генерирует src\app.ico из internal\emblem.png (многомерный ICO с PNG-данными).
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$src = Join-Path (Split-Path -Parent $PSScriptRoot) "internal\emblem.png"
$out = Join-Path $PSScriptRoot "app.ico"
$orig = [System.Drawing.Bitmap]::FromFile($src)
$sizes = @(16, 24, 32, 48, 64, 128, 256)
$pngs = New-Object 'System.Collections.Generic.List[byte[]]'
foreach ($s in $sizes) {
    $bmp = New-Object System.Drawing.Bitmap($s, $s)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.DrawImage($orig, 0, 0, $s, $s)
    $g.Dispose()
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    $pngs.Add($ms.ToArray())
    $ms.Dispose()
}
$orig.Dispose()
$fs = [System.IO.File]::Create($out)
$bw = New-Object System.IO.BinaryWriter($fs)
$bw.Write([UInt16]0)                 # reserved
$bw.Write([UInt16]1)                 # type: icon
$bw.Write([UInt16]$pngs.Count)       # count
$offset = 6 + 16 * $pngs.Count
foreach ($s in $sizes) {
    $data = $pngs[$sizes.IndexOf($s)]
    $w = if ($s -ge 256) { 0 } else { $s }
    $bw.Write([Byte]$w)              # width
    $bw.Write([Byte]$w)              # height
    $bw.Write([Byte]0)               # color count
    $bw.Write([Byte]0)               # reserved
    $bw.Write([UInt16]1)             # planes
    $bw.Write([UInt16]32)            # bit count
    $bw.Write([UInt32]$data.Length)  # size
    $bw.Write([UInt32]$offset)       # offset
    $offset += $data.Length
}
foreach ($data in $pngs) { $bw.Write($data) }
$bw.Flush(); $bw.Close(); $fs.Close()
Write-Host ("ICO written: " + $out + " (" + (Get-Item $out).Length + " bytes, " + $pngs.Count + " sizes)")