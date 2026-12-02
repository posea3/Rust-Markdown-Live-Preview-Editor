#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo 'scripts/phase8-native-preparation-evidence.ps1'
if(Test-Path $helper){. $helper}
function Reject($action){$failure=$null;try{& $action|Out-Null}catch{$failure=$_.Exception.Message};if(-not $failure-or $failure-notlike '*Preparation*'){throw "Preparation model expected rejection: $failure"}}
$schedule=@(Get-Phase8PreparationSchedule)
$names=@('control-10kb-legacy','control-10kb-indexed','control-100kb-indexed','control-100kb-legacy','native-0-total-legacy','native-0-total-indexed','native-0-stages-legacy','native-0-stages-indexed','native-1-stages-indexed','native-1-stages-legacy','native-1-total-indexed','native-1-total-legacy')
if(($schedule.cohort-join '|')-cne ($names-join '|')){throw 'Preparation balanced schedule differs'}
foreach($row in $schedule){$small=$row.fixture-cne 'mixed-1mb';if($row.samples-ne $(if($small){3}else{1})-or $row.warmups-ne $(if($small){1}else{0})){throw 'Preparation sample context differs'}}
$cases=1
function Roots {
 @(foreach($row in $schedule){
  $before=if($row.block-eq 1){1200}else{1000};$cpu=if($row.preparation-ceq 'indexed'){$before*0.9}else{$before}
  if($row.fixture-cne 'mixed-1mb'){$cpu=0}
  [pscustomobject]@{cohort=$row.cohort;fixture=$row.fixture;role=$row.role;preparation=$row.preparation;block=$row.block;position=$row.position;wall_ms=($cpu+100);ui_cpu_ms=$cpu}
 })
}
$roots=Roots;$v=Get-Phase8PreparationComparison -Roots $roots
if(-not $v.accepted-or $v.pairs.Count-ne 4-or $v.median_legacy_ui_cpu_ms-ne 1100-or $v.median_indexed_ui_cpu_ms-ne 990-or $v.ui_cpu_reduction_percent-ne 10){throw 'Preparation literal acceptance/median/units differ'};$cases++
foreach($case in @('below-gate','slower-pair','counter-margin','incomplete','duplicate','strategy','cohort-case','nan','negative')){
 $roots=Roots
 switch($case){
  below-gate{foreach($r in $roots){if($r.preparation-ceq 'indexed'){$r.ui_cpu_ms=[decimal]$r.ui_cpu_ms+1}}}
  slower-pair{@($roots|Where-Object cohort -CEQ 'native-0-total-indexed')[0].ui_cpu_ms=1010;@($roots|Where-Object cohort -CEQ 'native-1-total-indexed')[0].ui_cpu_ms=500}
  counter-margin{foreach($r in $roots){if($r.fixture-ceq 'mixed-1mb'){$r.ui_cpu_ms=if($r.preparation-ceq 'legacy'){100}else{70}}}}
  incomplete{$roots=@($roots|Where-Object cohort -CNE 'native-0-total-legacy')}
  duplicate{$roots+=,$roots[-1]}
  strategy{$roots[0].preparation='indexed'}
  cohort-case{$roots[4].cohort=$roots[4].cohort.ToUpperInvariant()}
  nan{$roots[4].ui_cpu_ms='NaN'}
  negative{$roots[4].ui_cpu_ms=-1}
 }
 if($case-in @('duplicate','strategy','cohort-case','nan','negative')){Reject {Get-Phase8PreparationComparison -Roots $roots}}
 else{
  $v=if($case-ceq 'incomplete'){Get-Phase8PreparationComparison -Roots $roots -Incomplete @('native-0-total-legacy')}else{Get-Phase8PreparationComparison -Roots $roots}
  if($v.accepted){throw "Preparation invalid gate accepted: $case"}
 }
 $cases++
}
Write-Output "PASS: $cases preparation schedule/acceptance models"
