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

function Invoke-WindowsProbe {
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
    Write-Host "$((& $dmd --version)[0]), MSVC $vc, Windows SDK $($sdk.Name)"

    $out = Join-Path $PSScriptRoot 'build'
    [void][IO.Directory]::CreateDirectory($out)
    $sources = @('tests/windows_probe.d', 'source/studio/platform/direct2d.d')
    $flags = @('-m64', '-betterC', '-w', '-c', '-Isource', '-deps=build/imports.txt', '-of=build/windows_probe.obj')
    & $dmd @flags @sources
    if ($LASTEXITCODE) { throw 'D compilation failed.' }

    # Check resolved imports, including transitive ones, before linking.
    $headers = [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $dmd) '..\..\src\druntime\import\'))
    $allowed = @($sources | ForEach-Object { [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $_)) })
    $imports = Get-Content -LiteralPath "$out\imports.txt" -Encoding UTF8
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

    $exe = "$out\windows_probe.exe"
    & "$bin\link.exe" /NOLOGO /MACHINE:X64 /NODEFAULTLIB /SUBSYSTEM:CONSOLE /ENTRY:probeEntry `
        "/OUT:$exe" "$out\windows_probe.obj" "$libs\kernel32.lib" "$libs\user32.lib" "$libs\d2d1.lib"
    if ($LASTEXITCODE) { throw 'Link failed.' }
    $report = & "$bin\dumpbin.exe" /NOLOGO /DEPENDENTS $exe
    if ($LASTEXITCODE) { throw 'Cannot inspect DLL dependencies.' }
    $report | Set-Content -LiteralPath "$out\dependencies.txt" -Encoding UTF8
    $dlls = @(foreach ($line in $report) { if ($line -match '^\s*(.+\.dll)\s*$') { $Matches[1] } })
    if (Compare-Object @('KERNEL32.dll', 'USER32.dll', 'd2d1.dll') $dlls) {
        throw "Unexpected DLL list. Review $out\dependencies.txt"
    }
    & $exe
    if ($LASTEXITCODE -eq 10) { throw 'No desktop window available.' }
    if ($LASTEXITCODE -eq 20) { throw 'Direct2D factory creation failed.' }
    if ($LASTEXITCODE) { throw "Windows probe failed with exit code $LASTEXITCODE" }
    Write-Host "PASS  Windows x64 and Direct2D. Direct imports are $($dlls -join ', ')."
}

Push-Location -LiteralPath $PSScriptRoot
try {
    $checksums = @(Get-ProjectChecksums)
    if (!$UpdateHashes) {
        $saved = Get-Content -LiteralPath 'SHA256SUMS' -Encoding UTF8
        $changes = Compare-Object $saved $checksums -CaseSensitive
        if ($changes) { throw "Checksum mismatch. Review these entries before updating. $($changes.InputObject -join ' | ')" }
    }
    Invoke-WindowsProbe
    if ($UpdateHashes) {
        [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'SHA256SUMS'), ($checksums -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
        Write-Host 'Updated SHA256SUMS. Review the diff before committing.'
    }
    Write-Host "PASS  File register, CC0 markers and $($checksums.Count - 1) SHA-256 hashes."
} finally {
    Pop-Location
}
