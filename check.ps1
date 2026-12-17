# SPDX-License-Identifier: 0BSD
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
    if ($register.schema -ne 2 -or $register.spdx -cne '0BSD AND CC0-1.0') { throw 'Unexpected project license.' }

    '# SPDX-License-Identifier: 0BSD'
    foreach ($record in $register.files) {
        $path = $record.path
        $expectedSpdx = if ($path -match '\.(d|ps1|yml|py)$' -or $path -ceq 'LICENSE') { '0BSD' } else { 'CC0-1.0' }
        if (!$record.creator -or !$record.created -or !$record.source -or !$record.inputs -or
            $record.spdx -cne $expectedSpdx) { throw "Incomplete origin or license for $path" }
        if ($path -eq 'SHA256SUMS') { continue }
        $digest = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($path -ceq 'LICENSE') {
            if ($digest -cne $record.sha256) { throw 'The 0BSD license text changed.' }
        } elseif ($path -ceq 'LICENSE-CC0') {
            if ($digest -ne $record.upstream_sha256) { throw 'The CC0 legal text changed.' }
        } elseif ($path -cmatch '^docs/Studio-(018|019|020|040(?:-Brushes)?|099-(?:Variants|Values|Review)|(?:151|280)-(?:Mira|Portrait))\.jpg$') {
            $drawing = if ($path -clike 'docs/Studio-040*' -or $path -ceq 'docs/Studio-099-Values.jpg') {
                'art/orbit-001/Amber-Orbit.genart'
            } elseif ($path -clike 'docs/Studio-099-*') { 'art/eye-001/Lagoon-Variants.genart' }
            elseif ($path -in 'docs/Studio-151-Mira.jpg','docs/Studio-280-Mira.jpg') { 'art/mira-001/Mira.genart' }
            elseif ($path -in 'docs/Studio-151-Portrait.jpg','docs/Studio-280-Portrait.jpg') { 'art/mira-001/Mira-Portrait.genart' }
            else { 'art/eye-001/Lagoon-Prism.genart' }
            if ($record.format -cne 'jpg' -or $record.inputs[0] -cne $drawing) {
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
        } elseif ($path -cmatch '^art/mira-001/Mira(?:-Portrait)?\.genart$') {
            if ($record.format -cne 'genart' -or
                (Get-Content -LiteralPath $path -TotalCount 1 -Encoding UTF8) -cne 'GenesisArtStudio 18') {
                throw 'Expected an editable format 18 Mira drawing.'
            }
        } elseif ($path -ceq 'art/eye-001/Lagoon-Variants.genart') {
            if ($record.format -cne 'genart' -or
                (Get-Content -LiteralPath $path -TotalCount 1 -Encoding UTF8) -cne 'GenesisArtStudio 15') {
                throw 'Expected the Lagoon Variants example in format 15.'
            }
        } elseif ($path -ceq 'art/eye-001/Amber-Lift.gaslook') {
            if ($record.format -cne 'gaslook' -or $record.inputs[0] -cne 'art/eye-001/Lagoon-Variants.genart' -or
                (Get-Content -LiteralPath $path -TotalCount 1 -Encoding UTF8) -cne 'GenesisArtStudioVariants 1') {
                throw 'Expected the Amber Lift expression for Lagoon Variants.'
            }
        } elseif ($path -ceq 'art/orbit-001/Amber-Orbit.genart') {
            if ($record.format -cne 'genart' -or
                (Get-Content -LiteralPath $path -TotalCount 1 -Encoding UTF8) -cne 'GenesisArtStudio 15') {
                throw 'Expected the layered Amber Orbit example in format 15.'
            }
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
        } elseif ($path -ceq 'art/pose-001/Weight-Shift.gasguides') {
            if ($record.format -cne 'gasguides' -or
                (Get-Content -LiteralPath $path -TotalCount 1 -Encoding UTF8) -cne 'GenesisArtStudioGuides 4') {
                throw 'Expected an original pose in guide layout format 4.'
            }
        } elseif ($path -ne 'PROVENANCE.json') {
            $header = Get-Content -LiteralPath $path -TotalCount 1 -Encoding UTF8
            if ($header -cnotmatch ('SPDX-License-Identifier: ' + [regex]::Escape($expectedSpdx) + '(?: -->)?$')) {
                throw "Missing $expectedSpdx identifier in $path"
            }
        }
        "$digest  $path"
    }
}

# Read the PE32+ import table directly so every build can check its DLL list.
function Get-DirectImports([string]$Path) {
    $image = [IO.File]::ReadAllBytes($Path)
    function Read-Word([int]$At) { [BitConverter]::ToUInt16($image, $At) }
    function Read-Dword([int]$At) { [BitConverter]::ToUInt32($image, $At) }
    $pe = Read-Dword 60
    $optional = $pe + 24
    if ((Read-Word 0) -ne 0x5A4D -or (Read-Dword $pe) -ne 0x4550 -or
        (Read-Word ($pe + 4)) -ne 0x8664 -or (Read-Word $optional) -ne 0x20B -or
        (Read-Dword ($optional + 108)) -lt 2) { throw "Expected an x64 PE image in $Path" }
    $first = $optional + (Read-Word ($pe + 20))
    $count = Read-Word ($pe + 6)
    function Resolve-ImageOffset([uint32]$Rva) {
        for ($i = 0; $i -lt $count; ++$i) {
            $section = $first + 40 * $i
            $base = Read-Dword ($section + 12)
            if ($Rva -ge $base -and $Rva - $base -lt (Read-Dword ($section + 16))) {
                return (Read-Dword ($section + 20)) + ($Rva - $base)
            }
        }
        throw "Unmapped import address in $Path"
    }
    $start = Resolve-ImageOffset (Read-Dword ($optional + 120))
    $size = Read-Dword ($optional + 124)
    for ($i = 0; $i + 20 -le $size; $i += 20) {
        $rva = Read-Dword ($start + $i + 12)
        if (!$rva) { return }
        $offset = Resolve-ImageOffset $rva
        $end = [Array]::IndexOf($image, [byte]0, [int]$offset)
        if ($end -le $offset) { throw "Invalid DLL name in $Path" }
        [Text.Encoding]::ASCII.GetString($image, $offset, $end - $offset)
    }
    throw "Incomplete import directory in $Path"
}

function Invoke-ProjectBuild {
    $cmd = Get-Command dmd.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$cmd) { throw 'Install DMD for Windows, then open a new PowerShell window so dmd.exe is on PATH.' }
    $dmd = $cmd.Source
    $bin = Split-Path -Parent $dmd
    $linker = Join-Path $bin 'lld-link.exe'
    $lib64 = [IO.Path]::GetFullPath((Join-Path $bin '..\lib64'))
    $libs = Join-Path $lib64 'mingw'
    foreach ($path in @($linker, "$lib64\phobos64.lib", "$libs\kernel32.lib", "$libs\d2d1.lib",
                         "$libs\msvcrt.lib", "$libs\ucrtbase.lib")) {
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "Missing $path. Use the complete Windows DMD distribution. Tested with DMD 2.112.0."
        }
    }
    $compiler = (& $dmd --version)[0]
    $linkVersion = & $linker --version
    Write-Host "$compiler, $linkVersion"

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
    $geometry = @('source/studio/pose.d', 'source/studio/presets.d', 'source/studio/contour.d', 'source/studio/palette.d', 'source/studio/transform.d', 'source/studio/nodes.d', 'source/studio/history.d', 'source/studio/selection.d', 'source/studio/groups.d', 'source/studio/mirror.d', 'source/studio/pencil.d', 'source/studio/eraser.d', 'source/studio/brushes.d', 'source/studio/layers.d')
    $testInputs = @($curves, $editor, $view, $startup) + $geometry
    $paint = @('source/studio/raster.d','source/studio/paintfile.d','source/studio/finish.d','source/studio/surface.d')
    Invoke-Target 'raster_tests' 'rasterEntry' (@('tests/raster_tests.d','source/studio/document.d',"$platform/files.d") + $paint + $testInputs) @('kernel32')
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
    Invoke-Target 'pencil_tests' 'pencilTestEntry' (@('tests/pencil_tests.d', 'source/studio/document.d', "$platform/files.d") + $testInputs) @('kernel32')
    $pen = "$platform/pen.d"
    Invoke-Target 'pressure_tests' 'pressureTestEntry' (@('tests/pressure_tests.d', $pen, 'source/studio/document.d', "$platform/files.d") + $testInputs) @('kernel32','user32')
    Invoke-Target 'eraser_tests' 'eraserTestEntry' (@('tests/eraser_tests.d', 'source/studio/document.d', "$platform/files.d") + $testInputs) @('kernel32')
    Invoke-Target 'mirror_tests' 'mirrorTestEntry' (@('tests/mirror_tests.d', 'source/studio/document.d', "$platform/files.d") + $testInputs) @('kernel32')
    $workspaceTests = @('tests/workspace_tests.d', 'source/studio/workspace.d', $d2d, "$platform/directwrite.d",
                        'source/studio/ink.d', $objects, $preview, 'source/studio/document.d', "$platform/files.d", "$platform/png.d") + $testInputs
    Invoke-Target 'workspace_tests' 'workspaceTestEntry' $workspaceTests @('kernel32','d2d1','dwrite','ole32')
    $paintDesk = @('source/studio/desktop.d','source/studio/ground.d') + $paint
    $paintSession = @('source/studio/paintlive.d') + $paintDesk
    Invoke-Target 'ground_tests' 'groundEntry' (@('tests/ground_tests.d') + $paintSession + $workspaceTests[1..($workspaceTests.Length-1)]) @('kernel32','d2d1','ole32') -LinkOnly @('dwrite')
    Invoke-Target 'surface_tests' 'surfaceEntry' (@('tests/surface_tests.d') + $paintSession + $workspaceTests[1..($workspaceTests.Length-1)]) @('kernel32','d2d1','ole32') -LinkOnly @('dwrite')
    Invoke-Target 'finish_tests' 'finishEntry' (@('tests/finish_tests.d') + $paintSession + $workspaceTests[1..($workspaceTests.Length-1)]) @('kernel32','d2d1','ole32') -LinkOnly @('dwrite')
    Invoke-Target 'paint_live_tests' 'paintLiveEntry' (@('tests/paint_live_tests.d') + $paintSession + $workspaceTests[1..($workspaceTests.Length-1)]) @('kernel32','d2d1','dwrite','ole32')
    Invoke-Target 'desktop_tests' 'desktopEntry' (@('tests/desktop_tests.d') + $paintDesk + $workspaceTests[1..($workspaceTests.Length-1)]) @('kernel32','d2d1','dwrite','ole32')
    Invoke-Target 'production_tests' 'productionEntry' (@('tests/production_tests.d') + $workspaceTests[1..($workspaceTests.Length-1)]) @('kernel32','d2d1','dwrite','ole32')
    $documentTests = @('tests/document_tests.d', $d2d, 'source/studio/ink.d', "$platform/viewset.d", "$platform/swatchfile.d") + $testInputs + $documents
    Invoke-Target 'document_tests' 'documentTestEntry' $documentTests @('kernel32','d2d1','ole32','advapi32')
    $eyeTests = @('tests/eye_tests.d', $d2d, 'source/studio/ink.d') + $testInputs + $documents
    Invoke-Target 'eye_tests' 'eyeTestEntry' $eyeTests @('kernel32','d2d1','ole32')
    $sampleTests = @('tests/sample_tests.d', $d2d, 'source/studio/ink.d') + $testInputs + $documents
    Invoke-Target 'sample_tests' 'sampleTestEntry' $sampleTests @('kernel32','d2d1','ole32')
    $swatchFile = "$platform/swatchfile.d"
    $presetTests = @('tests/preset_tests.d', $swatchFile, 'source/studio/document.d', "$platform/files.d") + $testInputs
    Invoke-Target 'preset_tests' 'presetTestEntry' $presetTests @('kernel32')
    $dialogTests = @('tests/expression_tests.d', "$platform/dialogs.d", "$platform/viewset.d",
                     "$platform/recovery.d", $swatchFile, $d2d, 'source/studio/ink.d') + $testInputs + $documents
    # Resolve unused dialog and package routines without allowing extra runtime imports.
    Invoke-Target 'expression_tests' 'dialogCheckEntry' $dialogTests @('kernel32','user32','ole32','d2d1') `
        -LinkOnly @('comdlg32','advapi32')
    $brushTests = @('tests/brush_tests.d', $swatchFile, 'source/studio/document.d', "$platform/files.d") + $testInputs
    Invoke-Target 'brush_tests' 'brushTestEntry' $brushTests @('kernel32')
    $live = 'source/studio/live.d'
    $liveTests = @('tests/live_tests.d', $live, $swatchFile, $preview, 'source/studio/document.d', "$platform/files.d") + $testInputs
    Invoke-Target 'live_tests' 'liveTestEntry' $liveTests @('kernel32')
    Invoke-Target 'pose_tests' 'poseEntry' (@('tests/pose_tests.d') + $liveTests[1..($liveTests.Length-1)]) @('kernel32')
    $capacityTests = @('tests/capacity_tests.d', $objects) + $liveTests[1..($liveTests.Length-1)]
    Invoke-Target 'capacity_tests' 'capacityTestEntry' $capacityTests @('kernel32')
    $profileSources = @('tests/scale_profile.d', $live, $swatchFile) + $workspaceTests[1..($workspaceTests.Length-1)]
    Test-CapacityProfile $profileSources
    $detailSources = @('tests/detail_profile.d', $live, $swatchFile, $d2d, 'source/studio/ink.d') + $testInputs + $documents
    Test-DetailProfile $detailSources
    Invoke-Target 'width_tests' 'widthEntry' (@('tests/width_tests.d', $d2d, 'source/studio/ink.d') + $testInputs + $documents) @('kernel32','d2d1','ole32')
    $recovery = "$platform/recovery.d"
    Invoke-Target 'endurance_tests' 'enduranceEntry' (@('tests/endurance_tests.d', $recovery, 'source/studio/document.d', "$platform/files.d") + $testInputs) @('kernel32')
    $recoveryTests = @('tests/recovery_tests.d', $recovery, 'source/studio/document.d', "$platform/files.d") + $testInputs
    Invoke-Target 'recovery_tests' 'recoveryTestEntry' $recoveryTests @('kernel32')
    $bridge = @('tests/bridge_fixture.d', $live, $swatchFile) + $paintSession + $workspaceTests[1..($workspaceTests.Length-1)]
    Invoke-Target 'bridge_fixture' 'bridgeTestEntry' $bridge @('kernel32','d2d1','dwrite','ole32')
    $assistant = @('assistant/server.d','assistant/paint.d','assistant/catalog.d','assistant/tools.d','assistant/pipe.d','assistant/review.d',
                   'source/studio/document.d', $curves, $view, 'source/studio/pose.d', 'source/studio/contour.d', 'source/studio/palette.d', 'source/studio/layers.d',
                   "$platform/files.d")
    $runtime = @('kernel32','advapi32','shell32','msvcrt','ucrtbase')
    Invoke-Target 'studio-mcp' '' $assistant $runtime -StandardD
    Invoke-Target 'mcp_tests' '' ($assistant + 'tests/mcp_tests.d') $runtime -StandardD
    Test-AssistantBridge
    $sheet=@('assistant/sheet.d','source/studio/document.d','source/studio/ink.d','source/studio/preview.d','source/studio/platform/png.d','source/studio/platform/files.d','source/studio/platform/swatchfile.d','source/studio/platform/direct2d.d','source/studio/curves.d','source/studio/view.d','source/studio/pose.d','source/studio/presets.d','source/studio/contour.d','source/studio/palette.d','source/studio/transform.d','source/studio/selection.d','source/studio/pencil.d','source/studio/brushes.d','source/studio/layers.d','source/studio/mirror.d')
    Invoke-Target 'studio-sheet' '' $sheet ($runtime + @('d2d1','ole32')) -StandardD
    $sources = @('source/app.d', "$platform/viewset.d", $pen, 'source/studio/workspace.d', $view, $startup, $d2d, "$platform/directwrite.d",
                 $curves, $editor, 'source/studio/ink.d', "$platform/dialogs.d", $live, $swatchFile, "$platform/link.d", $objects, $recovery) + $geometry + $documents
    Invoke-Target 'studio' 'studioEntry' ($sources + $paintSession) ($native + @('dwrite','dwmapi','comdlg32','ole32','advapi32','gdi32')) -Windowed
}

function Test-ViewOrigin($zip,[string]$kind) {
    $reader = [IO.StreamReader]::new($zip.GetEntry('Origin.json').Open())
    try { $origin = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    if (($origin.PSObject.Properties.Name -join ',') -cne 'version,generator,generatorVersion,kind,artworkLicense,files' -or
        $origin.version -ne 1 -or $origin.generator -cne 'Genesis Art Studio' -or
        $origin.generatorVersion -cnotmatch '^\d+\.\d+\.\d+$' -or $origin.kind -cne $kind -or
        $origin.artworkLicense -cne 'NOASSERTION' -or $zip.Entries[-1].FullName -cne 'Origin.json' -or
        $origin.files.Count -ne ($zip.Entries.Count-1)) { throw 'Incorrect export identity or file count.' }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        for ($i = 0; $i -lt $origin.files.Count; $i++) {
            $row = $origin.files[$i]
            $entry = $zip.Entries[$i]
            if (($row.PSObject.Properties.Name -join ',') -cne 'file,bytes,sha256' -or
                $row.file -cne $entry.FullName -or $row.file -cnotmatch '^[A-Za-z-]+\.[A-Za-z]+$' -or
                $row.bytes -ne $entry.Length) { throw 'Incorrect export filename or size.' }
            $stream = $entry.Open()
            try { $sum = $sha.ComputeHash($stream) } finally { $stream.Dispose() }
            if ($row.sha256 -cne [BitConverter]::ToString($sum).Replace('-','').ToLowerInvariant()) {
                throw "Incorrect SHA-256 for $($row.file)."
            }
        }
    } finally { $sha.Dispose() }
    Write-Host "PASS  $kind origin, fixed metadata, file lengths and $($origin.files.Count) SHA-256 digests"
}

function Test-FigureViews([string]$path) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($path)
    try {
        Test-ViewOrigin $zip 'figure-views'
        $names = 'Front.png','Side.png','Back.png'
        if (($zip.Entries.FullName -join ',') -cne 'Front.png,Side.png,Back.png,Views.json,Layout.gasguides,Origin.json') {
            throw 'Unexpected figure archive contents.'
        }
        $reader = [IO.StreamReader]::new($zip.GetEntry('Views.json').Open())
        try { $meta = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        $reader = [IO.StreamReader]::new($zip.GetEntry('Layout.gasguides').Open())
        try { $layout = $reader.ReadToEnd() } finally { $reader.Dispose() }
        if ($meta.version -ne 1 -or $meta.width -ne 103 -or $meta.height -ne 67 -or
            $meta.views.Count -ne 3 -or [Math]::Abs($meta.groundY - 62.98) -gt 0.00001 -or
            $layout -cnotmatch '(?m)^columns 3$' -or $layout -cnotmatch '(?m)^landmarks 1$') {
            throw 'Incorrect figure placement or layout.'
        }
        for ($i = 0; $i -lt 3; $i++) {
            $view = $meta.views[$i]
            $left = @(0,34,69)[$i]
            $width = @(34,35,34)[$i]
            if ($view.x -ne $left -or $view.width -ne $width -or $view.height -ne 67 -or
                $view.file -cne $names[$i] -or [Math]::Abs($left + $view.axisX - (103*($i+0.5)/3)) -gt 0.00001) {
                throw 'Figure view boundary or center mismatch.'
            }
            $stream = $zip.GetEntry($names[$i]).Open()
            try {
                $bmp = [Drawing.Bitmap]::new($stream)
                try {
                    if ($bmp.Width -ne $width -or $bmp.Height -ne 67 -or $bmp.GetPixel(2,2).A) {
                        throw 'Incorrect PNG dimensions or transparent margins.'
                    }
                    for ($x = 0; $x -lt $width; $x++) {
                        $red = $bmp.GetPixel($x,22)
                        $blue = $bmp.GetPixel($x,32)
                        $at = $left + $x
                        if (($at -ge 32 -and $at -lt 36) -ne ($red.A -eq 255 -and $red.R -eq 236) -or
                            ($at -ge 68 -and $at -lt 70) -ne ($blue.A -eq 255 -and $blue.B -eq 146)) {
                            throw 'Figure view pixels crossed a shared edge incorrectly.'
                        }
                    }
                } finally { $bmp.Dispose() }
            } finally { $stream.Dispose() }
        }
        Write-Host 'PASS  Figure ZIP, layout, fractional centers, alpha and both shared edges'
    } finally { $zip.Dispose() }
}

function Test-ReferencePlanes([string]$path) {
    $zip = [IO.Compression.ZipFile]::OpenRead($path)
    try {
        $names = 'Front','Side','Back','Three-quarter'
        Test-ViewOrigin $zip 'reference-planes'
        if ($zip.Entries.Count -ne 10) { throw 'Reference package entry count.' }
        $reader = [IO.StreamReader]::new($zip.GetEntry('References.obj').Open())
        try { $obj = $reader.ReadToEnd() } finally { $reader.Dispose() }
        $reader = [IO.StreamReader]::new($zip.GetEntry('References.mtl').Open())
        try { $mtl = $reader.ReadToEnd() } finally { $reader.Dispose() }
        $reader = [IO.StreamReader]::new($zip.GetEntry('Views.json').Open())
        try { $meta = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        $model = $meta.model
        $height = 1.725
        if ($model.unit -cne 'm' -or $model.up -cne 'Y' -or $model.heightMM -ne 1725 -or
            $model.ground -ne 0 -or [Math]::Abs($model.crown-$height) -gt 0.000001 -or
            [Math]::Abs($model.metersPerPixel-$height/(67*0.88)) -gt 0.000001) {
            throw 'Invalid model scale.'
        }
        foreach ($key in 'shoulders','waist','hips','knees') {
            if ([Math]::Abs(($meta.groundY-$meta.landmarks.$key)*$model.metersPerPixel-$model.landmarks.$key) -gt 0.000001) {
                throw "Incorrect landmark height for $key."
            }
        }
        $reader = [IO.StreamReader]::new($zip.GetEntry('Layout.gasguides').Open())
        try { $layout = $reader.ReadToEnd() } finally { $reader.Dispose() }
        if ($layout -cnotmatch '^GenesisArtStudioGuides 2\n' -or
            $layout -cnotmatch '\nface 1\neyes 42\nnose 68\nmouth 85\n$') { throw 'Incorrect face layout.' }
        $head = ($meta.groundY-$meta.topY)/7.5
        $halfGap = [Math]::Min([double]$head,[double]($meta.width/4))*0.40*0.50
        if ($meta.eyeCenters.spacingPercent -ne 50 -or $model.eyeCenters.spacingPercent -ne 50 -or
            [Math]::Abs($meta.eyeCenters.leftX-($meta.width/8-$halfGap)) -gt 0.000001 -or
            [Math]::Abs($meta.eyeCenters.rightX-($meta.width/8+$halfGap)) -gt 0.000001 -or
            [Math]::Abs($model.eyeCenters.leftX+$halfGap*$model.metersPerPixel) -gt 0.000001 -or
            [Math]::Abs($model.eyeCenters.rightX-$halfGap*$model.metersPerPixel) -gt 0.000001) {
            throw 'Front eye positions do not match page or model coordinates.'
        }
        $expected = @{eyes=42; nose=68; mouth=85}
        foreach ($key in $expected.Keys) {
            $y = $meta.topY+$head*$expected[$key]/100
            if ([Math]::Abs($meta.face.$key-$y) -gt 0.000001 -or
                [Math]::Abs($model.face.$key-($meta.groundY-$y)*$model.metersPerPixel) -gt 0.000001) {
                throw "Incorrect face level for $key."
            }
        }
        $vertices = @($obj -split '\n' | Where-Object { $_ -clike 'v *' })
        $faces = @($obj -split '\n' | Where-Object { $_ -clike 'f *' })
        if ($vertices.Count -ne 16 -or $faces.Count -ne 4 -or !$obj.Contains("mtllib References.mtl"+[char]10)) {
            throw 'Unexpected geometry or material library.'
        }
        $reader = [IO.StreamReader]::new($zip.GetEntry('Landmarks.obj').Open())
        try { $wire = $reader.ReadToEnd() } finally { $reader.Dispose() }
        $parts = @($wire -split '\n' | Where-Object { $_ -clike 'o *' })
        $points = @($wire -split '\n' | Where-Object { $_ -clike 'v *' })
        $lines = @($wire -split '\n' | Where-Object { $_ -clike 'l *' })
        if (($parts -join ',') -cne 'o Crown,o Shoulders,o Waist,o Hips,o Knees,o Ground,o Eyes,o Nose,o Mouth' -or
            $points.Count -ne 45 -or $lines.Count -ne 36 -or $wire -cmatch '(?m)^(f |usemtl |mtllib )') {
            throw 'Unexpected landmark geometry.'
        }
        $levels = @($model.crown,$model.landmarks.shoulders,$model.landmarks.waist,
                    $model.landmarks.hips,$model.landmarks.knees,$model.ground,
                    $model.face.eyes,$model.face.nose,$model.face.mouth)
        $span = [Math]::Min([double]$head,[double]($meta.width/4))*$model.metersPerPixel
        for ($i=0; $i -lt 9; $i++) {
            $radius = if ($i -lt 6) { $meta.width*$model.metersPerPixel/8 }
                      else { $span*@(0.40,0.19,0.28)[$i-6] }
            $center = 5*$i+1
            for ($k=0; $k -lt 5; $k++) {
                $values = $points[5*$i+$k] -split ' '
                $x = @(0,(-$radius),$radius,0,0)[$k]
                $z = @(0,0,0,(-$radius),$radius)[$k]
                if ([Math]::Abs([double]$values[1]-$x) -gt 0.000001 -or
                    [Math]::Abs([double]$values[2]-$levels[$i]) -gt 0.000001 -or
                    [Math]::Abs([double]$values[3]-$z) -gt 0.000001 -or
                    ($k -and $lines[4*$i+$k-1] -cne "l $center $($center+$k)")) {
                    throw "Reference guide $i coordinate or edge mismatch."
                }
            }
        }
        Write-Host 'PASS  Six body and three face crosses, five vertices and four edges per level'
        $d = [math]::Sqrt(0.5)
        $nx = @(0,1,0,$d)
        $nz = @(1,0,-1,$d)
        for ($i=0; $i -lt 4; $i++) {
            $name = $names[$i]
            $index = 4*$i
            if (!$zip.GetEntry("$name.png") -or !$obj.Contains("o $name"+[char]10) -or
                !$obj.Contains("usemtl $name"+[char]10) -or !$mtl.Contains("newmtl $name"+[char]10) -or
                !$mtl.Contains("map_Kd $name.png"+[char]10) -or !$mtl.Contains("map_d $name.png"+[char]10) -or
                $faces[$i] -cne "f $($index+1)/1 $($index+2)/2 $($index+3)/3 $($index+4)/4") {
                throw "Incorrect reference texture or face for $name."
            }
            $left = [Math]::Floor(103*$i/4+0.5)
            $right = [Math]::Floor(103*($i+1)/4+0.5)
            for ($k=0; $k -lt 4; $k++) {
                $values = $vertices[$index+$k] -split ' '
                $x = [double]$values[1]
                $y = [double]$values[2]
                $z = [double]$values[3]
                $edge = if ($k -eq 0 -or $k -eq 3) { $left } else { $right }
                $level = if ($k -lt 2) { -0.06 } else { 0.94 }
                if ([Math]::Abs($x*$nz[$i]-$z*$nx[$i]-($edge-103*($i+0.5)/4)*$height/(67*0.88)) -gt 0.000001 -or
                    [Math]::Abs($y-$level*$height/0.88) -gt 0.000001 -or ($x*$nx[$i]+$z*$nz[$i]) -ge 0) {
                    throw "Reference plane $name is misaligned."
                }
            }
        }
        Write-Host 'PASS  Four reference planes, fractional alignment, measured height and landmarks, UV indices and material paths'
    } finally { $zip.Dispose() }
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
        $coats = [xml](Get-Content -LiteralPath 'phase023-coats.svg' -Raw -Encoding UTF8)
        $members = @($coats.svg.g.path)
        $singles = @($coats.svg.path)
        if ($coats.svg.g.opacity -cne '0.50' -or ($members.id -join ',') -cne 'object-1,object-2' -or
            $members[0].HasAttribute('fill-opacity') -or $members[1].HasAttribute('fill-opacity') -or
            $members[1].'data-group' -cne 'Ink & wash' -or $singles.Count -ne 4 -or
            $singles[0].'fill-opacity' -cne '0.50' -or $singles[3].'fill-opacity' -cne '0.25') {
            throw 'SVG shared coat opacity, group, ID or path order changed.'
        }
        $ink = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase023-coats.png'))
        try {
            $line = $ink.GetPixel(150,200)
            $joint = $ink.GetPixel(200,200)
            $two = $ink.GetPixel(500,200)
            $mixed = $ink.GetPixel(800,200)
            if ([Math]::Abs($line.A - 128) -gt 1 -or $joint.A -ne $line.A -or $joint.R -lt 254 -or
                [Math]::Abs($two.A - 191) -gt 2 -or [Math]::Abs($mixed.A - 159) -gt 2) {
                throw "Incorrect stroke alpha. Line $($line.A), joint $($joint.A), two $($two.A), mixed $($mixed.A)"
            }
            Write-Host "PASS  PNG alpha: line $($line.A), shared corner $($joint.A), separate corner $($two.A), mixed $($mixed.A)"
        } finally { $ink.Dispose() }
        $zoom = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase023-zoom.png'))
        try {
            $corner = $zoom.GetPixel(150,150)
            if ($corner.A -ne 255 -or $corner.R -lt 254 -or [Math]::Abs($corner.G - 127) -gt 2 -or
                $zoom.GetPixel(10,150).G -ne $corner.G) { throw 'Shared coat changed on white preview at 3x.' }
        } finally { $zoom.Dispose() }
        $faded = [xml](Get-Content -LiteralPath 'phase032-layers.svg' -Raw -Encoding UTF8)
        $row = $faded.svg.g
        if ($row.id -cne 'layer-1' -or $row.opacity -cne '0.50' -or $row.g.opacity -cne '0.50' -or
            ($row.g.path.id -join ',') -cne 'object-1,object-2' -or $faded.svg.path.id -cne 'object-9' -or
            $row.path[-1].HasAttribute('fill-opacity')) { throw 'Incorrect SVG layer or nested coat' }
        $scene = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase032-layers.png'))
        try {
            $single = $scene.GetPixel(150,700)
            $overlap = $scene.GetPixel(350,700)
            $nested = $scene.GetPixel(200,200)
            $separate = $scene.GetPixel(500,200)
            if ([Math]::Abs($single.A - 128) -gt 1 -or $overlap.A -ne $single.A -or
                $overlap.B -lt 254 -or $overlap.R -gt 1 -or $single.R -lt 254 -or
                [Math]::Abs($nested.A - 64) -gt 1 -or [Math]::Abs($separate.A - 96) -gt 2 -or
                $scene.GetPixel(870,720).A -ne 255) { throw 'Incorrect whole-layer composition' }
            Write-Host "PASS  Layer alpha $($single.A), overlap $($overlap.A), nested coat $($nested.A), separate strokes $($separate.A)"
        } finally { $scene.Dispose() }
        $detail = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase032-crop.png'))
        try {
            if ($detail.GetPixel(100,100).ToArgb() -ne $overlap.ToArgb()) { throw 'Layer preview mismatch' }
        } finally { $detail.Dispose() }
        $blends = [xml](Get-Content -LiteralPath 'phase033-blends.svg' -Raw -Encoding UTF8)
        $groups = @($blends.svg.g)
        if ($blends.svg.style -cne 'isolation:isolate' -or $groups.Count -ne 2 -or
            $groups[0].style -cne 'mix-blend-mode:multiply' -or $groups[1].style -cne 'mix-blend-mode:screen' -or
            ($groups[0].path.id -join ',') -cne 'object-2,object-3' -or $groups[1].path.id -cne 'object-4') {
            throw 'SVG layer isolation or blend mode mismatch'
        }
        $scene = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase033-blends.png'))
        try {
            $shade = $scene.GetPixel(350,300)
            $glow = $scene.GetPixel(650,300)
            if ($shade.R -ne 32 -or $shade.G -ne 32 -or $shade.B -ne 32 -or
                $glow.R -ne 160 -or $glow.G -ne 160 -or $glow.B -ne 255 -or
                $scene.GetPixel(250,500).R -ne 64 -or $scene.GetPixel(950,300).A) {
                throw 'PNG blend color or coverage mismatch'
            }
        } finally { $scene.Dispose() }
        $preview = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase033-paper.png'))
        try {
            $shade = $preview.GetPixel(300,200)
            $clear = $preview.GetPixel(300,600)
            if ($shade.A -ne 255 -or [Math]::Abs($shade.R - 119) -gt 2 -or
                [Math]::Abs($shade.B - 143) -gt 2 -or [Math]::Abs($clear.G - 191) -gt 2) {
                throw "Incorrect cropped white preview $shade $clear"
            }
        } finally { $preview.Dispose() }
        $masked = [xml](Get-Content -LiteralPath 'phase034-masks.svg' -Raw -Encoding UTF8)
        $mask = $masked.SelectSingleNode('//*[@id="clip-7"]')
        $group = $masked.SelectSingleNode('//*[@id="layer-7"]')
        if ($mask.'mask-type' -cne 'alpha' -or
            $mask.use.GetAttribute('href','http://www.w3.org/1999/xlink') -cne '#base-7' -or
            $group.opacity -cne '0.50' -or $group.g.mask -cne 'url(#clip-7)' -or
            $group.g.use.filter -cne 'url(#base-color)' -or
            ($group.g.g.id -join ',') -cne 'layer-3,layer-8,layer-5' -or
            $group.g.g[0].style -cne 'mix-blend-mode:multiply' -or $group.g.g[1].style -cne 'mix-blend-mode:screen' -or
            $masked.SelectNodes('//*[local-name()="path"]').Count -ne 5) { throw 'Incorrect SVG clipping stack' }
        $scene = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase034-masks.png'))
        try {
            $inside = $scene.GetPixel(470,470)
            $under = $scene.GetPixel(100,470)
            if ($inside.A -lt 127 -or $inside.A -gt 128 -or $inside.R -ne 255 -or
                $inside.G -or $inside.B -or $scene.GetPixel(880,470).A -or
                $under.G -ne 255 -or $under.R -or $under.B) { throw 'Clipped PNG coverage changed' }
        } finally { $scene.Dispose() }
        $preview = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase034-crop.png'))
        try {
            $inside = $preview.GetPixel(140,140)
            $outside = $preview.GetPixel(930,140)
            if ($inside.R -ne 255 -or [Math]::Abs($inside.G - 127) -gt 1 -or $inside.B -ne $inside.G -or
                $outside.ToArgb() -ne -1) { throw 'Clipped preview or paper mismatch' }
        } finally { $preview.Dispose() }
        $doc = [xml](Get-Content -LiteralPath 'phase035-masks.svg' -Raw -Encoding UTF8)
        $hideMask = $doc.SelectSingleNode('//*[@id="mask-1"]')
        $revealMask = $doc.SelectSingleNode('//*[@id="mask-7"]')
        if ($hideMask.rect.fill -cne 'white' -or $hideMask.g.filter -cne 'url(#mask-black)' -or
            $hideMask.g.opacity -cne '0.50' -or $revealMask.g.filter -cne 'url(#mask-white)' -or
            $doc.SelectSingleNode('//*[@id="layer-1"]').mask -cne 'url(#mask-1)' -or
            $doc.SelectSingleNode('//*[@id="layer-7"]').mask -cne 'url(#mask-7)' -or
            $doc.SelectNodes('//*[local-name()="path"]').Count -ne 5) { throw 'Incorrect SVG layer mask' }
        $scene = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase035-masks.png'))
        try {
            $inside = $scene.GetPixel(440,320)
            $outside = $scene.GetPixel(730,320)
            if ($inside.A -lt 127 -or $inside.A -gt 128 -or $inside.B -lt 254 -or $inside.R -or $inside.G -or
                $outside.A -ne 255 -or $outside.R -ne 255 -or $scene.GetPixel(930,320).A) {
                throw 'Masked PNG alpha or clip mismatch'
            }
        } finally { $scene.Dispose() }
        $preview = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase035-paper.png'))
        try {
            $inside = $preview.GetPixel(80,240)
            if ($inside.A -ne 255 -or $inside.B -ne 255 -or [Math]::Abs($inside.G - 127) -gt 1 -or
                $inside.R -ne $inside.G) { throw 'Masked crop on paper mismatch' }
        } finally { $preview.Dispose() }
        $portrait = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase041-portrait.png'))
        try {
            if ($portrait.Width -ne 1000 -or $portrait.Height -ne 1600 -or
                $portrait.GetPixel(900,1500).ToArgb() -ne [Drawing.Color]::FromArgb(255,24,75,146).ToArgb() -or
                $portrait.GetPixel(1,1599).A -ne 0) { throw 'Portrait PNG bounds or pixels changed.' }
        } finally { $portrait.Dispose() }
        [xml]$vector = [IO.File]::ReadAllText((Join-Path $fixture 'phase041-portrait.svg'))
        if ($vector.svg.width -ne '1000' -or $vector.svg.height -ne '1600' -or
            $vector.svg.viewBox -ne '0 0 1000 1600') { throw 'Portrait SVG viewport changed.' }
        $odd = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase042-edge.png'))
        try {
            if ($odd.Width -ne 1537 -or $odd.Height -ne 911 -or
                $odd.GetPixel(1536,910).ToArgb() -ne [Drawing.Color]::FromArgb(255,24,75,146).ToArgb() -or
                $odd.GetPixel(0,0).A -ne 0) { throw 'Custom PNG bounds or final pixel changed.' }
        } finally { $odd.Dispose() }
        [xml]$custom = [IO.File]::ReadAllText((Join-Path $fixture 'phase042-edge.svg'))
        if ($custom.svg.width -ne '1537' -or $custom.svg.height -ne '911' -or
            $custom.svg.viewBox -ne '0 0 1537 911') { throw 'Custom SVG viewport changed.' }
        $square = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase045-square.png'))
        try {
            if ($square.Width -ne 80 -or $square.Height -ne 80 -or
                $square.GetPixel(40,14).A -or $square.GetPixel(40,65).A -or
                $square.GetPixel(40,15).A -ne 255 -or $square.GetPixel(40,64).A -ne 255 -or
                $square.GetPixel(40,27).A -or $square.GetPixel(40,39).A -ne 255 -or
                $square.GetPixel(40,40).A -ne 255) { throw 'Fitted PNG margins, hidden ink or stroke changed.' }
            # The 5 px line covers 2.5 px after scaling. Its two edge rows share half a pixel.
            $edges = $square.GetPixel(40,38).A + $square.GetPixel(40,41).A
            if ($edges -lt 116 -or $edges -gt 140) { throw "Fractional line coverage changed ($edges)." }
        } finally { $square.Dispose() }
        $wide = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase045-wide.png'))
        try {
            if ($wide.Width -ne 400 -or $wide.Height -ne 200 -or
                $wide.GetPixel(79,100).A -or $wide.GetPixel(80,100).A -ne 255 -or
                $wide.GetPixel(399,100).A -ne 255 -or $wide.GetPixel(200,94).A -or
                $wide.GetPixel(200,95).A -ne 255 -or $wide.GetPixel(200,104).A -ne 255 -or
                $wide.GetPixel(200,105).A) { throw 'Enlarged PNG alignment or stroke width changed.' }
        } finally { $wide.Dispose() }
        $masked = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase045-mask.png'))
        try {
            if ($masked.Width -ne 800 -or $masked.Height -ne 800 -or
                $masked.GetPixel(135,300).A -ne 255 -or $masked.GetPixel(90,300).A -or
                $masked.GetPixel(135,75).A -or
                $masked.GetPixel(135,300).ToArgb() -eq $masked.GetPixel(200,300).ToArgb()) {
                throw 'Custom PNG lost its gradient, mask or transparent margin.'
            }
        } finally { $masked.Dispose() }
        Write-Host 'PASS  Custom PNG sizes, transparent margins, edge clipping, fractional and enlarged widths, masks and gradients'
        $white = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase046-square.png'))
        $clearPng = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase045-square.png'))
        try {
            if ($white.Width -ne 80 -or $white.Height -ne 80) { throw 'White PNG dimensions changed.' }
            # Check every pixel, including fractional edge coverage and clipped margins.
            for ($y=0; $y -lt 80; ++$y) {
                for ($x=0; $x -lt 80; ++$x) {
                    $ink = $clearPng.GetPixel($x,$y)
                    $paper = $white.GetPixel($x,$y)
                    if ($paper.A -ne 255) { throw "White PNG retained alpha at $x, $y." }
                    foreach ($channel in 'R','G','B') {
                        $expected = 255 - $ink.A + $ink.$channel * $ink.A / 255.0
                        if ([Math]::Abs($paper.$channel - $expected) -gt 2) {
                            throw "Incorrect white PNG channel $channel at $x, $y."
                        }
                    }
                }
            }
        } finally { $white.Dispose(); $clearPng.Dispose() }
        $white = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase046-mask.png'))
        try {
            if ($white.GetPixel(135,75).ToArgb() -ne [Drawing.Color]::White.ToArgb() -or
                $white.GetPixel(90,300).ToArgb() -ne [Drawing.Color]::White.ToArgb() -or
                $white.GetPixel(135,300).ToArgb() -eq $white.GetPixel(200,300).ToArgb()) {
                throw 'Masked artwork or margins changed on white.'
            }
        } finally { $white.Dispose() }
        $white = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase046-blends.png'))
        try {
            $shade = $white.GetPixel(350,300)
            $light = $white.GetPixel(650,300)
            if ($white.Width -ne 1600 -or $white.Height -ne 1000 -or $shade.A -ne 255 -or
                [Math]::Abs($shade.R - 119) -gt 2 -or [Math]::Abs($shade.B - 143) -gt 2 -or
                $light.A -ne 255 -or [Math]::Abs($light.R - 112) -gt 2 -or
                [Math]::Abs($light.G - 144) -gt 2 -or $light.B -ne 255 -or
                $white.GetPixel(950,300).ToArgb() -ne [Drawing.Color]::White.ToArgb()) {
                throw "Incorrect white export with Multiply or Screen. Shade $shade, light $light."
            }
        } finally { $white.Dispose() }
        Write-Host 'PASS  PNG on white, all 6400 comparison pixels, mask margins, Multiply and Screen'
        # Derive the smallest covered rectangle independently from the decoded PNG.
        function Test-TrimmedPng([string]$original, [string]$trimmed) {
            $source = [Drawing.Bitmap]::FromFile((Join-Path $fixture $original))
            $crop = [Drawing.Bitmap]::FromFile((Join-Path $fixture $trimmed))
            try {
                $left = $source.Width
                $top = $source.Height
                $right = $bottom = -1
                for ($y=0; $y -lt $source.Height; ++$y) {
                    for ($x=0; $x -lt $source.Width; ++$x) {
                        if (!$source.GetPixel($x,$y).A) { continue }
                        if ($x -lt $left) { $left = $x }
                        if ($x -gt $right) { $right = $x }
                        if ($y -lt $top) { $top = $y }
                        $bottom = $y
                    }
                }
                if ($crop.Width -ne $right-$left+1 -or $crop.Height -ne $bottom-$top+1) {
                    throw "Incorrect transparent trim bounds in $trimmed."
                }
                for ($y=0; $y -lt $crop.Height; ++$y) {
                    for ($x=0; $x -lt $crop.Width; ++$x) {
                        if ($crop.GetPixel($x,$y).ToArgb() -ne $source.GetPixel($x+$left,$y+$top).ToArgb()) {
                            throw "Trim changed a pixel at $x, $y in $trimmed."
                        }
                    }
                }
                if ($trimmed -eq 'phase048-trim.png' -and
                    ($crop.GetPixel(0,0).A -ne 1 -or $crop.GetPixel(13,5).ToArgb() -ne [Drawing.Color]::White.ToArgb() -or
                     $crop.GetPixel(38,23).A)) { throw 'Trim lost a faint edge, opaque white or an interior gap.' }
            } finally { $crop.Dispose(); $source.Dispose() }
        }
        Test-TrimmedPng 'phase048-full.png' 'phase048-trim.png'
        Test-TrimmedPng 'phase045-square.png' 'phase048-square.png'
        Test-TrimmedPng 'phase045-mask.png' 'phase048-mask.png'
        Test-TrimmedPng 'phase048-blends.png' 'phase048-blends-trim.png'
        $single = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase048-one.png'))
        $bleed = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase048-full-bleed.png'))
        try {
            if ($single.Width -ne 1 -or $single.Height -ne 1 -or $single.GetPixel(0,0).A -ne 255 -or
                $bleed.Width -ne 64 -or $bleed.Height -ne 48 -or $bleed.GetPixel(63,47).A -ne 255) {
                throw 'Trimming lost a single pixel or cropped a fully covered page.'
            }
        } finally { $bleed.Dispose(); $single.Dispose() }
        Write-Host 'PASS  Trimmed PNG pixels, alpha 1, white paint, single pixel, full page, masks and blends'
        $region = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase049-crop.png'))
        $paper = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase049-white.png'))
        $detail = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase049-mask.png'))
        $corner = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase049-edge.png'))
        try {
            if ($region.Width -ne 91 -or $region.Height -ne 61 -or $paper.Width -ne 91 -or $paper.Height -ne 61 -or
                $corner.Width -ne 1 -or $corner.Height -ne 1 -or $corner.GetPixel(0,0).A -ne 255) {
                throw 'PNG region dimensions or bottom-right page pixel changed.'
            }
            # A 5 px stroke centered on page y=50 crosses this crop starting at y=13.
            for ($y=0; $y -lt 61; ++$y) {
                $alpha = if ($y -eq 34 -or $y -eq 39) { 128 } elseif ($y -gt 34 -and $y -lt 39) { 255 } else { 0 }
                for ($x=0; $x -lt 91; ++$x) {
                    $ink = $region.GetPixel($x,$y)
                    $white = $paper.GetPixel($x,$y)
                    if ([Math]::Abs($ink.A - $alpha) -gt 1 -or $white.A -ne 255 -or
                        (!$alpha -and $white.ToArgb() -ne [Drawing.Color]::White.ToArgb()) -or
                        ($alpha -eq 255 -and $ink.ToArgb() -ne $white.ToArgb())) {
                        throw "PNG region coverage changed at $x, $y."
                    }
                }
            }
            if ($detail.Width -ne 180 -or $detail.Height -ne 120 -or
                $detail.GetPixel(19,70).A -or $detail.GetPixel(20,70).A -ne 255 -or
                $detail.GetPixel(20,70).ToArgb() -eq $detail.GetPixel(110,70).ToArgb()) {
                throw 'PNG region lost mask registration or gradient position.'
            }
        } finally { $region.Dispose(); $paper.Dispose(); $detail.Dispose(); $corner.Dispose() }
        Test-TrimmedPng 'phase049-crop.png' 'phase049-trim.png'
        Write-Host 'PASS  PNG region coordinates, edge pixel, white, trim and masked gradient'

        $scaled = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase052-crop.png'))
        $paper = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase052-white.png'))
        $detail = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase052-mask.png'))
        $corner = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase052-edge.png'))
        try {
            if ($scaled.Width -ne 182 -or $scaled.Height -ne 122 -or $paper.Width -ne 182 -or $paper.Height -ne 122 -or
                $corner.Width -ne 4 -or $corner.Height -ne 4 -or $corner.GetPixel(3,3).A -ne 255) {
                throw 'Scaled crop dimensions or bottom-right corner changed.'
            }
            # At 2x the original half-covered edges land on whole pixel boundaries.
            # Enlarging the 1x PNG would leave partially transparent rows here.
            for ($y=0; $y -lt 122; ++$y) {
                $alpha = if ($y -ge 69 -and $y -lt 79) { 255 } else { 0 }
                for ($x=0; $x -lt 182; ++$x) {
                    $ink = $scaled.GetPixel($x,$y)
                    $white = $paper.GetPixel($x,$y)
                    if ($ink.A -ne $alpha -or $white.A -ne 255 -or
                        (!$alpha -and $white.ToArgb() -ne [Drawing.Color]::White.ToArgb()) -or
                        ($alpha -and $ink.ToArgb() -ne $white.ToArgb())) {
                        throw "Scaled stroke coverage changed at $x, $y."
                    }
                }
            }
            if ($detail.Width -ne 360 -or $detail.Height -ne 240 -or
                $detail.GetPixel(39,140).A -or $detail.GetPixel(40,140).A -ne 255 -or
                $detail.GetPixel(40,140).ToArgb() -eq $detail.GetPixel(220,140).ToArgb()) {
                throw 'The 2x region lost its mask or gradient.'
            }
        } finally { $scaled.Dispose(); $paper.Dispose(); $detail.Dispose(); $corner.Dispose() }
        Test-TrimmedPng 'phase052-crop.png' 'phase052-trim.png'
        Write-Host 'PASS  2x vector stroke, white, trim, masked gradient and 4x corner'

        $byWidth = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase053-width.png'))
        $byHeight = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase053-height.png'))
        $mask = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'phase053-mask.png'))
        try {
            if ($byWidth.Width -ne 137 -or $byWidth.Height -ne 92 -or
                $byHeight.Width -ne 151 -or $byHeight.Height -ne 101 -or
                $byHeight.GetPixel(0,0).ToArgb() -ne [Drawing.Color]::White.ToArgb() -or
                $byWidth.GetPixel(68,0).A -or $byWidth.GetPixel(68,55).A -ne 255) {
                throw 'An exact width or height changed the region dimensions or stroke placement.'
            }
            if ($mask.Width -ne 270 -or $mask.Height -ne 180 -or
                $mask.GetPixel(29,105).A -or $mask.GetPixel(30,105).A -ne 255 -or
                $mask.GetPixel(30,105).ToArgb() -eq $mask.GetPixel(165,105).ToArgb()) {
                throw 'Fractional region output lost the mask edge or gradient.'
            }
        } finally { $byWidth.Dispose(); $byHeight.Dispose(); $mask.Dispose() }
        Test-FigureViews (Join-Path $fixture 'phase086-views.zip')
        Test-ReferencePlanes (Join-Path $fixture 'phase087-planes.zip')
        Test-TrimmedPng 'phase053-width.png' 'phase053-trim.png'
        Write-Host 'PASS  Exact region width and height, odd ratios, trim and 1.5x masked gradient'
        Write-Host 'PASS  Drawing formats 1 to 18, custom sizes, canvas presets, folder visibility and movement, masks, clipping, blending, opacity, shared coats, gradients, SVG, PNG and previews'
    } finally {
        Pop-Location
        foreach ($name in 'phase004-test.genart','phase004-test.svg','phase004-test.png','phase010-white.png','phase010-alpha.png','phase016-alpha.svg','phase016-alpha.png',
                          'phase017-gradient.png','phase017-gradient.svg','phase017-crop.png',
                          'phase018-stops.png','phase018-stops.svg','phase018-crop.png',
                          'phase023-coats.svg','phase023-coats.png','phase023-zoom.png',
                          'phase032-layers.svg','phase032-layers.png','phase032-crop.png',
                          'phase033-blends.svg','phase033-blends.png','phase033-paper.png',
                          'phase034-masks.svg','phase034-masks.png','phase034-crop.png',
                          'phase035-masks.svg','phase035-masks.png','phase035-paper.png',
                          'phase041-portrait.svg','phase041-portrait.png',
                          'phase042-edge.svg','phase042-edge.png',
                          'phase045-square.png','phase045-wide.png','phase045-mask.png',
                          'phase046-square.png','phase046-mask.png','phase046-blends.png',
                          'phase048-full.png','phase048-trim.png','phase048-square.png','phase048-mask.png',
                          'phase048-blends.png','phase048-blends-trim.png','phase048-one.png','phase048-full-bleed.png',
                          'phase049-crop.png','phase049-white.png','phase049-mask.png',
                          'phase049-edge.png','phase049-trim.png',
                          'phase052-crop.png','phase052-white.png','phase052-mask.png',
                          'phase052-edge.png','phase052-trim.png',
                          'phase053-width.png','phase053-height.png','phase053-mask.png','phase053-trim.png',
                          'phase086-views.zip','phase087-planes.zip') {
            $file = Join-Path $fixture $name
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
        }
        [IO.Directory]::Delete($fixture, $false)
    }
}

function Test-StudioFiles([string]$exe, [string]$target) {
    $prefix = if ($target -eq 'pose_tests') { 'phase160-figure-' } elseif ($target -eq 'width_tests') { 'phase159-width-' } elseif ($target -eq 'expression_tests') { 'phase150-' } elseif ($target -eq 'recovery_tests') { 'phase007-' } elseif ($target -eq 'preset_tests') { 'phase019-' } elseif ($target -eq 'brush_tests') { 'phase027-' } else { 'phase005-' }
    $fixture = Join-Path $out ($prefix + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $fixture -ErrorAction Stop)
    $files = if ($target -eq 'eye_tests') {
        'A.genart','B.genart','A.svg','B.svg','A.png','B.png','pair.png','Gradient.genart','Gradient.svg','Gradient.png',
        'Prism.genart','Prism.svg','Prism.png','Amber-Orbit.genart','Extended.genart'
    } elseif ($target -eq 'live_tests') { 'live-test.genart' }
      elseif ($target -eq 'pose_tests') { 'study.gasguides','study.genart' }
      elseif ($target -eq 'width_tests') { 'half.genart','half.svg' }
      elseif ($target -eq 'preset_tests') { 'personal.gaspalette','sheet.gasguides','expression.gaslook','proposal.gaslook','Full.gaslook' }
      elseif ($target -eq 'expression_tests') { 'compared.png','applied.png','selection.genart','selected.png','selected.svg','expected.png','expected.svg' }
      elseif ($target -eq 'brush_tests') { 'test.gasbrushes' } else { @() }
    Push-Location -LiteralPath $fixture
    try {
        & $exe
        if ($LASTEXITCODE) { throw "$target failed with exit code $LASTEXITCODE. See tests/$target.d." }
        if ($target -eq 'expression_tests') {
            Write-Host 'PASS  Comparison PNGs match the applied expression in three modes and preserve snapshot dimensions'
            Write-Host 'PASS  Isolated selected paths match the editable drawing in three PNG modes and SVG'
        }
        if ($target -eq 'preset_tests') {
            $lines = Get-Content -LiteralPath 'sheet.gasguides' -Encoding UTF8
            if (($lines -join ' ') -cne 'GenesisArtStudioGuides 1 columns 4 halfHeads 16 margin 10 divisions 0 landmarks 1 shoulders 18 waist 44 hips 51 knees 75') {
                throw 'Guide layout did not preserve the expected proportions.'
            }
            Write-Host 'PASS  Portable figure layout, independent landmarks, invalid data and unchanged destination'
            $stored = Get-Content -LiteralPath 'expression.gaslook' -Encoding UTF8
            $expected = 'GenesisArtStudioVariants 1 choices 2 base 2 "Eyes" "Blink softly" base 3 "Mouth" "Sourire ' + [char]0xe9 + '"'
            if (($stored -join ' ') -cne $expected) { throw 'Incorrect saved expression.' }
            Write-Host 'PASS  Saved expression, UTF-8 names, layer identity, lock checks and one-step Undo'
            Write-Host 'PASS  Lagoon Variants and Amber Lift, two folder changes, 90-pixel wing lift and exact Undo'
            $proposal = Get-Content -LiteralPath 'proposal.gaslook' -Encoding UTF8
            if (($proposal -join ' ') -cne 'GenesisArtStudioVariants 1 choices 1 base 3 "Iris" "Amber"') {
                throw 'Expected only the proposed iris choice.'
            }
            Write-Host 'PASS  Partial expression recall preserves both relaxed and lifted wings'
        }
        if ($target -eq 'eye_tests') {
            Write-Host 'PASS  Mira, 559 objects, sleeve mask, Undo, Redo and reopen at 128 layers and 2400 x 8192'
            foreach ($file in $files) {
                if ($file -ceq 'Extended.genart') { continue }
                $saved = if ($file -ceq 'Amber-Orbit.genart') { Join-Path $PSScriptRoot "art/orbit-001/$file" }
                         else { Join-Path $PSScriptRoot "art/eye-001/Lagoon-$file" }
                if ((Get-FileHash -LiteralPath $saved).Hash -cne (Get-FileHash -LiteralPath $file).Hash) {
                    throw "Test output differs from $saved. Review the example and toolchain."
                }
            }
            Write-Host 'PASS  Amber Orbit, 110 objects, eight layers, folder duplication, Undo and exact saved bytes'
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
    # Exercise the actual CLI and worker with a forbidden edit and invalid object ID.
    $exe = Join-Path $out 'studio-mcp.exe'
    $config = & $exe --read-only --config | Out-String | ConvertFrom-Json
    $entry = $config.mcpServers.'genesis-art-studio'
    if ($LASTEXITCODE -or $entry.command -ne $exe -or $entry.args.Count -ne 1 -or $entry.args[0] -ne '--read-only') {
        throw 'Invalid local assistant configuration.'
    }
    $requests = @(
        '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{}}}'
        '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"studio_remove","arguments":{}}}'
        '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"studio_get","arguments":{"id":0}}}'
    )
    $replies = @($requests | & $exe --read-only | ForEach-Object { $_ | ConvertFrom-Json } | Sort-Object -Property id)
    if ($LASTEXITCODE -or $replies.Count -ne 3 -or $replies[0].result.protocolVersion -ne '2025-11-25' -or
        $replies[1].error.code -ne -32602 -or $replies[2].result.isError -ne $true -or
        $replies[2].result.content[0].text -notlike 'Invalid arguments.id.*') {
        throw 'Assistant standard-stream checks failed.'
    }

    $paintConfig = (& $exe --paint --read-only --config | Out-String | ConvertFrom-Json).mcpServers.'genesis-art-studio-paint'
    $list = '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
    $paintReplies = @($requests[0],$list,$requests[1].Replace('studio_remove','paint_stroke')) |
        & $exe --paint --read-only | ForEach-Object { $_ | ConvertFrom-Json }
    if ($LASTEXITCODE -or $paintConfig.command -ne $exe -or ($paintConfig.args -join ',') -ne '--read-only,--paint' -or
        ($paintReplies[1].result.tools.name -join ',') -ne 'paint_info,paint_sample,paint_view' -or
        $paintReplies[2].error.code -ne -32602) { throw 'Read-only paint discovery failed.' }
    $fixture = Join-Path $out ('phase009-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $fixture -ErrorAction Stop)
    Push-Location -LiteralPath $fixture
    try {
        & (Join-Path $out 'mcp_tests.exe')
        if ($LASTEXITCODE) { throw 'Assistant bridge tests failed.' }
        Add-Type -AssemblyName System.Drawing
        $page = [Drawing.Bitmap]::FromFile((Join-Path $fixture 'page.png'))
        try {
            foreach ($point in @(@(0,0),@(511,0),@(0,511),@(511,511),@(128,128))) {
                if ($page.GetPixel($point[0],$point[1]).ToArgb() -ne -4574464) { throw 'Incorrect full-page pixel.' }
            }
            foreach ($mode in 0..3) {
                $crop = [Drawing.Bitmap]::FromFile((Join-Path $fixture "crop$mode.png"))
                try {
                    if ($crop.Width -ne 10 -or $crop.Height -ne 10) { throw 'Invalid paint crop size.' }
                    for ($y=0; $y -lt 10; $y++) {
                        for ($x=0; $x -lt 10; $x++) {
                            $pixel=$page.GetPixel(121+2*$x,119+[int][Math]::Floor(($y+0.5)*2.1))
                            if ($mode -eq 1) {
                                $gray=(54*$pixel.R+183*$pixel.G+19*$pixel.B+128) -shr 8
                                $pixel=[Drawing.Color]::FromArgb($pixel.A,$gray,$gray,$gray)
                            }
                            if ($crop.GetPixel($x,$y).ToArgb() -ne $pixel.ToArgb()) { throw "Paint mapping $x,$y mode $mode" }
                        }
                    }
                } finally { $crop.Dispose() }
            }
        } finally { $page.Dispose() }
    } finally {
        Pop-Location
        $drawing = Join-Path $fixture 'bridge-test.genart'
        if (Test-Path -LiteralPath $drawing -PathType Leaf) { Remove-Item -LiteralPath $drawing }
          $paint = Join-Path $fixture 'bridge-test.gaspaint'
          if (Test-Path -LiteralPath $paint -PathType Leaf) { Remove-Item -LiteralPath $paint }
          foreach ($leaf in 'page.png','crop0.png','crop1.png','crop2.png','crop3.png') {
              $file=Join-Path $fixture $leaf
              if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
          }
        [IO.Directory]::Delete($fixture, $false)
    }
}

# Compile the same workload in two independent hosts. The editor, normal
# test suite and assistant bridge always use the shipping object count.
function Test-CapacityProfile {
    param([string[]]$Sources)
    $hosts = @('phase156-1024', 'phase156-2048')
    foreach ($target in $hosts) {
        Invoke-Target $target 'profileEntry' $Sources @('kernel32','d2d1','dwrite','ole32')
    }
    $fixture = Join-Path $out ('phase156-scenes-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $fixture -ErrorAction Stop)
    Copy-Item -LiteralPath 'art/eye-001/Lagoon-Prism.genart' -Destination (Join-Path $fixture 'legacy.genart')
    Push-Location -LiteralPath $fixture
    try {
        # The third launch checks rollback with the smaller reader.
        foreach ($target in @($hosts[0], $hosts[1], $hosts[0])) {
            & (Join-Path $out "$target.exe")
            if ($LASTEXITCODE) { throw "Capacity profile $target failed at check $LASTEXITCODE." }
        }
        Write-Host 'PASS  Isolated capacity profiles and rollback'
    } finally {
        Pop-Location
        foreach ($leaf in 'legacy.genart','small.genart','large.genart','working.genart','wide-working.genart') {
            $file = Join-Path $fixture $leaf
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
        }
        [IO.Directory]::Delete($fixture, $false)
    }
}

# The editor and bridge use the ordinary limits. Only these programs
# exchange experimental files, in an isolated folder with a copy of Mira.
function Test-DetailProfile {
    param([string[]]$Sources)
    $hosts = @('phase158-standard','phase158-wide','phase158-combined')
    foreach ($target in $hosts) {
        Invoke-Target $target 'detailEntry' $Sources @('kernel32','d2d1','ole32')
    }
    $fixture = Join-Path $out ('phase158-detail-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $fixture -ErrorAction Stop)
    Copy-Item -LiteralPath 'art/mira-001/Mira.genart' -Destination (Join-Path $fixture 'sleeve.genart')
    Push-Location -LiteralPath $fixture
    try {
        foreach ($target in @($hosts[0], $hosts[1], $hosts[2], $hosts[0])) {
            & (Join-Path $out "$target.exe")
            if ($LASTEXITCODE) { throw "Detail profile $target failed at check $LASTEXITCODE." }
            foreach ($leaf in 'detail.svg','dense.genart') {
                $file = Join-Path $fixture $leaf
                if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
            }
        }
        Write-Host 'PASS  Detailed contours, gradient stops, history and file compatibility'
    } finally {
        Pop-Location
        foreach ($leaf in 'sleeve.genart','split.genart','gradient.genart','restored.genart',
                            'detail.svg','dense.genart') {
            $file = Join-Path $fixture $leaf
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
        }
        [IO.Directory]::Delete($fixture, $false)
    }
}

function Invoke-Target {
    param([string]$name, [string]$entry, [string[]]$sources, [string[]]$libraries,
          [switch]$Windowed, [switch]$StandardD, [string[]]$LinkOnly = @())

    $flags = @('-m64', '-O', '-w', '-c', '-Isource', "-deps=build/$name.imports.txt", "-of=build/$name.obj")
    # The Live and MCP drivers contain long sequences of assertions. DMD
    # 2.114 can spend minutes optimizing just one test function. Keep the
    # shipped programs, performance profiles and other tests optimized.
    if ($name -in 'mcp_tests','live_tests') { $flags = @($flags | Where-Object { $_ -ne '-O' }) }
    if ($name -in 'workspace_tests','desktop_tests','paint_live_tests','bridge_fixture','production_tests','phase156-1024','phase156-2048') { $flags += '-version=WorkspaceTests' }
    if ($name -in 'phase156-1024','phase158-standard','phase158-wide') { $flags += '-version=CapacityProfile1024' }
    if ($name -in 'phase158-standard','phase158-wide','phase158-combined') { $flags += '-version=DetailProfileTests' }
    if ($name -in 'phase158-wide','phase158-combined') { $flags += '-version=DetailProfileWide' }
    if ($name -eq 'phase158-combined') { $flags += '-version=WorkspaceTests' }
    if ($name -eq 'endurance_tests') { $flags += '-version=EnduranceTests' }
    if ($name -in 'history_tests','live_tests') { $flags += '-version=HistoryFaultTests' }
    if ($StandardD) {
        $flags += @('-I.', '-mscrtlib=msvcrt')
        if ($name -eq 'mcp_tests') { $flags += '-version=BridgeTests' }
    } else { $flags += @('-betterC','-checkaction=halt') }
    & $dmd @flags @sources
    if ($LASTEXITCODE) { throw "D compilation failed for $name." }

    # Check resolved imports, including transitive ones, before linking.
    $headers = [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $dmd) '..\..\src\druntime\import\'))
    $phobos = [IO.Path]::GetFullPath((Join-Path $bin '..\..\src\phobos\'))
    $allowed = @($sources | ForEach-Object { [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $_)) })
    $imports = Get-Content -LiteralPath "$out\$name.imports.txt" -Encoding UTF8
    if (!$imports) { throw 'Empty DMD import report.' }
    foreach ($line in $imports) {
        if ($line -notmatch ' : [^:]+ : \S+ \((.+?\.di?)\)') { throw "Unknown DMD dependency format in $line" }
        $path = $Matches[1]
        if (![IO.Path]::IsPathRooted($path)) { $path = Join-Path $PSScriptRoot $path }
        $path = [IO.Path]::GetFullPath($path)
        if ($StandardD -and $path.StartsWith($phobos, [StringComparison]::OrdinalIgnoreCase)) { continue }
        if ($path -notin $allowed -and !$path.StartsWith($headers, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Unexpected D dependency $path"
        }
    }

    $exe = "$out\$name.exe"
    $subsystem = if ($Windowed) { 'WINDOWS' } else { 'CONSOLE' }
    $linkOptions = @('/NOLOGO','/MACHINE:X64','/Brepro',"/SUBSYSTEM:$subsystem", "/OUT:$exe", "$out\$name.obj")
    if ($StandardD) {
        if ($name -eq 'studio-sheet') { $linkOptions += @("$libs\ole32.lib", "$libs\d2d1.lib") }
        # Resolve the C file handles in one runtime before supplying the remaining UCRT symbols.
        $linkOptions += @("/libpath:$lib64", "/libpath:$libs", "$lib64\phobos64.lib", "$libs\msvcrt.lib", "$libs\ucrtbase.lib")
    } else {
        # DMD 2.114 can use over 1 MiB for nested transforms on 128 layers.
        # Reserve address space for native frames. Windows commits pages on demand.
        $linkOptions += @('/NODEFAULTLIB', "/ENTRY:$entry", '/STACK:8388608')
        $linkOptions += @(($libraries + $LinkOnly) | ForEach-Object { "$libs\$_.lib" })
    }
    $savedLib = $env:LIB
    try {
        $env:LIB = $null
        & $linker @linkOptions
        if ($LASTEXITCODE) { throw "Link failed for $name." }
    } finally { $env:LIB = $savedLib }

    if (!$StandardD) {
        $header = [IO.File]::ReadAllBytes($exe)
        $optional = [BitConverter]::ToInt32($header,60) + 24
        if ([BitConverter]::ToUInt16($header,$optional) -ne 0x20b -or
            [BitConverter]::ToUInt64($header,$optional+72) -ne 8388608) { throw "Missing x64 stack reserve in $name." }
    }
    $dlls = @(Get-DirectImports $exe)
    $dlls | Set-Content -LiteralPath "$out\$name.dependencies.txt" -Encoding UTF8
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
        if ($origin.target -ne $name -or $origin.original_work_spdx -ne '0BSD' -or
            (Compare-Object @($origin.inputs) $sources) -or
            (Compare-Object @($origin.windows_imports) $dlls)) {
            throw 'The studio build inputs or imports differ from the origin register.'
        }
        $sourceHashes = [ordered]@{}
        foreach ($file in $sources + @('PROVENANCE.json', 'check.ps1', 'LICENSE', 'LICENSE-CC0')) {
            $sourceHashes[$file] = (Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant()
        }
        $record = [ordered]@{
            spdx = '0BSD'
            scope = $registry.scope
            checked_utc = [DateTime]::UtcNow.ToString('o')
            creator = $origin.creator
            path = "build/$leaf"
            sha256 = $hash.ToLowerInvariant()
            inputs_sha256 = $sourceHashes
            compiler = $compiler
            linker = $linkVersion
            direct_windows_imports = $dlls
        }
        $record | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out\$log" -Encoding UTF8
        Write-Host "Built $app"
    } elseif ($name -in 'phase158-standard','phase158-wide','phase158-combined') {
        # Test-DetailProfile runs these together in a fresh directory.
    } elseif ($name -in 'phase156-1024','phase156-2048') {
        # Test-CapacityProfile runs these together in a fresh directory.
    } elseif ($name -eq 'ground_tests') {
        $groundRoot = Join-Path $out ('paint-ground-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $groundRoot)
        $child = Start-Process -FilePath $exe -WorkingDirectory $groundRoot -WindowStyle Hidden -PassThru -Wait
        if ($child.ExitCode) { throw "Terrain check $($child.ExitCode) failed in $groundRoot" }
        foreach ($leaf in 'ridge.gaspaint','snapshot.gaspaint','ridge.gastiles','broken.gastiles') {
            Remove-Item -LiteralPath (Join-Path $groundRoot $leaf)
        }
        [IO.Directory]::Delete($groundRoot,$false)
    } elseif ($name -eq 'surface_tests') {
        $surfaceRoot = Join-Path $out ('paint-surface-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $surfaceRoot)
        $child = Start-Process -FilePath $exe -WorkingDirectory $surfaceRoot -WindowStyle Hidden -PassThru -Wait
        if ($child.ExitCode) { throw "Material check $($child.ExitCode) failed in $surfaceRoot" }
        foreach ($leaf in 'relief.gaspaint','normal.png','revision.gaspaint') {
            Remove-Item -LiteralPath (Join-Path $surfaceRoot $leaf)
        }
        [IO.Directory]::Delete($surfaceRoot,$false)
    } elseif ($name -eq 'finish_tests') {
        $finishRoot = Join-Path $out ('paint-finish-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $finishRoot)
        $child = Start-Process -FilePath $exe -WorkingDirectory $finishRoot -WindowStyle Hidden -PassThru -Wait
        if ($child.ExitCode) { throw "Layer / replay check $($child.ExitCode) failed in $finishRoot" }
        foreach ($leaf in 'layer.gaspaint','base.gaspaint','branch.gaspaint','fresh.gaspaint','finish.png','imported.gaspaint') {
            Remove-Item -LiteralPath (Join-Path $finishRoot $leaf)
        }
        [IO.Directory]::Delete($finishRoot,$false)
    } elseif ($name -eq 'paint_live_tests') {
        $sessionRoot = Join-Path $out ('paint-live-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $sessionRoot)
        $child = Start-Process -FilePath $exe -WorkingDirectory $sessionRoot -WindowStyle Hidden -PassThru -Wait
        if ($child.ExitCode) { throw "Live painting check $($child.ExitCode) failed in $sessionRoot" }
        Remove-Item -LiteralPath (Join-Path $sessionRoot 'session.gaspaint')
        [IO.Directory]::Delete($sessionRoot,$false)
    } elseif ($name -eq 'desktop_tests') {
        $deskRoot = Join-Path $out ('paint-desktop-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $deskRoot)
        Copy-Item -LiteralPath 'art/mira-001/Mira.genart' -Destination (Join-Path $deskRoot 'vector.genart')
        $child = Start-Process -FilePath $exe -WorkingDirectory $deskRoot -WindowStyle Hidden -PassThru -Wait -RedirectStandardOutput (Join-Path $out 'paint-terrain.log')
        if ($child.ExitCode) { throw "Desktop check $($child.ExitCode) failed in $deskRoot" }
        Get-Content -LiteralPath (Join-Path $out 'paint-terrain.log')
        Remove-Item -LiteralPath (Join-Path $deskRoot 'material.gastiles')
        Add-Type -AssemblyName System.Drawing
        $image = [Drawing.Bitmap]::FromFile((Join-Path $deskRoot 'hybrid.png'))
        try {
            if ($image.Width -ne 2400 -or $image.Height -ne 3200 -or
                ($image.GetPixel(1200,1600).ToArgb() -band 0xffffff) -ne 0x02ac56) { throw 'Paint PNG mismatch' }
        } finally { $image.Dispose() }
        Copy-Item -LiteralPath (Join-Path $deskRoot 'desktop.png') -Destination (Join-Path $out 'paint-desktop.png')
        Copy-Item -LiteralPath (Join-Path $deskRoot 'brush.png') -Destination (Join-Path $out 'paint-brush.png')
        Copy-Item -LiteralPath (Join-Path $deskRoot 'layers.png') -Destination (Join-Path $out 'paint-layers.png')
        Copy-Item -LiteralPath (Join-Path $deskRoot 'surface.png') -Destination (Join-Path $out 'paint-surface.png')
        Copy-Item -LiteralPath (Join-Path $deskRoot 'ground.png') -Destination (Join-Path $out 'paint-ground.png')
        foreach ($leaf in 'vector.genart','hybrid.gaspaint','copy.gaspaint','material.gaspaint','desktop.png','hybrid.png','brush.png','nib.gasbrush','layers.png','replay.gaspaint','surface.png','ground.png') {
            Remove-Item -LiteralPath (Join-Path $deskRoot $leaf)
        }
        [IO.Directory]::Delete($deskRoot,$false)
    } elseif ($name -eq 'raster_tests') {
        & "$PSScriptRoot/tests/raster_tests.ps1" -Exe $exe -Project $PSScriptRoot
    } elseif ($name -eq 'endurance_tests') {
        & "$PSScriptRoot/tests/endurance_tests.ps1" -Exe $exe -Project $PSScriptRoot
    } elseif ($name -eq 'production_tests') {
        $tempFolder = Join-Path $out ('phase249-production-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $tempFolder)
        Push-Location -LiteralPath $tempFolder
        try {
            $process = Start-Process -FilePath $exe -WorkingDirectory $tempFolder -WindowStyle Hidden -PassThru `
                -RedirectStandardOutput (Join-Path $tempFolder 'timings.txt')
            $peak = 0L
            while (!$process.WaitForExit(20)) {
                $process.Refresh()
                if (!$process.HasExited) { $peak = [Math]::Max($peak,$process.PeakWorkingSet64) }
            }
            $process.WaitForExit()
            if ($process.ExitCode) { throw "Production test failed at check $($process.ExitCode)." }
            Get-Content -LiteralPath 'timings.txt' | Write-Host
            Add-Type -AssemblyName System.Drawing
            $image = [Drawing.Bitmap]::FromFile((Join-Path $tempFolder 'dense.png'))
            try {
                if ($image.Width -ne 8192 -or $image.Height -ne 8192 -or $image.GetPixel(0,0).A) { throw 'Incorrect 8K output' }
                foreach ($i in 0..2047) {
                    $pixel=$image.GetPixel(($i%64)*128+64,($i -shr 6)*256+128)
                    if ($pixel.A -ne 255 -or ($pixel.ToArgb() -band 0xffffff) -ne 0x407000+$i) { throw "8K mismatch $i" }
                }
            } finally { $image.Dispose() }
            Write-Host "PASS  8192 x 8192 output, 2048 centers, 128 layers, device resource rebuild, sampled peak $peak bytes"
        } finally {
            Pop-Location
            foreach ($leaf in 'dense.genart','dense.png','timings.txt') {
                $file=Join-Path $tempFolder $leaf
                if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
            }
            [IO.Directory]::Delete($tempFolder,$false)
        }
    } elseif ($name -eq 'studio-sheet') {
        & "$PSScriptRoot/tests/sheet_tests.ps1" -StudioSheet $exe -Project $PSScriptRoot
    } elseif ($name -in 'bridge_fixture','studio-mcp','mcp_tests') {
        # Test-AssistantBridge runs these together once all three binaries pass their import checks.
    } elseif ($name -eq 'document_tests') {
        Test-DocumentExports $exe
    } elseif ($name -in 'pose_tests','width_tests','eye_tests','live_tests','recovery_tests','preset_tests','brush_tests','expression_tests') {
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
    Write-Host "PASS  File register, 0BSD and CC0 markers and $($checksums.Count - 1) SHA-256 hashes."
} finally {
    Pop-Location
}
