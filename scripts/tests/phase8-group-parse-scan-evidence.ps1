#Requires -Version 7.3
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot phase8-edit-costs-evidence.ps1)
$roots=@(GateFixture|ForEach-Object {
 $baseline=$_.policy-ceq 'baseline'
 $_|Add-Member owner_queries 40;$_|Add-Member reveal_groups 25
 $_|Add-Member inline_groups $(if($baseline){0}else{15});$_|Add-Member reveal_slots $(if($baseline){40}else{25})
 $_|Add-Member reveal_heap_bytes $(if($baseline){1480}else{1300})
 $_|Add-Member parse_events 300;$_|Add-Member parse_nodes 200
 $_|Add-Member scan_candidates 100;$_|Add-Member scan_accepted 80
 $_|Add-Member scan_match_slots $(if($baseline){128}else{80})
 $_|Add-Member extension_heap_bytes $(if($baseline){10000}else{8000});$_
})
$r=Get-Phase8EditCostComparison $roots -Protocol 3
if(-not $r.optimization_accepted-or $r.cpu_speedup_claim){throw 'V3 literal accepted/no-speedup verdict differs'}
$cases=1
foreach($fault in @('work','epoch-size','zero-events','zero-heap','inline-policy','inline-sum','md-heap-min','extension-regression')){
 $bad=($roots|ConvertTo-Json -Depth 6)|ConvertFrom-Json -AsHashtable
 switch($fault){work{$bad[5].parse_nodes++}'epoch-size'{$bad[5].parse_nodes=301}'zero-events'{$bad[0].parse_events=0}'zero-heap'{$bad[5].reveal_heap_bytes=0}'inline-policy'{$bad[0].inline_groups=1}'inline-sum'{$bad[5].inline_groups++}'md-heap-min'{$bad[5].extension_heap_bytes=1}'extension-regression'{$bad[17].extension_heap_bytes=10001}}
 $failed=$false;try{$r=Get-Phase8EditCostComparison $bad -Protocol 3;if($fault-ceq 'extension-regression'){$failed=-not $r.optimization_accepted}}catch{if($_.Exception.Message-notlike '*Edit-cost*'){throw};$failed=$true}
 if(-not $failed){throw "V3 malformed/regressed root accepted: $fault"};$cases++
}
Write-Output "PASS: $cases group parse scan retained/work acceptance cases"
