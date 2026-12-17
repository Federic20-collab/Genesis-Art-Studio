# SPDX-License-Identifier: 0BSD
param([string]$Exe,[string]$Project)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Join-Path $Project ('build/paint-tests-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $root)
$source = Join-Path $Project 'art/mira-001/Mira.genart'
$hash = (Get-FileHash -LiteralPath $source).Hash
$copy = Join-Path $root 'vector.genart'
Copy-Item -LiteralPath $source -Destination $copy
$ready = Join-Path $root 'ready'
$timings = Join-Path $root 'measurements.txt'
$child = Start-Process -FilePath $Exe -WorkingDirectory $root -WindowStyle Hidden -PassThru -RedirectStandardOutput $timings
try {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while (!(Test-Path -LiteralPath $ready) -and !$child.HasExited -and $timer.Elapsed.TotalSeconds -lt 40) {
        Start-Sleep -Milliseconds 25
    }
    if ($child.HasExited) { throw "Paint seed failed at check $($child.ExitCode). See $root" }
    if (!(Test-Path -LiteralPath $ready)) { throw 'Paint interruption fixture timed out' }
} finally {
    if (!$child.HasExited) { $child.Kill() }
    $child.WaitForExit()
    Get-Content -LiteralPath $timings | Write-Host
    $child.Dispose()
}
$bytes = [IO.File]::ReadAllBytes((Join-Path $root 'surface.gaspaint'))
[IO.File]::WriteAllBytes((Join-Path $root 'short.gaspaint'),[byte[]]($bytes + @(1,2,3,4,5)))
$bytes[-6] = $bytes[-6] -bxor 8
[IO.File]::WriteAllBytes((Join-Path $root 'bad.gaspaint'),$bytes)
$bytes[8] = 77
[IO.File]::WriteAllBytes((Join-Path $root 'future.gaspaint'),$bytes)
$reader = Start-Process -FilePath $Exe -WorkingDirectory $root -WindowStyle Hidden -Wait -PassThru
if ($reader.ExitCode) { throw "Paint recovery failed at check $($reader.ExitCode). See $root" }
if ((Get-FileHash -LiteralPath $source).Hash -cne $hash -or
    (Get-FileHash -LiteralPath $copy).Hash -cne $hash) { throw 'Source drawing changed' }
Write-Host 'PASS  Raster and material strokes, forced process termination, interrupted tail, format checks and vector preservation'
foreach ($name in 'surface.gaspaint','test.gaspaint','short.gaspaint','bad.gaspaint','future.gaspaint',
                  'brush.gaspaint','vector.genart','ready','measurements.txt') {
    Remove-Item -LiteralPath (Join-Path $root $name)
}
[IO.Directory]::Delete($root,$false)
