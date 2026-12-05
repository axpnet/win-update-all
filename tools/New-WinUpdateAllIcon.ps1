# Renders the WinUpdateAll icon with System.Drawing and writes:
#   WinUpdateAll\WinUpdateAll.ico   (16, 20, 24, 32, 40, 48, 64, 128, 256 px)
#   assets\logo-256.png             (PowerShell Gallery icon, social use)
# The geometry matches assets\logo.svg (256 x 256 design grid). Run it with
# Windows PowerShell 5.1 or PowerShell 7 on Windows after changing the design.

[CmdletBinding()]
param(
    [string]$Root
)
if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function Get-IconBitmap {
    param([int]$Size)

    $bmp = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.ScaleTransform($Size / 256.0, $Size / 256.0)

        # Rounded square, vertical gradient.
        $rect = New-Object System.Drawing.RectangleF(8, 8, 240, 240)
        $r = 52.0
        $bg = New-Object System.Drawing.Drawing2D.GraphicsPath
        $bg.AddArc($rect.X, $rect.Y, 2 * $r, 2 * $r, 180, 90)
        $bg.AddArc($rect.Right - 2 * $r, $rect.Y, 2 * $r, 2 * $r, 270, 90)
        $bg.AddArc($rect.Right - 2 * $r, $rect.Bottom - 2 * $r, 2 * $r, 2 * $r, 0, 90)
        $bg.AddArc($rect.X, $rect.Bottom - 2 * $r, 2 * $r, 2 * $r, 90, 90)
        $bg.CloseFigure()
        $top    = [System.Drawing.ColorTranslator]::FromHtml('#3B8CF0')
        $bottom = [System.Drawing.ColorTranslator]::FromHtml('#1A56C4')
        $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
            (New-Object System.Drawing.PointF(0, 8)), (New-Object System.Drawing.PointF(0, 248)), $top, $bottom)
        $g.FillPath($brush, $bg)

        $white = [System.Drawing.Color]::White

        # Update ring: 300 degrees clockwise from 330 to 270 (gap top right).
        $ring = New-Object System.Drawing.Pen($white, 22)
        $ring.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $ring.EndCap   = [System.Drawing.Drawing2D.LineCap]::Flat
        $g.DrawArc($ring, 56, 56, 144, 144, 330, 300)

        # Arrowhead at the end of the ring, pointing clockwise.
        $head = [System.Drawing.PointF[]]@(
            (New-Object System.Drawing.PointF(126, 26)),
            (New-Object System.Drawing.PointF(166, 56)),
            (New-Object System.Drawing.PointF(126, 86))
        )
        $g.FillPolygon((New-Object System.Drawing.SolidBrush($white)), $head)

        # Check mark.
        $check = New-Object System.Drawing.Pen($white, 18)
        $check.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $check.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round
        $check.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
        $pts = [System.Drawing.PointF[]]@(
            (New-Object System.Drawing.PointF(98, 130)),
            (New-Object System.Drawing.PointF(120, 152)),
            (New-Object System.Drawing.PointF(160, 108))
        )
        $g.DrawLines($check, $pts)
    }
    finally {
        $g.Dispose()
    }
    return $bmp
}

function ConvertTo-PngByteArray {
    param([System.Drawing.Bitmap]$Bitmap)
    $ms = New-Object System.IO.MemoryStream
    try {
        $Bitmap.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        return , $ms.ToArray()
    }
    finally {
        $ms.Dispose()
    }
}

$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$images = foreach ($s in $sizes) {
    $bmp = Get-IconBitmap -Size $s
    try { , (ConvertTo-PngByteArray -Bitmap $bmp) } finally { $bmp.Dispose() }
}

# ICO container with PNG-compressed entries (supported since Windows Vista).
$ico = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter($ico)
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $dim = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }
    $w.Write([byte]$dim); $w.Write([byte]$dim)
    $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$images[$i].Length); $w.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($img in $images) { $w.Write($img) }
$w.Flush()

$icoPath = Join-Path $Root 'WinUpdateAll\WinUpdateAll.ico'
$pngPath = Join-Path $Root 'assets\logo-256.png'
[IO.File]::WriteAllBytes($icoPath, $ico.ToArray())
[IO.File]::WriteAllBytes($pngPath, $images[-1])
$w.Dispose()

Write-Output "Written $icoPath"
Write-Output "Written $pngPath"
