# Generates Biashara POS launcher icons without any external tools.
# Run from PowerShell:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tool\generate_bpos_icons.ps1
#
# Design: navy #172B4D ground, white receipt, emerald #10B981 badge + check.
# Legacy densities are full icons; drawable-nodpi/ic_launcher_foreground.png
# is the transparent adaptive-icon foreground (mark inside the safe zone).

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$res  = Join-Path $root 'android\app\src\main\res'

$navy    = [System.Drawing.ColorTranslator]::FromHtml('#172B4D')
$emerald = [System.Drawing.ColorTranslator]::FromHtml('#10B981')
$paper   = [System.Drawing.Color]::White
$rule    = [System.Drawing.ColorTranslator]::FromHtml('#C9D5E3')
$white   = [System.Drawing.Color]::White

function Draw-Mark {
  param(
    [System.Drawing.Graphics]$Graphics,
    [double]$Scale
  )

  # Receipt body (rounded rectangle).
  [double]$x = 300 * $Scale
  [double]$y = 260 * $Scale
  [double]$w = 340 * $Scale
  [double]$h = 470 * $Scale
  [double]$r = 56 * $Scale
  [double]$d = 2 * $r

  $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
  $path.AddArc([float]$x, [float]$y, [float]$d, [float]$d, 180, 90)
  $path.AddArc([float]($x + $w - $d), [float]$y, [float]$d, [float]$d, 270, 90)
  $path.AddArc([float]($x + $w - $d), [float]($y + $h - $d), [float]$d, [float]$d, 0, 90)
  $path.AddArc([float]$x, [float]($y + $h - $d), [float]$d, [float]$d, 90, 90)
  $path.CloseFigure()
  $paperBrush = [System.Drawing.SolidBrush]::new($paper)
  $Graphics.FillPath($paperBrush, $path)
  $paperBrush.Dispose()
  $path.Dispose()

  # Receipt lines.
  $linePen = [System.Drawing.Pen]::new($rule, [float](16 * $Scale))
  $linePen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $linePen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  foreach ($ly in @(370, 470, 570)) {
    $Graphics.DrawLine(
      $linePen,
      [float](360 * $Scale), [float]($ly * $Scale),
      [float](580 * $Scale), [float]($ly * $Scale)
    )
  }
  $linePen.Dispose()

  # Emerald badge.
  $badgeBrush = [System.Drawing.SolidBrush]::new($emerald)
  $Graphics.FillEllipse(
    $badgeBrush,
    [float](530 * $Scale), [float](540 * $Scale),
    [float](250 * $Scale), [float](250 * $Scale)
  )
  $badgeBrush.Dispose()

  # White check inside the badge.
  $checkPen = [System.Drawing.Pen]::new($white, [float](36 * $Scale))
  $checkPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $checkPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  $checkPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
  $pts = [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new([float](585 * $Scale), [float](665 * $Scale)),
    [System.Drawing.PointF]::new([float](635 * $Scale), [float](715 * $Scale)),
    [System.Drawing.PointF]::new([float](735 * $Scale), [float](600 * $Scale))
  )
  $Graphics.DrawLines($checkPen, $pts)
  $checkPen.Dispose()
}

function New-Icon {
  param(
    [int]$Size,
    [bool]$WithBackground,
    [string]$Path
  )

  $bitmap = [System.Drawing.Bitmap]::new(
    $Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
  )
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $graphics.Clear([System.Drawing.Color]::Transparent)
  if ($WithBackground) { $graphics.Clear($navy) }

  Draw-Mark -Graphics $graphics -Scale ($Size / 1024.0)

  $graphics.Dispose()
  $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
  $bitmap.Dispose()

  $length = (Get-Item $Path).Length
  Write-Output ("{0} {1}x{1} {2} bytes" -f $Path, $Size, $length)
}

$densities = [ordered]@{
  'mipmap-mdpi'    = 48
  'mipmap-hdpi'    = 72
  'mipmap-xhdpi'   = 96
  'mipmap-xxhdpi'  = 144
  'mipmap-xxxhdpi' = 192
}

foreach ($dir in $densities.Keys) {
  $full = Join-Path $res $dir
  if (-not (Test-Path $full)) {
    New-Item -ItemType Directory -Path $full | Out-Null
  }
  New-Icon -Size $densities[$dir] -WithBackground $true -Path (Join-Path $full 'ic_launcher.png')
}

$nodpi = Join-Path $res 'drawable-nodpi'
if (-not (Test-Path $nodpi)) {
  New-Item -ItemType Directory -Path $nodpi | Out-Null
}
New-Icon -Size 432 -WithBackground $false -Path (Join-Path $nodpi 'ic_launcher_foreground.png')

Write-Output 'ICON_GENERATION_OK'
