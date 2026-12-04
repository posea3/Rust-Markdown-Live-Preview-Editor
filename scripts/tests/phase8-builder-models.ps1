#Requires -Version 7.0
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'phase8-builder-models.ps1')
function Stats($allocated,$freed=0){return [pscustomobject]@{allocations=3;deallocations=0;reallocations=0;bytes_allocated=$allocated;bytes_deallocated=$freed;bytes_reallocated=0}}
$a=[pscustomobject]@{nodes=8;child_slots=12;node_bytes=48;metadata_nodes=0;metadata_bytes=88;metadata_heap_bytes=0}
$b=$a|Select-Object *;$b.child_slots=8
$ca=Stats 576;$cb=Stats 384;$oa=Stats 1000 424;$ob=Stats 808 424
$sa=Stats 0;$sa.allocations=0;$sa|Add-Member output_capacity 0
$sb=$sa|Select-Object *
if((Test-Phase8BuilderRetention $a $b $oa $ob $ca $cb $sa $sb)-ne 192){throw 'Valid capacity saving rejected'}
$cases=1
foreach($case in @('child','outer','retained','layout','strings')){
 $nextB=$b|Select-Object *;$nextC=$cb|Select-Object *;$nextO=$ob|Select-Object *;$nextS=$sb|Select-Object *
 switch($case){child{$nextC.bytes_allocated++}outer{$nextO.reallocations++}retained{$nextO.bytes_deallocated++}layout{$nextB.node_bytes++}strings{$nextS.output_capacity++}}
 $failed=$false;try{$null=Test-Phase8BuilderRetention $a $nextB $oa $nextO $ca $nextC $sa $nextS}catch{$failed=$true}
 if(-not $failed){throw "Invalid model accepted: $case"};$cases++
}
Write-Output "PASS: $cases builder request/capacity models"
