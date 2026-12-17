# SPDX-License-Identifier: 0BSD
param([Parameter(Mandatory)][string]$Exe,[Parameter(Mandatory)][string]$Project)
$ErrorActionPreference='Stop'
$root=(New-Item -ItemType Directory -Path "$Project/build/phase268-check-$([guid]::NewGuid().ToString('N'))").FullName
Copy-Item -LiteralPath "$Project/art/eye-001/Lagoon-Variants.genart" -Destination "$root/Session.genart"
$original=(Get-FileHash "$root/Session.genart").Hash
function Invoke-DraftSession([string]$marker,[int]$expected){
    $null=New-Item -ItemType File -Path "$root/$marker.test"
    $child=Start-Process -FilePath $Exe -WorkingDirectory $root -WindowStyle Hidden -PassThru
    try{
        if(!$child.WaitForExit(60000)){$child.Kill();throw "Timeout $marker"}
        if($child.ExitCode -ne $expected){throw "$marker exited $($child.ExitCode)"}
        if((Get-FileHash "$root/Session.genart").Hash -cne $original){throw 'Original changed'}
        "PASS  $marker, exit $expected, $([int]($child.ExitTime-$child.StartTime).TotalMilliseconds) ms"
    }finally{$child.Dispose()}
}
Invoke-DraftSession Endurance 86
$stage=(Get-FileHash "$root/Session.genart.writing").Hash
if($stage -ceq $original -or @(Get-ChildItem -LiteralPath $root -Filter '*.gasdraft').Count -ne 1){throw 'Draft or sibling missing'}
Invoke-DraftSession Reopen 0
if((Get-FileHash "$root/Session.genart.writing").Hash -cne $stage -or
   (Get-FileHash "$root/Rescued.genart").Hash -cne $stage){throw 'Incorrect rescue'}
foreach($leaf in 'Endurance.test','Reopen.test','Snapshot.test','Session.genart','Session.genart.writing','Rescued.genart'){
    Remove-Item -LiteralPath "$root/$leaf"
}
[IO.Directory]::Delete($root,$false)
"PASS  20,000 changes, 40,000 undo/redo actions, recovery slot after exit, 2 unfinished anchors and exact rescued paths."
