# SPDX-License-Identifier: CC0-1.0
# Run from any directory with Windows PowerShell 5.1 or PowerShell 7.
[CmdletBinding()]
param([switch]$UpdateHashes, [switch]$Candidate)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-ProjectChecksums {
    $register = Get-Content -LiteralPath 'PROVENANCE.json' -Raw -Encoding UTF8 | ConvertFrom-Json
    $paths = @($register.files.path)
    $actual = @(foreach ($entry in Get-ChildItem -Force -LiteralPath $PSScriptRoot) {
        if ($entry.Name -in '.git', 'build') { continue }
        if ($entry.PSIsContainer) {
            Get-ChildItem -Force -File -Recurse -LiteralPath $entry.FullName | ForEach-Object {
                $_.FullName.Substring($PSScriptRoot.Length + 1).Replace('\','/')
            }
        } else { $entry.Name }
    })
    if ($UpdateHashes -and 'SHA256SUMS' -notin $actual) { $actual += 'SHA256SUMS' }
    $delta = Compare-Object -ReferenceObject $paths -DifferenceObject $actual -CaseSensitive
    if ($delta) { throw "Registry mismatch. Review $($delta.InputObject -join ', ')" }
    if ($register.spdx -cne 'CC0-1.0') { throw 'Unexpected project license.' }

    '# SPDX-License-Identifier: CC0-1.0'
    foreach ($record in $register.files) {
        $path = $record.path
        if (!$record.creator -or !$record.created -or !$record.source -or !$record.inputs -or
            $record.spdx -cne 'CC0-1.0') { throw "Incomplete origin or license for $path" }
        if ($path -eq 'SHA256SUMS') { continue }
        $digest = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($path -eq 'LICENSE') {
            if ($digest -ne $record.upstream_sha256) { throw 'The CC0 legal text changed.' }
        } elseif ($path -cin 'docs/Studio-018.jpg','docs/Studio-019.jpg') {
            if ($record.format -cne 'jpg' -or $record.inputs[0] -cne 'art/eye-001/Lagoon-Prism.genart') {
                throw 'Incorrect Studio screenshot record.'
            }
            Add-Type -AssemblyName System.Drawing
            $capture = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot $path))
            try {
                if ($capture.RawFormat.Guid -ne [Drawing.Imaging.ImageFormat]::Jpeg.Guid -or
                    $capture.Width -ne $record.width -or $capture.Height -ne $record.height) {
                    throw 'Studio screenshot format or dimensions changed.'
                }
            } finally { $capture.Dispose() }
        } elseif ($path -match '^art/eye-001/Lagoon-(?:[AB]|Gradient|Prism|pair)\.(genart|png|svg)$') {
            # The native drawing and export formats have their own required headers.
            $format = $Matches[1]
            if ($record.format -cne $format -or $record.spdx -cne 'CC0-1.0') {
                throw "Artwork format or license mismatch for $path"
            }
            if ($format -eq 'genart') {
                $version = if ($path -ceq 'art/eye-001/Lagoon-Prism.genart') { 6 }
                           elseif ($path -ceq 'art/eye-001/Lagoon-Gradient.genart') { 5 }
                           else { 1 }
                if ((Get-Content -LiteralPath $path -TotalCount 1 -Encoding UTF8) -cne "GenesisArtStudio $version") {
                    throw "Unknown document format in $path"
                }
            } elseif ($path -eq 'art/eye-001/Lagoon-pair.png') {
                if ($record.inputs[0] -cne 'art/eye-001/Lagoon-A.genart' -or
                    $record.inputs[1] -cne 'art/eye-001/Lagoon-B.genart') { throw 'Incorrect proof inputs.' }
            } elseif ($record.inputs[0] -cne [IO.Path]::ChangeExtension($path, '.genart')) {
                throw "Missing editable source in the record for $path"
            }
        } elseif ($path -ne 'PROVENANCE.json') {
            $header = Get-Content -LiteralPath $path -TotalCount 1 -Encoding UTF8
            if ($header -cnotmatch 'SPDX-License-Identifier: CC0-1\.0(?: -->)?$') {
                throw "Missing CC0 identifier in $path"
            }
        }
        "$digest  $path"
    }
}

function Invoke-ProjectBuild {
    $dmd = (Get-Command dmd.exe -CommandType Application | Select-Object -First 1).Source
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vsRoot = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vsRoot) { throw 'Visual Studio x64 build tools are required.' }
    $vc = (Get-Content -LiteralPath "$vsRoot\VC\Auxiliary\Build\Microsoft.VCToolsVersion.default.txt" -Raw).Trim()
    $bin = "$vsRoot\VC\Tools\MSVC\$vc\bin\Hostx64\x64"
    $kits = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots').KitsRoot10
    $sdk = Get-ChildItem -Directory -LiteralPath "$kits\Lib" |
        Where-Object { $_.Name -match '^\d+(\.\d+){3}$' -and (Test-Path -LiteralPath "$($_.FullName)\um\x64\d2d1.lib") } |
        Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    if (!$sdk) { throw 'No x64 Windows SDK with Direct2D found.' }
    $libs = "$($sdk.FullName)\um\x64"
    $compiler = (& $dmd --version)[0]
    Write-Host "$compiler, MSVC $vc, Windows SDK $($sdk.Name)"

    $out = Join-Path $PSScriptRoot 'build'
    [void][IO.Directory]::CreateDirectory($out)
    $platform = 'source/studio/platform'
    $view = 'source/studio/view.d'
    $startup = "$platform/startup.d"
    $d2d = "$platform/direct2d.d"
    $native = @('kernel32','user32','d2d1')
    Invoke-Target 'windows_probe' 'probeEntry' @('tests/windows_probe.d', $d2d) $native
    Invoke-Target 'view_tests' 'viewTestEntry' @('tests/view_tests.d', $view, $startup) @('kernel32')
    $curves = 'source/studio/curves.d'
    $editor = 'source/studio/editor.d'
    $geometry = @('source/studio/presets.d', 'source/studio/contour.d', 'source/studio/palette.d', 'source/studio/transform.d', 'source/studio/nodes.d', 'source/studio/history.d', 'source/studio/selection.d', 'source/studio/groups.d')
    $testInputs = @($curves, $editor, $view, $startup) + $geometry
    Invoke-Target 'curve_tests' 'curveTestEntry' (@('tests/curve_tests.d') + $testInputs) @('kernel32')
    Invoke-Target 'shape_tests' 'shapeTestEntry' (@('tests/shape_tests.d') + $testInputs) @('kernel32')
    $objects = 'source/studio/objects.d'
    Invoke-Target 'stop_tests' 'stopTestEntry' (@('tests/stop_tests.d') + $testInputs) @('kernel32')
    Invoke-Target 'gradient_tests' 'gradientTestEntry' (@('tests/gradient_tests.d') + $testInputs) @('kernel32')
    Invoke-Target 'opacity_tests' 'opacityTestEntry' (@('tests/opacity_tests.d') + $testInputs) @('kernel32')
    Invoke-Target 'group_tests' 'groupTestEntry' (@('tests/group_tests.d', $objects) + $testInputs) @('kernel32')
    Invoke-Target 'selection_tests' 'selectionTestEntry' (@('tests/selection_tests.d', $objects) + $testInputs) @('kernel32')
    Invoke-Target 'history_tests' 'historyTestEntry' (@('tests/history_tests.d') + $testInputs) @('kernel32')
    Invoke-Target 'node_tests' 'nodeTestEntry' (@('tests/node_tests.d') + $testInputs) @('kernel32')
    Invoke-Target 'transform_tests' 'transformTestEntry' (@('tests/transform_tests.d') + $testInputs) @('kernel32')
    Invoke-Target 'object_tests' 'objectTestEntry' (@('tests/object_tests.d', $objects) + $testInputs) @('kernel32')
    $preview = 'source/studio/preview.d'
    $documents = @($preview, 'source/studio/document.d', 'source/studio/svg.d', "$platform/files.d", "$platform/png.d")
    $documentTests = @('tests/document_tests.d', $d2d, 'source/studio/ink.d') + $testInputs + $documents
    Invoke-Target 'document_tests' 'documentTestEntry' $documentTests @('kernel32','d2d1','ole32')
    $eyeTests = @('tests/eye_tests.d', $d2d, 'source/studio/ink.d') + $testInputs + $documents
    Invoke-Target 'eye_tests' 'eyeTestEntry' $eyeTests @('kernel32','d2d1','ole32')
    $swatchFile = "$platform/swatchfile.d"
    $presetTests = @('tests/preset_tests.d', $swatchFile, 'source/studio/document.d', "$platform/files.d") + $testInputs
    Invoke-Target 'preset_tests' 'presetTestEntry' $presetTests @('kernel32')
    $live = 'source/studio/live.d'
    $liveTests = @('tests/live_tests.d', $live, $swatchFile, $preview, 'source/studio/document.d', "$platform/files.d") + $testInputs
    Invoke-Target 'live_tests' 'liveTestEntry' $liveTests @('kernel32')
    $recovery = "$platform/recovery.d"
    $recoveryTests = @('tests/recovery_tests.d', $recovery, 'source/studio/document.d', "$platform/files.d") + $testInputs
    Invoke-Target 'recovery_tests' 'recoveryTestEntry' $recoveryTests @('kernel32')
    $node = Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($node -and $node.Version -ge [version]'24.15.0') {
        $bridge = @('tests/bridge_fixture.d', $live, $swatchFile, $preview, 'source/studio/document.d', "$platform/files.d",
                    "$platform/png.d", 'source/studio/ink.d', $d2d) + $testInputs
        Invoke-Target 'bridge_fixture' 'bridgeTestEntry' $bridge @('kernel32','d2d1','ole32')
    } else {
        Write-Host 'SKIP  Optional assistant bridge checks need Node.js 24.15 or newer.'
    }
    $sources = @('source/app.d', 'source/studio/workspace.d', $view, $startup, $d2d, "$platform/directwrite.d",
                 $curves, $editor, 'source/studio/ink.d', "$platform/dialogs.d", $live, $swatchFile, "$platform/link.d", $objects, $recovery) + $geometry + $documents
    Invoke-Target 'studio' 'studioEntry' $sources ($native + @('dwrite','dwmapi','comdlg32','ole32','advapi32','gdi32')) -Windowed
}

function Test-DocumentExports([string]$exe) {
    $fixture = Join-Path $out ('phase004-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $fixture -ErrorAction Stop)
    Push-Location -LiteralPath $fixture
    try {
        & $exe
        if ($LASTEXITCODE) { throw "document_tests failed with exit code $LASTEXITCODE. See tests/document_tests.d." }
        $svg = [xml](Get-Content -LiteralPath 'phase004-test.svg' -Raw -Encoding UTF8)
        $paths = @($svg.svg.path)
        if ($svg.svg.viewBox -cne '0 0 1600 1000' -or $paths.Count -ne 3 -or
            ($paths.id -join ',') -cne 'object-1,object-2,object-3' -or
            $paths[0].title -cne ('Bend & <' + [char]0x7dda + '>') -or
            $paths[0].'data-group' -cne ('Iris & <' + [char]0x7dda + '>') -or
            $paths[0].d -cnotmatch '^M 100 300L.*Z$' -or $paths[1].fill -cne '#77C8F2' -or
            $paths[1].d -cnotmatch '^M 500 200C.*Z$' -or $paths[2].fill -cne 'none' -or
            $paths[2].'stroke-width' -ne '24') { throw 'SVG geometry, name or style mismatch.' }

        Add-Type -AssemblyName System.Drawing
        $img = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase004-test.png'))
        try {
            if ($img.Width -ne 1600 -or $img.Height -ne 1000 -or
                $img.GetPixel(0,0).A -ne 0 -or $img.GetPixel(900,500).A -ne 0 -or
                $img.GetPixel(500,400).ToArgb() -ne [Drawing.Color]::FromArgb(255,119,200,242).ToArgb() -or
                $img.GetPixel(650,450).ToArgb() -ne [Drawing.Color]::FromArgb(255,27,27,37).ToArgb()) {
                throw 'PNG page size, alpha, color or stacking order mismatch.'
            }
            $softEdge = $false
            foreach ($y in 250..280) {
                $alpha = $img.GetPixel(350,$y).A
                if ($alpha -gt 0 -and $alpha -lt 255) { $softEdge = $true }
            }
            if (!$softEdge) { throw 'Expected a partially transparent edge in the exported PNG.' }
        } finally { $img.Dispose() }
        foreach ($mode in 'white','alpha') {
            $image = [Drawing.Bitmap]::FromFile((Join-Path $fixture "phase010-$mode.png"))
            try {
                $white = $mode -eq 'white'
                $height = if ($white) { 500 } else { 400 }
                $paper = if ($white) { [Drawing.Color]::White } else { [Drawing.Color]::FromArgb(0,0,0,0) }
                $sample = if ($white) { $image.GetPixel(250,200) } else { $image.GetPixel(600,100) }
                if ($image.Width -ne 800 -or $image.Height -ne $height -or
                    $image.GetPixel(0,0).ToArgb() -ne $paper.ToArgb() -or
                    $sample.ToArgb() -ne [Drawing.Color]::FromArgb(255,119,200,242).ToArgb()) {
                    throw "Rendered preview mismatch for $mode."
                }
            } finally { $image.Dispose() }
        }
        $blendSvg = [xml](Get-Content -LiteralPath 'phase016-alpha.svg' -Raw -Encoding UTF8)
        $blendPaths = @($blendSvg.svg.path)
        if ($blendPaths.Count -ne 3 -or $blendPaths[0].'fill-opacity' -cne '0.50' -or
            $blendPaths[1].'fill-opacity' -cne '0.50' -or $blendPaths[1].'stroke-opacity' -cne '0.25' -or
            $blendPaths[2].'fill-opacity' -cne '0.40') { throw 'SVG paint opacity mismatch.' }
        $blend = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase016-alpha.png'))
        try {
            $red = $blend.GetPixel(200,200)
            $mix = $blend.GetPixel(350,300)
            $edge = $blend.GetPixel(605,300)
            $line = $blend.GetPixel(400,650)
            if ([Math]::Abs($red.A - 128) -gt 1 -or $red.R -ne 255 -or
                [Math]::Abs($mix.A - 192) -gt 2 -or [Math]::Abs($mix.R - 85) -gt 3 -or
                [Math]::Abs($mix.B - 170) -gt 3 -or $mix.G -ne 0 -or
                [Math]::Abs($edge.A - 64) -gt 1 -or $edge.G -ne 255 -or
                [Math]::Abs($line.A - 102) -gt 1 -or $line.R -ne 0) {
                throw "PNG compositing mismatch. Fill $red overlap $mix outline $edge curve $line"
            }
        } finally { $blend.Dispose() }
        $rampSvg = [xml](Get-Content -LiteralPath 'phase017-gradient.svg' -Raw -Encoding UTF8)
        $linear = $rampSvg.svg.defs.linearGradient
        $radial = $rampSvg.svg.defs.radialGradient
        $items = @($rampSvg.svg.path)
        if ($items.Count -ne 3 -or $items[0].fill -cne 'url(#gradient-1)' -or
            $items[1].fill -cne 'url(#gradient-2)' -or $items[1].'fill-opacity' -cne '0.50' -or
            $linear.id -cne 'gradient-1' -or $linear.gradientUnits -cne 'userSpaceOnUse' -or
            [double]$linear.x1 -ne 150 -or [double]$linear.x2 -ne 350 -or
            $linear.stop[0].'stop-color' -cne '#FF0000' -or $linear.stop[1].'stop-color' -cne '#0000FF' -or
            $radial.id -cne 'gradient-2' -or [double]$radial.r -ne 150 -or [double]$radial.cx -ne 700 -or
            $rampSvg.OuterXml.Contains('gradient-4')) { throw 'SVG gradient definition mismatch.' }
        $ramp = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase017-gradient.png'))
        try {
            $first = $ramp.GetPixel(125,200)
            $mid = $ramp.GetPixel(250,200)
            $last = $ramp.GetPixel(380,200)
            $center = $ramp.GetPixel(700,300)
            $half = $ramp.GetPixel(775,300)
            $rim = $ramp.GetPixel(700,470)
            if ($first.R -ne 255 -or $first.B -ne 0 -or $last.R -ne 0 -or $last.B -ne 255 -or
                $mid.A -ne 255 -or [Math]::Abs($mid.R - 127) -gt 3 -or [Math]::Abs($mid.B - 128) -gt 3 -or
                [Math]::Abs($center.A - 128) -gt 1 -or $center.R -lt 250 -or
                [Math]::Abs($half.A - 128) -gt 1 -or [Math]::Abs($half.R - 127) -gt 5 -or
                [Math]::Abs($rim.A - 128) -gt 1 -or $rim.R -gt 2) {
                throw "PNG gradient mismatch. Linear $first $mid $last radial $center $half $rim"
            }
        } finally { $ramp.Dispose() }
        $crop = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase017-crop.png'))
        try {
            $detail = $crop.GetPixel(300,200)
            if ([Math]::Abs($detail.R - $mid.R) -gt 2 -or [Math]::Abs($detail.B - $mid.B) -gt 2) {
                throw "Preview transform mismatch. Page $mid crop $detail"
            }
        } finally { $crop.Dispose() }
        $stopSvg = [xml](Get-Content -LiteralPath 'phase018-stops.svg' -Raw -Encoding UTF8)
        $linear = @($stopSvg.svg.defs.linearGradient.stop)
        $radial = @($stopSvg.svg.defs.radialGradient.stop)
        if ($linear.Count -ne 3 -or $linear[1].offset -cne '50%' -or $linear[1].'stop-color' -cne '#00FF00' -or
            $linear[1].'stop-opacity' -cne '0.50' -or $linear[2].'stop-opacity' -cne '0.00' -or
            $radial.Count -ne 4 -or $radial[1].'stop-opacity' -cne '0.50' -or $radial[2].offset -cne '75%' -or
            $stopSvg.svg.path[1].'fill-opacity' -cne '0.50') { throw 'SVG stop or paint opacity mismatch.' }
        $ramp = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase018-stops.png'))
        try {
            $between = $ramp.GetPixel(200,200)
            $green = $ramp.GetPixel(250,200)
            $magenta = $ramp.GetPixel(745,300)
            $cyan = $ramp.GetPixel(812,300)
            if ($ramp.GetPixel(380,200).A -ne 0 -or $ramp.GetPixel(870,300).A -ne 0 -or
                [Math]::Abs($between.A - 191) -gt 3 -or [Math]::Abs($between.R - 127) -gt 4 -or
                [Math]::Abs($between.G - 128) -gt 4 -or [Math]::Abs($green.A - 127) -gt 3 -or $green.G -lt 250 -or
                [Math]::Abs($magenta.A - 64) -gt 3 -or $magenta.R -lt 246 -or $magenta.B -lt 246 -or
                [Math]::Abs($cyan.A - 128) -gt 3 -or $cyan.G -lt 246 -or $cyan.B -lt 246) {
                throw "Stop interpolation mismatch. Between $between green $green magenta $magenta cyan $cyan"
            }
        } finally { $ramp.Dispose() }
        $crop = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase018-crop.png'))
        try {
            $detail = $crop.GetPixel(300,200)
            if ([Math]::Abs($detail.A - $green.A) -gt 2 -or $detail.G -lt 250) {
                throw "Stop preview mismatch. Page $green crop $detail"
            }
        } finally { $crop.Dispose() }
        Write-Host 'PASS  Drawing formats 1 to 6, groups, multi-stop gradients, opacity, SVG, PNG and preview pixels'
    } finally {
        Pop-Location
        foreach ($name in 'phase004-test.genart','phase004-test.svg','phase004-test.png','phase010-white.png','phase010-alpha.png','phase016-alpha.svg','phase016-alpha.png',
                          'phase017-gradient.png','phase017-gradient.svg','phase017-crop.png',
                          'phase018-stops.png','phase018-stops.svg','phase018-crop.png') {
            $file = Join-Path $fixture $name
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
        }
        [IO.Directory]::Delete($fixture, $false)
    }
}

function Test-StudioFiles([string]$exe, [string]$target) {
    $prefix = if ($target -eq 'recovery_tests') { 'phase007-' } elseif ($target -eq 'preset_tests') { 'phase019-' } else { 'phase005-' }
    $fixture = Join-Path $out ($prefix + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $fixture -ErrorAction Stop)
    $files = if ($target -eq 'eye_tests') {
        'A.genart','B.genart','A.svg','B.svg','A.png','B.png','pair.png','Gradient.genart','Gradient.svg','Gradient.png',
        'Prism.genart','Prism.svg','Prism.png'
    } elseif ($target -eq 'live_tests') { 'live-test.genart' }
      elseif ($target -eq 'preset_tests') { 'personal.gaspalette' } else { @() }
    Push-Location -LiteralPath $fixture
    try {
        & $exe
        if ($LASTEXITCODE) { throw "$target failed with exit code $LASTEXITCODE. See tests/$target.d." }
        if ($target -eq 'eye_tests') {
            foreach ($file in $files) {
                $saved = Join-Path $PSScriptRoot "art/eye-001/Lagoon-$file"
                if ((Get-FileHash -LiteralPath $saved).Hash -cne (Get-FileHash -LiteralPath $file).Hash) {
                    throw "Local rendering differs from the recorded Lagoon-$file. Review the output and toolchain."
                }
            }
            Write-Host 'PASS  137 objects, one changed anchor, radial reflection, seven Prism gradients and matching art exports'
        }
    } finally {
        Pop-Location
        foreach ($name in $files) {
            $file = Join-Path $fixture $name
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
        }
        [IO.Directory]::Delete($fixture, $false)
    }
}

function Test-AssistantBridge {
    $fixture = Join-Path $out ('phase009-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $fixture -ErrorAction Stop)
    Push-Location -LiteralPath $fixture
    try {
        & $node.Source (Join-Path $PSScriptRoot 'tests/mcp_tests.mjs')
        if ($LASTEXITCODE) { throw 'Assistant bridge tests failed.' }
    } finally {
        Pop-Location
        $drawing = Join-Path $fixture 'bridge-test.genart'
        if (Test-Path -LiteralPath $drawing -PathType Leaf) { Remove-Item -LiteralPath $drawing }
        [IO.Directory]::Delete($fixture, $false)
    }
}

function Invoke-Target {
    param([string]$name, [string]$entry, [string[]]$sources, [string[]]$libraries, [switch]$Windowed)

    $flags = @('-m64', '-betterC', '-O', '-w', '-checkaction=halt', '-c', '-Isource',
               "-deps=build/$name.imports.txt", "-of=build/$name.obj")
    & $dmd @flags @sources
    if ($LASTEXITCODE) { throw "D compilation failed for $name." }

    # Check resolved imports, including transitive ones, before linking.
    $headers = [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $dmd) '..\..\src\druntime\import\'))
    $allowed = @($sources | ForEach-Object { [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $_)) })
    $imports = Get-Content -LiteralPath "$out\$name.imports.txt" -Encoding UTF8
    if (!$imports) { throw 'Empty DMD import report.' }
    foreach ($line in $imports) {
        if ($line -notmatch ' : [^:]+ : \S+ \((.+?\.di?)\)') { throw "Unknown DMD dependency format in $line" }
        $path = $Matches[1]
        if (![IO.Path]::IsPathRooted($path)) { $path = Join-Path $PSScriptRoot $path }
        $path = [IO.Path]::GetFullPath($path)
        if ($path -notin $allowed -and !$path.StartsWith($headers, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Unexpected D dependency $path"
        }
    }

    $exe = "$out\$name.exe"
    $subsystem = if ($Windowed) { 'WINDOWS' } else { 'CONSOLE' }
    $linkOptions = @('/NOLOGO','/MACHINE:X64','/NODEFAULTLIB','/Brepro',
                     "/SUBSYSTEM:$subsystem", "/ENTRY:$entry", "/OUT:$exe", "$out\$name.obj")
    $linkOptions += @($libraries | ForEach-Object { "$libs\$_.lib" })
    & "$bin\link.exe" @linkOptions
    if ($LASTEXITCODE) { throw "Link failed for $name." }
    $report = & "$bin\dumpbin.exe" /NOLOGO /DEPENDENTS $exe
    if ($LASTEXITCODE) { throw "Cannot inspect DLL dependencies for $name." }
    $report | Set-Content -LiteralPath "$out\$name.dependencies.txt" -Encoding UTF8
    $dlls = @(foreach ($line in $report) { if ($line -match '^\s*(.+\.dll)\s*$') { $Matches[1] } })
    $expected = @($libraries | ForEach-Object { "$_.dll" })
    if (Compare-Object $expected $dlls) { throw "Unexpected DLLs in $name. Check $out\$name.dependencies.txt" }

    if ($Windowed) {
        # Verify a fresh executable even when the last verified copy is running.
        $leaf = if ($Candidate) { 'Genesis Art Studio Candidate.exe' } else { 'Genesis Art Studio.exe' }
        $app = Join-Path $out $leaf
        $log = if ($Candidate) { 'CANDIDATE.json' } else { 'BUILD.json' }
        $hash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
        if (!(Test-Path -LiteralPath $app) -or (Get-FileHash -LiteralPath $app).Hash -ne $hash) {
            try { Copy-Item -LiteralPath $exe -Destination $app -Force }
            catch { throw "Cannot update the app. Close $leaf and retry. $_" }
        }
        Remove-Item -LiteralPath $exe
        if ((Get-FileHash -LiteralPath $app).Hash -ne $hash) { throw 'Application copy did not match.' }
        $registry = Get-Content -LiteralPath 'PROVENANCE.json' -Raw -Encoding UTF8 | ConvertFrom-Json
        $origin = $registry.local_only[0].outputs[0]
        if ($origin.target -ne $name -or $origin.original_work_spdx -ne 'CC0-1.0' -or
            (Compare-Object @($origin.inputs) $sources) -or
            (Compare-Object @($origin.windows_imports) $dlls)) {
            throw 'The studio build inputs or imports differ from the origin register.'
        }
        $sourceHashes = [ordered]@{}
        foreach ($file in $sources + @('PROVENANCE.json', 'check.ps1', 'LICENSE')) {
            $sourceHashes[$file] = (Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant()
        }
        $record = [ordered]@{
            spdx = 'CC0-1.0'
            scope = $registry.scope
            checked_utc = [DateTime]::UtcNow.ToString('o')
            creator = $origin.creator
            path = "build/$leaf"
            sha256 = $hash.ToLowerInvariant()
            inputs_sha256 = $sourceHashes
            compiler = $compiler
            msvc = $vc
            windows_sdk = $sdk.Name
            direct_windows_imports = $dlls
        }
        $record | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out\$log" -Encoding UTF8
        Write-Host "Built $app"
    } elseif ($name -eq 'bridge_fixture') {
        Test-AssistantBridge
    } elseif ($name -eq 'document_tests') {
        Test-DocumentExports $exe
    } elseif ($name -in 'eye_tests','live_tests','recovery_tests','preset_tests') {
        Test-StudioFiles $exe $name
    } else {
        & $exe
        if ($LASTEXITCODE) { throw "$name failed with exit code $LASTEXITCODE. See $($sources[0])." }
    }
    Write-Host "PASS  $name  ($($dlls -join ', '))"
}

Push-Location -LiteralPath $PSScriptRoot
try {
    $checksums = @(Get-ProjectChecksums)
    if (!$UpdateHashes) {
        $saved = Get-Content -LiteralPath 'SHA256SUMS' -Encoding UTF8
        $changes = Compare-Object $saved $checksums -CaseSensitive
        if ($changes) { throw "Checksum mismatch. Review these entries before updating. $($changes.InputObject -join ' | ')" }
    }
    Invoke-ProjectBuild
    if ($UpdateHashes) {
        [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'SHA256SUMS'), ($checksums -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
        Write-Host 'Updated SHA256SUMS. Review the diff before committing.'
    }
    Write-Host "PASS  File register, CC0 markers and $($checksums.Count - 1) SHA-256 hashes."
} finally {
    Pop-Location
}
