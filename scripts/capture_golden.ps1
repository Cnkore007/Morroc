param(
    [string]$ManifestPath = (Join-Path $PSScriptRoot "..\golden\shots.manifest.json"),
    [string]$OutRoot = (Join-Path $PSScriptRoot "..\golden\windows"),
    [string]$Resolution = "1280x720",
    [string]$ProcessName = "ro3",
    [string]$ShotId = ""
)

$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class WinCapture {
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int X; public int Y; }
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr hWnd, ref POINT lpPoint);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
}
"@

$Manifest = Get-Content $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$OutDir = Join-Path $OutRoot $Resolution
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$Shots = if ($ShotId) {
    $Manifest.shots | Where-Object { $_.id -eq $ShotId }
} else {
    $Manifest.shots
}
if (-not $Shots) {
    throw "No matching shot id found for '$ShotId'"
}

function Save-ClientShot([string]$Id, [string]$Category, [string]$Scene, [string]$Label) {
    $proc = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    if (-not $proc) {
        throw "Game process '$ProcessName' with visible window not found."
    }
    $hwnd = $proc.MainWindowHandle
    [WinCapture]::SetForegroundWindow($hwnd) | Out-Null
    Start-Sleep -Milliseconds 150

    $rect = New-Object WinCapture+RECT
    [WinCapture]::GetClientRect($hwnd, [ref]$rect) | Out-Null
    $pt = New-Object WinCapture+POINT
    [WinCapture]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
    $w = $rect.Right - $rect.Left
    $h = $rect.Bottom - $rect.Top
    if ($w -le 0 -or $h -le 0) {
        throw "Invalid client rect ${w}x${h}"
    }

    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    $gfx.CopyFromScreen($pt.X, $pt.Y, 0, 0, $bmp.Size)
    $pngPath = Join-Path $OutDir "$Id.png"
    $bmp.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $gfx.Dispose()
    $bmp.Dispose()

    $hash = (Get-FileHash -Path $pngPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $gpu = (Get-CimInstance Win32_VideoController | Select-Object -First 1 -ExpandProperty Name)
    $meta = @{
        id = $Id
        category = $Category
        scene = $Scene
        label = $Label
        resolution = $Resolution
        actual_size = "${w}x${h}"
        sha256 = $hash
        gpu = $gpu
        renderer = "D3D11"
        captured_at = (Get-Date).ToString("o")
    } | ConvertTo-Json -Depth 4
    Set-Content -Path (Join-Path $OutDir "$Id.meta.json") -Value $meta -Encoding UTF8
    Write-Host "captured $Id (${w}x${h}) -> $pngPath"
}

Write-Host "Windows Golden Reference Capture ($Resolution, $($Shots.Count) shots)"
Write-Host "Position the client at each requested viewpoint and press ENTER to capture (type 's' to skip, 'q' to quit)."
foreach ($s in $Shots) {
    $ans = Read-Host "[$($s.id)] $($s.scene) - $($s.label)"
    if ($ans -eq "q") { break }
    if ($ans -eq "s") { continue }
    Save-ClientShot -Id $s.id -Category $s.category -Scene $s.scene -Label $s.label
}
Write-Host "GOLDEN_CAPTURE_DONE out=$OutDir"
