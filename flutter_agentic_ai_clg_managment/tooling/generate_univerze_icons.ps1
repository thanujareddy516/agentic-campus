Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class UniverzeIconNative {
  [DllImport("user32.dll")]
  public static extern bool DestroyIcon(IntPtr handle);
}
'@

$ErrorActionPreference = 'Stop'
$canvasSize = 1024
$bitmap = [System.Drawing.Bitmap]::new(
  $canvasSize,
  $canvasSize,
  [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
)
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
$graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$graphics.Clear([System.Drawing.Color]::White)
$graphics.ScaleTransform(2, 2)

$uPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
$uPath.StartFigure()
$uPath.AddLine(130, 183, 204, 183)
$uPath.AddLine(204, 170, 204, 307)
$uPath.AddBezier(204, 307, 204, 384, 308, 384, 308, 307)
$uPath.AddLine(308, 307, 308, 183)
$uPath.AddLine(308, 183, 382, 183)
$uPath.AddLine(382, 183, 382, 321)
$uPath.AddBezier(382, 321, 382, 464, 130, 464, 130, 321)
$uPath.CloseFigure()
$uGradient = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
  [System.Drawing.RectangleF]::new(120, 160, 270, 310),
  [System.Drawing.Color]::FromArgb(22, 130, 238),
  [System.Drawing.Color]::FromArgb(8, 184, 165),
  45
)
$graphics.FillPath($uGradient, $uPath)

$capPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
$capPath.AddPolygon([System.Drawing.PointF[]]@(
  [System.Drawing.PointF]::new(125, 112),
  [System.Drawing.PointF]::new(254, 70),
  [System.Drawing.PointF]::new(383, 112),
  [System.Drawing.PointF]::new(254, 160)
))
$capBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
  [System.Drawing.RectangleF]::new(125, 70, 258, 90),
  [System.Drawing.Color]::FromArgb(18, 56, 143),
  [System.Drawing.Color]::FromArgb(57, 37, 174),
  30
)
$graphics.FillPath($capBrush, $capPath)

$bandPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
$bandPath.AddBezier(166, 132, 220, 163, 288, 163, 342, 132)
$bandPath.AddLine(342, 132, 342, 157)
$bandPath.AddBezier(342, 157, 285, 189, 220, 189, 166, 157)
$bandPath.CloseFigure()
$graphics.FillPath(
  [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(36, 47, 157)),
  $bandPath
)

$tasselPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(50, 37, 159), 8)
$tasselPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$tasselPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$graphics.DrawLine($tasselPen, 383, 113, 383, 163)
$graphics.FillEllipse(
  [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(50, 37, 159)),
  374, 163, 18, 18
)

$orbitPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
$orbitPath.AddBezier(50, 340, 148, 403, 300, 287, 456, 235)
$orbitBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
  [System.Drawing.RectangleF]::new(50, 235, 406, 168),
  [System.Drawing.Color]::FromArgb(20, 117, 232),
  [System.Drawing.Color]::FromArgb(8, 196, 173),
  0
)
$orbitPen = [System.Drawing.Pen]::new($orbitBrush, 10)
$orbitPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$orbitPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$graphics.DrawPath($orbitPen, $orbitPath)

$starPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
$starPath.AddPolygon([System.Drawing.PointF[]]@(
  [System.Drawing.PointF]::new(455, 174),
  [System.Drawing.PointF]::new(460, 184),
  [System.Drawing.PointF]::new(470, 189),
  [System.Drawing.PointF]::new(460, 194),
  [System.Drawing.PointF]::new(455, 204),
  [System.Drawing.PointF]::new(450, 194),
  [System.Drawing.PointF]::new(440, 189),
  [System.Drawing.PointF]::new(450, 184)
))
$graphics.FillPath(
  [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(8, 181, 164)),
  $starPath
)

$repoRoot = Split-Path -Parent $PSScriptRoot

function Save-BrandSize([System.Drawing.Image]$source, [string]$path, [int]$pixels) {
  if (Test-Path -LiteralPath $path) { return }
  $small = [System.Drawing.Bitmap]::new(
    $pixels,
    $pixels,
    [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
  )
  $renderer = [System.Drawing.Graphics]::FromImage($small)
  $renderer.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
  $renderer.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $renderer.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $renderer.DrawImage($source, 0, 0, $pixels, $pixels)
  $small.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $renderer.Dispose()
  $small.Dispose()
}

$webIcons = Join-Path $repoRoot 'web\icons'
Save-BrandSize $bitmap (Join-Path $webIcons 'univerze-final-192.png') 192
Save-BrandSize $bitmap (Join-Path $webIcons 'univerze-final-512.png') 512
Save-BrandSize $bitmap (Join-Path $repoRoot 'web\univerze-favicon.png') 32

$iosLaunchSet = Join-Path $repoRoot 'ios\Runner\Assets.xcassets\LaunchImage.imageset'
Save-BrandSize $bitmap (Join-Path $iosLaunchSet 'univerze-final-launch.png') 168
Save-BrandSize $bitmap (Join-Path $iosLaunchSet 'univerze-final-launch@2x.png') 336
Save-BrandSize $bitmap (Join-Path $iosLaunchSet 'univerze-final-launch@3x.png') 504
$iosLaunchJsonPath = Join-Path $iosLaunchSet 'Contents.json'
$iosLaunchJson = Get-Content -LiteralPath $iosLaunchJsonPath -Raw | ConvertFrom-Json
foreach ($entry in $iosLaunchJson.images) {
  $scale = [int]($entry.scale.TrimEnd('x'))
  $pixels = 168 * $scale
  $entry.filename = "univerze-final-launch$('@' + $scale + 'x').png"
  if ($scale -eq 1) { $entry.filename = 'univerze-final-launch.png' }
}
$iosLaunchJson | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $iosLaunchJsonPath -Encoding utf8

$androidSizes = @{
  'mipmap-mdpi' = 48
  'mipmap-hdpi' = 72
  'mipmap-xhdpi' = 96
  'mipmap-xxhdpi' = 144
  'mipmap-xxxhdpi' = 192
}
foreach ($density in $androidSizes.Keys) {
  $folder = Join-Path $repoRoot "android\app\src\main\res\$density"
  Save-BrandSize $bitmap (Join-Path $folder 'univerze_final.png') $androidSizes[$density]
}

$iosIconSet = Join-Path $repoRoot 'ios\Runner\Assets.xcassets\AppIcon.appiconset'
$iosJsonPath = Join-Path $iosIconSet 'Contents.json'
$iosJson = Get-Content -LiteralPath $iosJsonPath -Raw | ConvertFrom-Json
foreach ($entry in $iosJson.images) {
  $side = [double](($entry.size -split 'x')[0])
  $scale = [int]($entry.scale.TrimEnd('x'))
  $pixels = [int][Math]::Round($side * $scale)
  $entry.filename = "univerze-final-$pixels.png"
  Save-BrandSize $bitmap (Join-Path $iosIconSet $entry.filename) $pixels
}
$iosJson | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $iosJsonPath -Encoding utf8

$macIconSet = Join-Path $repoRoot 'macos\Runner\Assets.xcassets\AppIcon.appiconset'
$macJsonPath = Join-Path $macIconSet 'Contents.json'
$macJson = Get-Content -LiteralPath $macJsonPath -Raw | ConvertFrom-Json
foreach ($entry in $macJson.images) {
  $side = [double](($entry.size -split 'x')[0])
  $scale = [int]($entry.scale.TrimEnd('x'))
  $pixels = [int][Math]::Round($side * $scale)
  $entry.filename = "univerze-final-$pixels.png"
  Save-BrandSize $bitmap (Join-Path $macIconSet $entry.filename) $pixels
}
$macJson | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $macJsonPath -Encoding utf8

$icoSource = [System.Drawing.Bitmap]::new($bitmap, 256, 256)
$iconHandle = $icoSource.GetHicon()
$icon = [System.Drawing.Icon]::FromHandle($iconHandle)
$icoPath = Join-Path $repoRoot 'windows\runner\resources\univerze-final.ico'
if (-not (Test-Path -LiteralPath $icoPath)) {
  $icoStream = [System.IO.File]::Create($icoPath)
  $icon.Save($icoStream)
  $icoStream.Dispose()
}
$icon.Dispose()
$icoSource.Dispose()
[void][UniverzeIconNative]::DestroyIcon($iconHandle)

$graphics.Dispose()
$bitmap.Dispose()
Write-Output 'Generated Univerze icon assets.'

