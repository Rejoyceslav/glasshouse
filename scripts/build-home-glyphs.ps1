<#
.SYNOPSIS
    Builds white monochrome Glasshouse Home app glyphs (PNG) for the TV deploy.

.DESCRIPTION
    Without -Source, fills any missing built-in sample outline glyphs (Twitch and Stremio) into
    server/assets/home-glyphs and leaves existing files alone unless -Force is passed. The glyphs
    shipped with Glasshouse are PNGs in server/assets/home-glyphs (Twitch, Stremio, LeanTube and
    SOOP). Glasshouse Home serves a matching glyph instead of the app's own icon, by app title or
    app id part (twitch.png, stremio.png, leantube.png, soop.png), and reads overrides from
    /var/lib/tvweb/home-glyphs on the TV.

    With -Source, converts an arbitrary source image (PNG, JPEG, ICO, executable, ...) into a
    white luminance-shaped PNG using the same gamma/floor approach as the Windows AMOLED taskbar
    icon converter. That works best for light logos on a transparent background; the built-in
    Twitch and Stremio glyphs are drawn as clean line art instead of thresholding their original
    coloured square icons.

.EXAMPLE
    .\build-home-glyphs.ps1

.EXAMPLE
    .\build-home-glyphs.ps1 -ContactSheetPath $env:TEMP\home-glyphs-preview.png

.EXAMPLE
    .\build-home-glyphs.ps1 -Source .\netflix.png -Name netflix

.EXAMPLE
    .\build-home-glyphs.ps1 -Source .\mylogo.png -Name mylogo -OutputDirectory ..\server\assets\home-glyphs
#>
[CmdletBinding()]
param(
    [string]$OutputDirectory,
    [int]$Size = 256,
    [double]$StrokeWidth = 15,
    [string]$Source,
    [string]$Name,
    [string]$OutputPath,
    [string]$ContactSheetPath,
    [double]$Gamma = 0.55,
    [double]$Floor = 0.12,
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Drawing

if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path (Split-Path -Parent $PSScriptRoot) 'server\assets\home-glyphs'
}

if ($Size -lt 64 -or $Size -gt 1024) {
    throw 'Size must be between 64 and 1024.'
}
if ($StrokeWidth -le 0) {
    throw 'StrokeWidth must be positive.'
}

function New-Canvas {
    param([int]$CanvasSize)

    $bitmap = [System.Drawing.Bitmap]::new(
        $CanvasSize,
        $CanvasSize,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver
    $graphics.Clear([System.Drawing.Color]::Transparent)
    return [pscustomobject]@{ Bitmap = $bitmap; Graphics = $graphics }
}

function New-WhitePen {
    param([double]$Width)

    $pen = [System.Drawing.Pen]::new([System.Drawing.Color]::White, [single]$Width)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    return $pen
}

function ConvertTo-ScaledPoints {
    param(
        [double]$CanvasSize,
        [double]$Base,
        [object[]]$Pairs
    )

    $scale = $CanvasSize / $Base
    $points = [System.Collections.Generic.List[System.Drawing.PointF]]::new()
    foreach ($pair in $Pairs) {
        $points.Add([System.Drawing.PointF]::new([single]($pair[0] * $scale), [single]($pair[1] * $scale)))
    }
    return $points.ToArray()
}

function New-BuiltInGlyph {
    param(
        [string]$GlyphName,
        [int]$CanvasSize,
        [double]$Width
    )

    $canvas = New-Canvas -CanvasSize $CanvasSize
    $g = $canvas.Graphics
    $pen = New-WhitePen -Width $Width
    try {
        switch ($GlyphName) {
            'twitch' {
                # The Twitch glitch bubble and its two bars, drawn on a 24-unit grid.
                $bubble = ConvertTo-ScaledPoints -CanvasSize $CanvasSize -Base 24 -Pairs @(
                    @(6.0, 0.0),
                    @(1.714, 4.286),
                    @(1.714, 19.714),
                    @(6.857, 19.714),
                    @(6.857, 24.0),
                    @(11.143, 19.714),
                    @(14.571, 19.714),
                    @(22.286, 12.0),
                    @(22.286, 0.0)
                )
                $g.DrawPolygon($pen, $bubble)

                $barPen = New-WhitePen -Width ($Width * 1.15)
                try {
                    $scale = $CanvasSize / 24.0
                    $g.DrawLine($barPen, [single](12.43 * $scale), [single](6.2 * $scale), [single](12.43 * $scale), [single](10.8 * $scale))
                    $g.DrawLine($barPen, [single](17.14 * $scale), [single](6.2 * $scale), [single](17.14 * $scale), [single](10.8 * $scale))
                }
                finally {
                    $barPen.Dispose()
                }
            }
            'stremio' {
                # The Stremio diamond and play triangle as clean outline line art.
                $diamond = ConvertTo-ScaledPoints -CanvasSize $CanvasSize -Base 256 -Pairs @(
                    @(128.0, 22.0),
                    @(234.0, 128.0),
                    @(128.0, 234.0),
                    @(22.0, 128.0)
                )
                $g.DrawPolygon($pen, $diamond)

                $play = ConvertTo-ScaledPoints -CanvasSize $CanvasSize -Base 256 -Pairs @(
                    @(104.0, 84.0),
                    @(104.0, 172.0),
                    @(184.0, 128.0)
                )
                $g.DrawPolygon($pen, $play)
            }
            default {
                throw "Unknown built-in glyph '$GlyphName'."
            }
        }

        return $canvas.Bitmap
    }
    catch {
        $canvas.Bitmap.Dispose()
        throw
    }
    finally {
        $pen.Dispose()
        $g.Dispose()
    }
}

function Convert-SourceToGlyph {
    param(
        [string]$SourcePath,
        [int]$CanvasSize,
        [double]$GammaValue,
        [double]$FloorValue
    )

    $resolved = (Resolve-Path -LiteralPath $SourcePath -ErrorAction Stop).Path
    $sourceBitmap = $null
    $icon = $null
    try {
        try {
            $sourceBitmap = [System.Drawing.Bitmap]::FromFile($resolved)
        }
        catch {
            # Not a plain image: try the Windows icon extractor for .exe/.dll/.ico.
            $icon = [System.Drawing.Icon]::ExtractAssociatedIcon($resolved)
            if ($null -eq $icon) {
                throw "No image or icon could be read from '$resolved'."
            }
            $sourceBitmap = $icon.ToBitmap()
        }

        $output = [System.Drawing.Bitmap]::new(
            $CanvasSize,
            $CanvasSize,
            [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $g = [System.Drawing.Graphics]::FromImage($output)
            try {
                $g.Clear([System.Drawing.Color]::Transparent)
                $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
                $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
                $g.DrawImage($sourceBitmap, [System.Drawing.Rectangle]::new(0, 0, $CanvasSize, $CanvasSize))
            }
            finally {
                $g.Dispose()
            }

            $rect = [System.Drawing.Rectangle]::new(0, 0, $CanvasSize, $CanvasSize)
            $data = $output.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadWrite, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            try {
                $bytes = [byte[]]::new($data.Stride * $data.Height)
                [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
                for ($offset = 0; $offset -lt $bytes.Length; $offset += 4) {
                    $alpha = $bytes[$offset + 3]
                    if ($alpha -eq 0) {
                        $bytes[$offset] = 255
                        $bytes[$offset + 1] = 255
                        $bytes[$offset + 2] = 255
                        continue
                    }

                    $blue = $bytes[$offset]
                    $green = $bytes[$offset + 1]
                    $red = $bytes[$offset + 2]
                    $luminance = ((0.299 * $red) + (0.587 * $green) + (0.114 * $blue)) / 255.0
                    $shaped = [Math]::Pow($luminance, $GammaValue)
                    $monoAlpha = [int][Math]::Round($alpha * ($FloorValue + ((1.0 - $FloorValue) * $shaped)))
                    if ($monoAlpha -lt 0) { $monoAlpha = 0 }
                    elseif ($monoAlpha -gt 255) { $monoAlpha = 255 }
                    $bytes[$offset] = 255
                    $bytes[$offset + 1] = 255
                    $bytes[$offset + 2] = 255
                    $bytes[$offset + 3] = [byte]$monoAlpha
                }
                [System.Runtime.InteropServices.Marshal]::Copy($bytes, 0, $data.Scan0, $bytes.Length)
            }
            finally {
                $output.UnlockBits($data)
            }

            return $output
        }
        catch {
            $output.Dispose()
            throw
        }
    }
    finally {
        if ($null -ne $sourceBitmap) { $sourceBitmap.Dispose() }
        if ($null -ne $icon) { $icon.Dispose() }
    }
}

function Save-GlyphPng {
    param(
        [System.Drawing.Bitmap]$Bitmap,
        [string]$Path
    )

    $directory = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($directory)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    $Bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
}

function Write-ContactSheet {
    param(
        [object[]]$Items,
        [string]$Path
    )

    if (-not $Items -or $Items.Count -eq 0) { return }
    $preview = 128
    $padding = 16
    $labelHeight = 24
    $cellWidth = $preview + $padding * 2
    $sheet = [System.Drawing.Bitmap]::new($cellWidth * $Items.Count, $preview + $labelHeight + $padding * 2, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($sheet)
    $font = [System.Drawing.Font]::new('Segoe UI', 10)
    try {
        $g.Clear([System.Drawing.Color]::FromArgb(255, 0, 0, 0))
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        for ($i = 0; $i -lt $Items.Count; $i++) {
            $x = $i * $cellWidth + $padding
            $g.DrawImage($Items[$i].Bitmap, [System.Drawing.Rectangle]::new($x, $padding, $preview, $preview))
            $g.DrawString($Items[$i].Name, $font, [System.Drawing.Brushes]::White, [single]$x, [single]($padding + $preview + 4))
        }
        Save-GlyphPng -Bitmap $sheet -Path $Path
    }
    finally {
        $font.Dispose()
        $g.Dispose()
        $sheet.Dispose()
    }
}

$previewItems = [System.Collections.Generic.List[object]]::new()
try {
    if (-not [string]::IsNullOrWhiteSpace($Source)) {
        $glyphName = $Name
        if ([string]::IsNullOrWhiteSpace($glyphName) -and -not [string]::IsNullOrWhiteSpace($OutputPath)) {
            $glyphName = [System.IO.Path]::GetFileNameWithoutExtension($OutputPath)
        }
        if ([string]::IsNullOrWhiteSpace($glyphName)) {
            throw 'With -Source, pass -Name <glyph_name> (or -OutputPath).'
        }
        $glyphName = $glyphName.ToLowerInvariant()
        if ($glyphName -notmatch '^[a-z0-9_]{1,80}$') {
            throw 'Glyph names use lower case letters, digits and underscores only (for example twitch or youtube_music).'
        }
        if ([string]::IsNullOrWhiteSpace($OutputPath)) {
            $OutputPath = Join-Path $OutputDirectory ($glyphName + '.png')
        }
        $bitmap = Convert-SourceToGlyph -SourcePath $Source -CanvasSize $Size -GammaValue $Gamma -FloorValue $Floor
        try {
            Save-GlyphPng -Bitmap $bitmap -Path $OutputPath
            $previewItems.Add([pscustomobject]@{ Name = $glyphName; Bitmap = $bitmap.Clone() })
            Write-Host "Glyph: $OutputPath"
        }
        finally {
            $bitmap.Dispose()
        }
    }
    else {
        $glyphNames = @('twitch', 'stremio')
        $width = $StrokeWidth * ($Size / 256.0)
        foreach ($glyphName in $glyphNames) {
            $path = Join-Path $OutputDirectory ($glyphName + '.png')
            if ((Test-Path -LiteralPath $path) -and -not $Force) {
                Write-Host "Kept existing glyph: $path (pass -Force to overwrite it with the sample outline)"
                continue
            }
            $bitmap = New-BuiltInGlyph -GlyphName $glyphName -CanvasSize $Size -Width $width
            try {
                Save-GlyphPng -Bitmap $bitmap -Path $path
                $previewItems.Add([pscustomobject]@{ Name = $glyphName; Bitmap = $bitmap.Clone() })
                Write-Host "Glyph: $path"
            }
            finally {
                $bitmap.Dispose()
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($ContactSheetPath)) {
        Write-ContactSheet -Items $previewItems -Path $ContactSheetPath
        Write-Host "Contact sheet: $ContactSheetPath"
    }
}
finally {
    foreach ($item in $previewItems) {
        if ($null -ne $item.Bitmap) { $item.Bitmap.Dispose() }
    }
}
