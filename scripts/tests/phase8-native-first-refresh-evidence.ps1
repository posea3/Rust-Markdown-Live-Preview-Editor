#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo 'scripts/phase8-native-first-refresh-evidence.ps1'
if(Test-Path -LiteralPath $helper){. $helper}
$cases=0
foreach($action in @('selection','edit')){
 $schedule=@(Get-Phase8FirstRefreshSchedule -Action $action)
 $literal=@('control-10kb-baseline','control-10kb-optimized','control-100kb-optimized','control-100kb-baseline','native-0-total-baseline','native-0-total-optimized','native-0-stages-baseline','native-0-stages-optimized','native-1-stages-optimized','native-1-stages-baseline','native-1-total-optimized','native-1-total-baseline')
 if(($schedule.cohort-join '|')-cne ($literal-join '|')-or @($schedule|Where-Object {$_.action-cne $action-or $_.preparation-cne 'indexed'-or $_.anchor_layout-cne 'optimized'-or $_.refresh_reuse-cne 'optimized'}).Count){throw 'First-refresh schedule identity differs'};$cases++
 if(($schedule.samples-join ',')-cne '3,3,3,3,1,1,1,1,1,1,1,1'-or ($schedule.warmups-join ',')-cne '1,1,1,1,0,0,0,0,0,0,0,0'){throw 'First-refresh schedule sample/warmup differs'};$cases++
 function Roots($before=1000,$after=500){foreach($s in $schedule){[pscustomobject]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation=$s.preparation;anchor_layout=$s.anchor_layout;refresh_reuse=$s.refresh_reuse;first_refresh=$s.first_refresh;action=$s.action;block=$s.block;position=$s.position;wall_ms=2000;ui_cpu_ms=$(if($s.first_refresh-ceq 'baseline'){$before}else{$after})}}}
 function Work {
  foreach($s in $schedule|Where-Object role -CEQ stages){
   $hit=$s.first_refresh-ceq 'optimized'-and $action-ceq 'selection'
   foreach($name in @('refresh_build','reservation_rebuild','reservation_reuse','composition_reuse','refresh_unchanged','source_prepare','source_reuse','source_release','source_snapshot','source_check','refresh_projection')){
    $calls=switch($name){refresh_build{[int](-not $hit)} source_prepare{[int](-not $hit)} source_snapshot{[int](-not $hit)} source_reuse{[int]$hit} refresh_projection{[int]$hit} source_check{1} source_release{[int](-not $hit)} reservation_reuse{1} default{0}}
    [pscustomobject]@{cohort=$s.cohort;stage=$name;calls=$calls}
   }
  }
 }
 $v=Get-Phase8FirstRefreshComparison -Action $action -Roots @(Roots) -SourceWork @(Work)
 if(-not $v.accepted-or -not $v.paired_source_path_passed-or $v.source_pairs.Count-ne 2-or $v.pairs.Count-ne 4-or $v.ui_cpu_reduction_percent-ne 50){throw "First-refresh positive gate differs: $action"};$cases++
# A first source-changing refresh prepares once. A later source-stable reveal
# refresh may reuse it while the baseline prepares twice; projection work matches.
$extra=@(Work)
foreach($r in $extra){
 if($r.cohort.EndsWith('-baseline',[StringComparison]::Ordinal)){
  if($r.stage-cin @('refresh_build','source_prepare','source_release','source_snapshot','source_check')){$r.calls=2}
 }else{
  if($r.stage-ceq 'source_check'){$r.calls=2}
  if($action-ceq 'selection'){
   if($r.stage-cin @('source_reuse','refresh_projection')){$r.calls=2}
  }elseif($r.stage-cin @('source_reuse','refresh_projection')){$r.calls=1}
 }
}
$v=Get-Phase8FirstRefreshComparison -Action $action -Roots @(Roots) -SourceWork $extra
if(-not $v.accepted-or -not $v.paired_source_path_passed){throw "First-refresh rejected valid later same-revision reuse: $action"};$cases++

 foreach($case in @('boundary','below-threshold','counter-boundary','counter-below','one-pair-regression','missing-total','missing-stage','duplicate-root','wrong-action','wrong-policy','wrong-refresh','wrong-case','NaN','missing-work','duplicate-work','wrong-work-cohort','wrong-work-stage','negative-work','overflow-work','prepare-hit','reuse-miss','release-miss','snapshot-miss','wrong-check','reservation-rebuild','composition','unequal-projections','reservation-count','unchanged-count')){
  $roots=@(Roots);$work=@(Work);$missing=@();$reject=$false;$want=$false
  switch($case){
   boundary{$roots=@(Roots 1000 $(if($action-ceq 'selection'){900}else{1031.25}));$want=$true}
   below-threshold{$roots=@(Roots 1000 $(if($action-ceq 'selection'){901}else{1031.251}))}
   counter-boundary{$roots=@(Roots 100 68.75);$want=$action-ceq 'edit'}
   counter-below{$roots=@(Roots 100 $(if($action-ceq 'selection'){80}else{131.251}))}
   one-pair-regression{$roots[-2].ui_cpu_ms=1200}
   missing-total{$missing=@($roots[-1].cohort);$roots=$roots[0..10]}
   missing-stage{$missing=@('native-0-stages-baseline');$roots=@($roots|Where-Object cohort -CNE native-0-stages-baseline);$work=@($work|Where-Object cohort -CNE native-0-stages-baseline)}
   duplicate-root{$roots+=,$roots[0];$reject=$true}
   wrong-action{$roots[0].action=$(if($action-ceq 'selection'){'edit'}else{'selection'});$reject=$true}
   wrong-policy{$roots[0].first_refresh='unknown';$reject=$true}
   wrong-refresh{$roots[0].refresh_reuse='baseline';$reject=$true}
   wrong-case{$roots[0].cohort=$roots[0].cohort.ToUpperInvariant();$reject=$true}
   NaN{$roots[0].ui_cpu_ms='NaN';$reject=$true}
   missing-work{$work=$work[1..($work.Count-1)];$reject=$true}
   duplicate-work{$work+=,$work[0];$reject=$true}
   wrong-work-cohort{$work[0].cohort='control-10kb-baseline';$reject=$true}
   wrong-work-stage{$work[0].stage='parse';$reject=$true}
   negative-work{$work[0].calls='-1';$reject=$true}
   overflow-work{$work[0].calls='18446744073709551616';$reject=$true}
   prepare-hit{($work|Where-Object {$_.cohort-ceq 'native-0-stages-optimized'-and $_.stage-ceq 'source_prepare'}).calls=2}
   reuse-miss{($work|Where-Object {$_.cohort-ceq 'native-0-stages-optimized'-and $_.stage-ceq 'source_reuse'}).calls=$(if($action-ceq 'selection'){0}else{1})}
   release-miss{($work|Where-Object {$_.cohort-ceq 'native-0-stages-optimized'-and $_.stage-ceq 'source_release'}).calls=$(if($action-ceq 'selection'){1}else{0})}
   snapshot-miss{($work|Where-Object {$_.cohort-ceq 'native-0-stages-baseline'-and $_.stage-ceq 'source_snapshot'}).calls=0}
   wrong-check{($work|Where-Object {$_.cohort-ceq 'native-0-stages-optimized'-and $_.stage-ceq 'source_check'}).calls=2}
   reservation-rebuild{$work[1].calls=1}
   composition{$work[3].calls=1}
   unequal-projections{($work|Where-Object {$_.cohort-ceq 'native-0-stages-optimized'-and $_.stage-ceq 'refresh_projection'}).calls=2}
   reservation-count{($work|Where-Object {$_.cohort-ceq 'native-0-stages-optimized'-and $_.stage-ceq 'reservation_reuse'}).calls=0}
   unchanged-count{($work|Where-Object {$_.cohort-ceq 'native-0-stages-optimized'-and $_.stage-ceq 'refresh_unchanged'}).calls=1}
  }
  $failure=$null;$v=$null;try{$v=Get-Phase8FirstRefreshComparison -Action $action -Roots $roots -SourceWork $work -Incomplete $missing}catch{$failure=$_.Exception.Message}
  if($reject){if(-not $failure){throw "First-refresh malformed gate accepted: $action/$case"}}elseif($failure-or $v.accepted-ne $want){throw "First-refresh gate differs: $action/$case/$failure"};$cases++
 }
}
function CombinedRunsFixture {
 $ordinal=0;$epoch=[DateTimeOffset]'2026-12-03T00:00:00Z'
 foreach($actionName in @('selection','edit')){foreach($s in (Get-Phase8FirstRefreshSchedule -Action $actionName)){
  $ordinal++;$created=$epoch.AddSeconds(10*$ordinal).ToFileTime()
  [pscustomobject]@{action=$actionName;cohort=$s.cohort;run_id=$ordinal.ToString('x32');pid=(100+$ordinal);capture_started_100ns=[string]($created-10000);creation_100ns=[string]$created;exit_100ns=[string]($created+40000000)}
 }}
}
$runs=@(CombinedRunsFixture)
Assert-Phase8FirstRefreshCombinedRuns -Runs $runs -SelectionEnvironmentHash ('A'*64) -EditEnvironmentHash ('A'*64)|Out-Null;$cases++
$runs[12].pid=$runs[0].pid
Assert-Phase8FirstRefreshCombinedRuns -Runs $runs -SelectionEnvironmentHash ('A'*64) -EditEnvironmentHash ('A'*64)|Out-Null;$cases++
foreach($fault in @('environment','missing','duplicate-run','duplicate-lifetime','process-overlap','capture-overlap','order','action-case','cohort-case','exit','negative','overflow','pid','missing-action')){
 $runs=@(CombinedRunsFixture);$otherHash='A'*64
 switch($fault){
  environment{$otherHash='B'*64} missing{$runs=$runs[0..22]}
  duplicate-run{$runs[12].run_id=$runs[0].run_id}
  duplicate-lifetime{foreach($field in @('pid','creation_100ns','exit_100ns','capture_started_100ns')){$runs[12].$field=$runs[0].$field}}
  process-overlap{$runs[12].creation_100ns=[string]([long]$runs[11].exit_100ns-1);$runs[12].capture_started_100ns=[string]([long]$runs[12].creation_100ns-1);$runs[12].exit_100ns=[string]([long]$runs[12].creation_100ns+40000000)}
  capture-overlap{$runs[12].capture_started_100ns=[string]([long]$runs[11].exit_100ns-1)}
  order{$swap=$runs[12];$runs[12]=$runs[13];$runs[13]=$swap}
  action-case{$runs[12].action='EDIT'} cohort-case{$runs[12].cohort=$runs[12].cohort.ToUpperInvariant()}
  exit{$runs[12].exit_100ns=$runs[12].creation_100ns} negative{$runs[12].creation_100ns='-1'} overflow{$runs[12].exit_100ns='18446744073709551616'} pid{$runs[12].pid=0} missing-action{$runs[12].PSObject.Properties.Remove('action')}
 }
 $failure=$null;try{Assert-Phase8FirstRefreshCombinedRuns -Runs $runs -SelectionEnvironmentHash ('A'*64) -EditEnvironmentHash $otherHash|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*combined*'){throw "Combined first-refresh false acceptance: $fault/$failure"};$cases++
}

Write-Output "PASS: $cases first-refresh action/schedule/time/source-path cases"
