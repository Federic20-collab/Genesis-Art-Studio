# SPDX-License-Identifier: 0BSD
param([Parameter(Mandatory)][string]$StudioSheet, [Parameter(Mandatory)][string]$Project)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Join-Path $Project ('build/phase239-sheet-'+[guid]::NewGuid().ToString('N'))
$source=New-Item -ItemType Directory -Path "$root/source" -Force
$work=New-Item -ItemType Directory -Path "$root/working"
$views='Front','Side','Back','ThreeQuarter'
$utf=[Text.UTF8Encoding]::new($false)
function Invoke-CharacterCheck {
    param([string[]]$Arguments,[switch]$Reject)
    # Expected failures are part of the test. Capture stderr on both PowerShell versions.
    $ErrorActionPreference='Continue'
    $lines=& $StudioSheet @Arguments 2>&1
    if(($LASTEXITCODE -eq 0) -eq $Reject.IsPresent -or ($Reject -and $LASTEXITCODE -ne 1)){
        throw "Sheet $($Arguments[0]) returned $LASTEXITCODE. $lines"
    }
    if(!$Reject){$lines}
}
function Read-CharacterRecord([string]$folder) {
    Get-Content -LiteralPath "$root/$folder/Character.json" -Raw -Encoding UTF8|ConvertFrom-Json
}
foreach($name in $views){
    $text=[IO.File]::ReadAllText("$Project/art/eye-001/Lagoon-Variants.genart")
    $text=$text.Replace('"Brow / underside"','"Hair / underside"').Replace('"Fold / arch"','"Coat / seam"').Replace('"Fold / tail"','"Pin / tail"')
    $text=$text.Replace('"Lashes and light"','"Hair"').Replace('"Fine lines"','"Accessories"').Replace('"Lagoon blue"','"Clothes"')
    if($name -eq 'Side'){$text=$text.Replace('node 234 254','node 246 260')}
    [IO.File]::WriteAllText("$source/$name.genart",$text,$utf)
    Copy-Item -LiteralPath "$Project/art/pose-001/Weight-Shift.gasguides" -Destination "$source/$name.gasguides"
    Copy-Item -LiteralPath "$Project/art/eye-001/Amber-Lift.gaslook" -Destination "$source/$name.gaslook"
}
foreach($p in Get-ChildItem -LiteralPath $source.FullName -File){Copy-Item -LiteralPath $p.FullName -Destination $work.FullName}
Invoke-CharacterCheck @('capture','Lagoon study',$source.FullName,"$root/v1")
$v1=Read-CharacterRecord 'v1'
if($v1.version -ne 1 -or $v1.featureViews.Brow.Count -ne 4 -or $v1.featureViews.Hair.Count -ne 4 -or
   $v1.featureViews.Coat.Count -ne 4 -or $v1.featureViews.Pin.Count -ne 4 -or $v1.views.Side.joints.PSObject.Properties.Name.Count -ne 16 -or
   $v1.views.Front.ratios.torso -le 0 -or $v1.views.Front.choices.Count -ne 2 -or $v1.views.Front.features.Brow[0].anchors -ne 5 -or
   $v1.views.Front.preview -ceq $v1.views.Side.preview){throw 'Character definition'}
Invoke-CharacterCheck @('capture','Lagoon study',$source.FullName,"$root/v1") -Reject
$edited=[IO.File]::ReadAllText("$work/Back.genart").Replace('fill #56334A on','fill #AD8651 on')
[IO.File]::WriteAllText("$work/Back.genart",$edited,$utf)
$posed=[IO.File]::ReadAllText("$work/Front.gasguides").Replace('left-wrist 337000','left-wrist 343000')
[IO.File]::WriteAllText("$work/Front.gasguides",$posed,$utf)
$tilted=[IO.File]::ReadAllText("$work/Side.gasguides").Replace('head 471000 118000','head 471000 148000')
[IO.File]::WriteAllText("$work/Side.gasguides",$tilted,$utf)
$delta=(Invoke-CharacterCheck @('compare',"$root/v1",$work.FullName))|ConvertFrom-Json
if($delta.Back.changedIds.Count -ne 1 -or $delta.Back.changedIds[0] -ne 1 -or $delta.Front.movedJoints[0] -ne 'left-wrist' -or
   $delta.Side.changedIds.Count -or !$delta.Front.poseChanged -or $delta.versusFront.Side.levelDriftOverTwoPercent[0] -ne 'head'){throw 'Incorrect differences'}
Invoke-CharacterCheck @('preview',"$root/v1",$work.FullName,"$root/v2",'Brow','56334A','2166AF','ThreeQuarter')
$v2=Read-CharacterRecord 'v2'
if($v2.changes.changed -ne 2 -or $v2.changes.views.Back.preserved[0] -ne 1 -or !$v2.changes.views.ThreeQuarter.excluded -or
   $v2.views.Front.features.Brow[0].color -cne '2166AF' -or $v2.views.Side.features.Brow[0].color -cne '2166AF' -or
   $v2.views.Side.features.Brow[0].bounds[0] -ne $v1.views.Side.features.Brow[0].bounds[0] -or
   $v2.views.Back.features.Brow[0].color -cne 'AD8651' -or $v2.views.ThreeQuarter.drawing -cne $v1.views.ThreeQuarter.drawing -or
   $v2.views.Side.preview -ceq $v1.views.Side.preview -or $v2.views.Front.guides -cne (Get-FileHash "$work/Front.gasguides").Hash){throw 'Shared change lost overrides'}
Invoke-CharacterCheck @('preview',"$root/v1",$work.FullName,"$root/no-change",'Brow','56334A','2166AF','Front','Side','ThreeQuarter') -Reject
Invoke-CharacterCheck @('restore',"$root/v2","$root/v2","$root/wrong") -Reject
Invoke-CharacterCheck @('restore',"$root/v2","$root/v1","$root/v3")
Invoke-CharacterCheck @('verify',"$root/v3")
foreach($name in $views){foreach($suffix in 'genart','gasguides','gaslook','png'){
    if((Get-FileHash "$root/v1/$name.$suffix").Hash -cne (Get-FileHash "$root/v3/$name.$suffix").Hash){throw "Rollback $name $suffix"}
}}
Invoke-CharacterCheck @('expression',"$root/v1","$root/alternate")
$alternate=Read-CharacterRecord 'alternate'
if($alternate.changes.expressions.Count -ne 4 -or $alternate.views.Front.preview -ceq $v1.views.Front.preview -or
   $alternate.views.Front.guides -cne $v1.views.Front.guides -or $alternate.views.Front.look -cne $v1.views.Front.look){throw 'Expression'}
Invoke-CharacterCheck @('expression',"$root/alternate","$root/bad") -Reject
$crop=@('detail',"$root/v1",'Front','220','100','260','135','200',"$root/eye.png")
Invoke-CharacterCheck $crop
Invoke-CharacterCheck $crop -Reject
Invoke-CharacterCheck @('detail',"$root/v1",'Side','0','0','1800','10','100',"$root/bad.png") -Reject
Add-Type -AssemblyName System.Drawing
$sample=[Drawing.Bitmap]::new("$root/eye.png")
try{if($sample.Width -ne 520 -or $sample.Height -ne 270){throw 'Detail crop'}}finally{$sample.Dispose()}
Remove-Item -LiteralPath "$root/eye.png"
Write-Host 'PASS  Four-view expression, unchanged guides, rejected repeat, fresh 200% detail and out-of-page protection.'
$families='Whole','Body','Clothes','Hair','Accessories'
Invoke-CharacterCheck @('planes',"$root/v1",'1700',"$root/p1")
Invoke-CharacterCheck @('planes',"$root/v2",'1700',"$root/p1") -Reject
Invoke-CharacterCheck @('check-planes',"$root/v2","$root/p1") -Reject
$increment=Invoke-CharacterCheck @('planes',"$root/v2",'1700',"$root/p2","$root/v1","$root/p1")
if("$increment" -notlike '*Rendered 6 plates, reused 14.*'){throw "Unexpected reuse $increment"}
Invoke-CharacterCheck @('check-planes',"$root/v2","$root/p2")
$packet=Get-Content "$root/p2/Planes.json" -Raw -Encoding UTF8|ConvertFrom-Json
$view=$packet.views.Front
if($packet.character -cne (Get-FileHash "$root/v2/Character.json").Hash -or $view.axis -ne 800 -or
   [math]::Abs(($view.ground-$view.crown)*$view.metersPerPixel-1.7) -gt 1e-6){throw 'Scale'}
Add-Type -AssemblyName System.Drawing
foreach($family in $families){
    $plate=$view.plates.$family
    $path="$root/p2/Front-$family.png"
    if(!$plate.paths -or (Get-FileHash $path).Hash -cne $plate.sha256){throw "Missing $family"}
    $pic=[Drawing.Bitmap]::new($path)
    try{
        if($pic.Width -ne 1600 -or $pic.Height -ne 1000 -or $pic.GetPixel(0,0).A){throw "Alpha $family"}
        $seen=$false
        for($y=0;$y -lt 1000 -and !$seen;$y+=5){
            for($x=0;$x -lt 1600;$x+=5){if($pic.GetPixel($x,$y).A){$seen=$true;break}}
        }
        if(!$seen){throw "Empty $family"}
    }finally{$pic.Dispose()}
}
$sourcePacket=[IO.File]::ReadAllText("$root/p1/Planes.json")
[IO.File]::WriteAllText("$root/p1/Planes.json",$sourcePacket.Replace('"yaw": 90','"yaw": 92'),$utf)
Invoke-CharacterCheck @('check-planes',"$root/v1","$root/p1") -Reject
[IO.File]::AppendAllText("$root/p2/Side-Hair.png"," ")
Invoke-CharacterCheck @('check-planes',"$root/v2","$root/p2") -Reject
Invoke-CharacterCheck @('planes',"$root/v3",'1700',"$root/bad","$root/v2","$root/p2") -Reject
foreach($package in 'p1','p2'){
    foreach($name in $views){foreach($family in $families){
        Remove-Item -LiteralPath "$root/$package/$name-$family.png"
    }}
    Remove-Item -LiteralPath "$root/$package/Planes.json"
    [IO.Directory]::Delete("$root/$package",$false)
}
Write-Host 'PASS  Measured planes, 20 images, four nonempty transparent families, 14 reused, stale sources, angles and pixels refused.'
# Editing a derived landmark count must invalidate the definition too.
$record=[IO.File]::ReadAllText("$root/v3/Character.json")
[IO.File]::WriteAllText("$root/v3/Character.json",$record.Replace('"objectCount": 184','"objectCount": 182'),$utf)
Invoke-CharacterCheck @('verify',"$root/v3") -Reject
[IO.File]::AppendAllText("$root/v2/Side.genart"," ",$utf)
Invoke-CharacterCheck @('verify',"$root/v2") -Reject
[IO.File]::WriteAllText("$work/Front.gaslook","invalid",$utf)
Invoke-CharacterCheck @('capture','Bad',$work.FullName,"$root/bad") -Reject
if((Test-Path "$root/bad") -or (Test-Path "$root/no-change") -or (Test-Path "$root/wrong")){throw 'Unexpected output'}
Write-Host 'PASS  Character sheet, 4 views, 16 joints, expression, 2 shared edits, local paint, opt-out, stale files, 16 rollback hashes'
# Remove only the fixed files written by this test in its fresh directory.
foreach($folder in 'source','working','v1','v2','v3','alternate'){
    foreach($name in $views){foreach($suffix in 'genart','gasguides','gaslook','png'){
        $leaf="$root/$folder/$name.$suffix"
        if(Test-Path -LiteralPath $leaf){Remove-Item -LiteralPath $leaf}
    }}
    if($folder -in 'v1','v2','v3','alternate'){Remove-Item -LiteralPath "$root/$folder/Character.json"}
    [IO.Directory]::Delete("$root/$folder",$false)
}
[IO.Directory]::Delete($root,$false)
