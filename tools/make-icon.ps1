# Draws assets\app.ico: a phone with a terminal prompt. Original artwork, no third-party logos.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$assets = Join-Path (Split-Path $PSScriptRoot) 'assets'
New-Item -ItemType Directory -Force $assets | Out-Null

function New-RoundedRect([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

$navy = [Drawing.Color]::FromArgb(24, 40, 72)
$mint = [Drawing.Color]::FromArgb(94, 234, 190)
$sizes = 16, 20, 24, 32, 40, 48, 64, 96, 128, 256
$images = foreach ($size in $sizes) {
    $bmp = New-Object Drawing.Bitmap $size, $size
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.PixelOffsetMode = 'HighQuality'
    $g.ScaleTransform($size / 256, $size / 256)
    $g.FillPath((New-Object Drawing.SolidBrush $navy), (New-RoundedRect 0 0 256 256 56))
    $g.FillPath((New-Object Drawing.SolidBrush $mint), (New-RoundedRect 66 24 124 208 26))
    $g.FillPath((New-Object Drawing.SolidBrush $navy), (New-RoundedRect 80 42 96 172 12))
    $pen = New-Object Drawing.Pen $mint, 17
    $pen.StartCap = $pen.EndCap = 'Round'
    $pen.LineJoin = 'Round'
    $g.DrawLines($pen, [Drawing.Point[]]@('98,98', '122,122', '98,146'))
    $g.DrawLine($pen, 132, 152, 158, 152)
    $g.Dispose()
    $ms = New-Object IO.MemoryStream
    $bmp.Save($ms, [Drawing.Imaging.ImageFormat]::Png)
    if ($size -eq 128) { [IO.File]::WriteAllBytes((Join-Path $assets 'icon.png'), $ms.ToArray()) }
    $bmp.Dispose()
    , $ms.ToArray()
}

$out = New-Object IO.MemoryStream
$w = New-Object IO.BinaryWriter $out
$w.Write([int16]0); $w.Write([int16]1); $w.Write([int16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $b = [byte]($sizes[$i] % 256)
    $w.Write($b); $w.Write($b); $w.Write([int16]0); $w.Write([int16]1); $w.Write([int16]32)
    $w.Write([int]$images[$i].Length); $w.Write([int]$offset)
    $offset += $images[$i].Length
}
foreach ($image in $images) { $w.Write([byte[]]$image) }
$w.Flush()
[IO.File]::WriteAllBytes((Join-Path $assets 'app.ico'), $out.ToArray())
'Created assets\app.ico and assets\icon.png'
