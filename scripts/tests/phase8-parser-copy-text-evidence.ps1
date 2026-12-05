#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-parser-copy-text-evidence.ps1)
$prefix=Join-Path $repo docs/performance/2026-12-06-parser-storage
$roots=@(foreach($kind in 'cpu','allocation'){foreach($r in Import-Csv ($prefix+'-'+$kind+'/roots.csv')){if($r.policy-ceq 'optimized'){$r.policy='baseline';$r.cohort=$r.cohort.Replace('-optimized','-baseline')}else{$r.policy='optimized';$r.cohort=$r.cohort.Replace('-baseline','-optimized')};$r}})
Assert-Phase8ParserCopyTextBaseline $roots;$cases=1
$stages=@(Import-Csv ($prefix+'-allocation/stages.csv')|Where-Object policy -CEQ optimized)
foreach($group in $stages|Group-Object cohort){$first=$group.Group[0];Assert-Phase8ParserCopyTextBaselineOccurrence $group.Group $group.Name.Replace('-optimized','-baseline') $first.fixture $first.role;$cases++}
$control=@($stages|Where-Object cohort -CEQ control-10kb-optimized)
foreach($fault in 'sample','warmup','duplicate','missing','bytes'){
 $bad=($control|ConvertTo-Json)|ConvertFrom-Json -AsHashtable
 $sample=@($bad|Where-Object {$_.stage-ceq 'edit_total'-and $_.kind-ceq 'sample'-and $_.sample-eq '0'})[0]
 $warmup=@($bad|Where-Object {$_.stage-ceq 'edit_total'-and $_.kind-ceq 'warmup'})[0]
 switch($fault){sample{$sample.allocations=[string]([long]$sample.allocations+1)}warmup{$warmup.allocations=[string]([long]$warmup.allocations+1)}duplicate{$bad+=@($sample)}missing{$bad=@($bad|Where-Object {-not ($_.stage-ceq 'edit_total'-and $_.kind-ceq 'warmup')})}bytes{$sample.bytes_allocated=[string]([long]$sample.bytes_allocated+1)}}
 $failure=$null;try{Assert-Phase8ParserCopyTextBaselineOccurrence $bad control-10kb-baseline mixed-10kb total}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Parser copy baseline occurrence mutation accepted: $fault"};$cases++
}
$baselineCases=$cases
. (Join-Path $PSScriptRoot phase8-edit-costs-evidence.ps1)
$cases=$baselineCases
$model=@(GateFixture|ForEach-Object {
 $_|Add-Member owner_queries 40;$_|Add-Member reveal_groups 25
 $_|Add-Member inline_groups 15;$_|Add-Member reveal_slots 25;$_|Add-Member reveal_heap_bytes 1300
 $_|Add-Member parse_events 300;$_|Add-Member parse_nodes 200
 $_|Add-Member scan_candidates 100;$_|Add-Member scan_accepted 80;$_|Add-Member scan_match_slots 80
 $_|Add-Member extension_heap_bytes 8000
 if($_.measurement-ceq 'cpu'-and $_.policy-ceq 'optimized'){$_.process_ns=100000000};$_
})
$result=Get-Phase8EditCostComparison $model -Protocol 5
if($result.cpu_speedup_claim){throw 'Parser copy adapted baseline alone established a PR40 CPU speedup'};$cases++
"PASS: $cases parser copy exact PR40 baseline/cohort/sample/warmup/CPU-claim cases"
