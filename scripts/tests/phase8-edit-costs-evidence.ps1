#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo scripts/phase8-edit-costs-evidence.ps1
if(Test-Path -LiteralPath $helper){. $helper}
# Literal independent schedule; do not generate test expectations with production.
$names=@('control-10kb-baseline','control-10kb-optimized','control-100kb-optimized','control-100kb-baseline','edit-0-total-baseline','edit-0-total-optimized','edit-0-stages-baseline','edit-0-stages-optimized','edit-1-stages-optimized','edit-1-stages-baseline','edit-1-total-optimized','edit-1-total-baseline')
$schedule=@(Get-Phase8EditCostSchedule)
if(($schedule.cohort-join ',')-cne ($names-join ',')-or ($schedule.samples-join ',')-cne '3,3,3,3,1,1,1,1,1,1,1,1'-or ($schedule.warmups-join ',')-cne '1,1,1,1,0,0,0,0,0,0,0,0'){throw 'Literal edit-cost schedule differs'}
function GateFixture {
 foreach($kind in @('cpu','allocation')){
  for($i=0;$i-lt 12;$i++){
   $policy=if($names[$i]-like '*-baseline'){'baseline'}else{'optimized'}
   $fixture=if($i-lt 2){'mixed-10kb'}elseif($i-lt 4){'mixed-100kb'}else{'mixed-1mb'}
   $role=if($names[$i]-like '*-stages-*'){'stages'}else{'total'}
   [pscustomobject]@{cohort=$names[$i];measurement=$kind;policy=$policy;fixture=$fixture;role=$role;process_ns=$(if($policy-ceq 'baseline'){200000000}else{180000000});wall_ns=300000000;requests=$(if($policy-ceq 'baseline'){1100}else{720});bytes_allocated=$(if($policy-ceq 'baseline'){2000000}else{1000000});source_calls=5;source_input_bytes=$(if($i-lt 2){50005}elseif($i-lt 4){500005}else{5000005});source_chunks=50;semantics='123|456|789|100|20';projection_capacity=500;stop_capacity=$(if($policy-ceq 'baseline'){1024}else{800});widget_heap_bytes=$(if($policy-ceq 'baseline'){1000}else{800});display_capacity=500}
  }
 }
}
$roots=@(GateFixture);$r=Get-Phase8EditCostComparison $roots
if(-not $r.optimization_accepted-or $r.cpu_speedup_claim-or $r.total_pairs.Count-ne 2-or $r.median_baseline_cpu_ms-ne 200-or $r.median_optimized_cpu_ms-ne 180){throw 'Literal allocation improvement/CPU non-regression verdict differs'}
$cases=2
foreach($fault in @('missing','duplicate','kind','cohort','policy','fixture','role','nan','negative','overflow','work','semantics','semantics-control-both','semantics-role-both','cpu-build-pooled')){
 $bad=($roots|ConvertTo-Json -Depth 5)|ConvertFrom-Json -AsHashtable
 switch($fault){missing{$bad=$bad[0..22]}duplicate{$bad[23]=$bad[22]}kind{$bad[0].measurement='mixed'}cohort{$bad[0].cohort='unknown'}policy{$bad[0].policy='optimized'}fixture{$bad[0].fixture='mixed-1mb'}role{$bad[0].role='stages'}nan{$bad[0].process_ns='NaN'}negative{$bad[0].requests=-1}overflow{$bad[0].bytes_allocated='9223372036854775808'}work{$bad[5].source_input_bytes=1}semantics{$bad[5].semantics='different'}cpu-build-pooled{$bad[0].measurement='allocation'}}
 if($fault-ceq 'semantics-control-both'){foreach($i in @(1,13)){$bad[$i].semantics='different'}}
 if($fault-ceq 'semantics-role-both'){foreach($i in @(6,7,18,19)){$bad[$i].semantics='different'}}
 $failure=$null;try{Get-Phase8EditCostComparison $bad|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Gate mutation accepted/unrelated error: $fault / $failure"};$cases++
}
foreach($fault in @('cpu-pair','cpu-median','requests','bytes','stops','widgets','projection','display')){
 $bad=($roots|ConvertTo-Json -Depth 5)|ConvertFrom-Json -AsHashtable
 switch($fault){
  cpu-pair{$bad[5].process_ns=231250001}cpu-median{$bad[5].process_ns=250000000;$bad[10].process_ns=250000000}
  requests{$bad[17].requests=1100}bytes{$bad[17].bytes_allocated=2000000}stops{$bad[17].stop_capacity=1025}widgets{$bad[17].widget_heap_bytes=1001}projection{$bad[17].projection_capacity=501}display{$bad[17].display_capacity=501}
 }
 if((Get-Phase8EditCostComparison $bad).optimization_accepted){throw "Regression accepted: $fault"};$cases++
}
$boundary=($roots|ConvertTo-Json -Depth 5)|ConvertFrom-Json -AsHashtable
foreach($i in @(5,10)){$boundary[$i].process_ns=231250000}
if(-not (Get-Phase8EditCostComparison $boundary).optimization_accepted){throw 'Inclusive CPU non-regression boundary rejected'};$cases++
foreach($i in @(5,10)){$boundary[$i].process_ns=168750000}
if((Get-Phase8EditCostComparison $boundary).cpu_speedup_claim){throw 'Strict CPU resolution boundary accepted'};$cases++
foreach($i in @(5,10)){$boundary[$i].process_ns=160000000}
if(-not (Get-Phase8EditCostComparison $boundary).cpu_speedup_claim){throw 'Literal strict CPU speedup rejected'};$cases++
Write-Output "PASS: $cases edit-cost schedule/allocation/capacity/CPU gate cases"
