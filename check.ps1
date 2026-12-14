# SPDX-License-Identifier: CC0-1.0
# Run from any directory with Windows PowerShell 5.1 or PowerShell 7.
[CmdletBinding()]
param([switch]$UpdateHashes)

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
    $geometry = @('source/studio/contour.d', 'source/studio/palette.d')
    $testInputs = @($curves, $editor, $view, $startup) + $geometry
    Invoke-Target 'curve_tests' 'curveTestEntry' (@('tests/curve_tests.d') + $testInputs) @('kernel32')
    Invoke-Target 'shape_tests' 'shapeTestEntry' (@('tests/shape_tests.d') + $testInputs) @('kernel32')
    $sources = @('source/app.d', 'source/studio/workspace.d', $view, $startup, $d2d, "$platform/directwrite.d",
                 $curves, $editor, 'source/studio/ink.d') + $geometry
    Invoke-Target 'studio' 'studioEntry' $sources ($native + @('dwrite','dwmapi','comdlg32')) -Windowed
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
        $app = Join-Path $out 'Genesis Art Studio.exe'
        $hash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
        if (!(Test-Path -LiteralPath $app) -or (Get-FileHash -LiteralPath $app).Hash -ne $hash) {
            try { Copy-Item -LiteralPath $exe -Destination $app -Force }
            catch { throw "Cannot update the app. Close Genesis Art Studio and retry. $_" }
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
            path = $origin.path
            sha256 = $hash.ToLowerInvariant()
            inputs_sha256 = $sourceHashes
            compiler = $compiler
            msvc = $vc
            windows_sdk = $sdk.Name
            direct_windows_imports = $dlls
        }
        $record | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out\BUILD.json" -Encoding UTF8
        Write-Host "Built $app"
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
