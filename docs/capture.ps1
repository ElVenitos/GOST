# capture.ps1 — скриншот окна GOST через PrintWindow (не зависит от позиции/монитора)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Win32 {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public struct RECT { public int L, T, R, B; }
}
"@
[Win32]::SetProcessDPIAware() | Out-Null
$p = Start-Process C:\GOST_EXE\GOST.exe -PassThru
Start-Sleep -Seconds 6
$h = $p.MainWindowHandle
if ($h -eq [IntPtr]::Zero) { throw "no window handle" }
$r = New-Object Win32+RECT
[Win32]::GetWindowRect($h, [ref]$r) | Out-Null
$w = $r.R - $r.L; $ht = $r.B - $r.T
$bmp = New-Object System.Drawing.Bitmap $w, $ht
$g = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
[Win32]::PrintWindow($h, $hdc, 2) | Out-Null
$g.ReleaseHdc($hdc)
$g.Dispose()
$bmp.Save("C:\GOST_EXE\docs\screenshot.png")
$bmp.Dispose()
Stop-Process -Id $p.Id -Force
Write-Host ("saved " + $w + "x" + $ht)