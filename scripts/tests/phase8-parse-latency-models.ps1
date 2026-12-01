#Requires -Version 7.0
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'phase8-parse-latency-models.ps1')
$a=[pscustomobject]@{fixture='mixed-1mb';source_bytes='1000001';source_digest='18446744073709551615';syntax_digest='123';node_bytes='48';root_children='100'}
Assert-Phase8LatencyIdentity $a ($a|Select-Object *)
$cases=1
foreach($field in @('fixture','source_bytes','source_digest','syntax_digest','node_bytes','root_children')){
 $b=$a|Select-Object *;$b.$field='changed';$failed=$false;try{Assert-Phase8LatencyIdentity $a $b}catch{$failed=$true}
 if(-not $failed){throw "Identity drift accepted: $field"};$cases++
}
$expected=@(Get-Phase8LatencySchedule)
if($expected.Count-ne 107-or @($expected|Where-Object experiment -CEQ factorial).Count-ne 50){throw 'Schedule inventory differs'}
Assert-Phase8LatencySchedule $expected;$cases++
foreach($case in @('missing','duplicate','order','samples','position')){
 $rows=@($expected|ForEach-Object {$_|Select-Object *})
 switch($case){missing{$rows=$rows[1..($rows.Count-1)]}duplicate{$rows[1]=$rows[0]}order{$swap=$rows[0];$rows[0]=$rows[1];$rows[1]=$swap}samples{$rows[0].samples++}position{$rows[0].position++}}
 $failed=$false;try{Assert-Phase8LatencySchedule $rows}catch{$failed=$true};if(-not $failed){throw "Schedule drift accepted: $case"};$cases++
}
if((Get-Phase8LatencyWaitBound 4000000000 '1500' $true)-ne 2468.75){throw 'Counter-relative wait bound differs'};$cases++
if($null-ne (Get-Phase8LatencyWaitBound 4000000000 '' $false)){throw 'Missing CPU observation fabricated'};$cases++
$failed=$false;try{$null=Get-Phase8LatencyWaitBound 100 'NaN' $true}catch{$failed=$true};if(-not $failed){throw 'Invalid CPU observation accepted'};$cases++
Write-Output "PASS: $cases latency identity/schedule models"
