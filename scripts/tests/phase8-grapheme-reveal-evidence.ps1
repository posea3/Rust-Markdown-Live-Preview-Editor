#Requires -Version 7.3
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot phase8-edit-costs-evidence.ps1)
$roots=@(GateFixture|ForEach-Object {
 $_|Add-Member reveal_heap_bytes $(if($_.policy-ceq 'baseline'){1000}else{700})
 $_|Add-Member owner_queries 40;$_|Add-Member reveal_groups 25;$_
})
if(-not (Get-Phase8EditCostComparison $roots -Protocol 2).optimization_accepted){throw 'V2 literal improvement rejected'}
$cases=1
foreach($fault in @('negative','missing','query','groups','retained')){
 $bad=($roots|ConvertTo-Json -Depth 6)|ConvertFrom-Json -AsHashtable
 switch($fault){negative{$bad[0].reveal_heap_bytes=-1}missing{$bad[0].Remove('reveal_heap_bytes')}query{$bad[5].owner_queries++}groups{$bad[5].reveal_groups++}retained{$bad[17].reveal_heap_bytes=1001}}
 $failed=$false
 try{$r=Get-Phase8EditCostComparison $bad -Protocol 2;if($fault-ceq 'retained'){$failed=-not $r.optimization_accepted}}catch{if($_.Exception.Message-notlike '*Edit-cost*'){throw};$failed=$true}
 if(-not $failed){throw "V2 malformed/regressed evidence accepted: $fault"};$cases++
}
Write-Output "PASS: $cases grapheme reveal capacity/work acceptance cases"
