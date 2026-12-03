#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo 'scripts/phase8-native-refresh-reuse-evidence.ps1';if(Test-Path -LiteralPath $helper){. $helper}
$schedule=@(Get-Phase8RefreshReuseSchedule)
$literal=@(
 'control-10kb-baseline|mixed-10kb|total|baseline|3|1|-1|0',
 'control-10kb-optimized|mixed-10kb|total|optimized|3|1|-1|1',
 'control-100kb-optimized|mixed-100kb|total|optimized|3|1|-1|0',
 'control-100kb-baseline|mixed-100kb|total|baseline|3|1|-1|1',
 'native-0-total-baseline|mixed-1mb|total|baseline|1|0|0|0',
 'native-0-total-optimized|mixed-1mb|total|optimized|1|0|0|1',
 'native-0-stages-baseline|mixed-1mb|stages|baseline|1|0|0|0',
 'native-0-stages-optimized|mixed-1mb|stages|optimized|1|0|0|1',
 'native-1-stages-optimized|mixed-1mb|stages|optimized|1|0|1|0',
 'native-1-stages-baseline|mixed-1mb|stages|baseline|1|0|1|1',
 'native-1-total-optimized|mixed-1mb|total|optimized|1|0|1|0',
 'native-1-total-baseline|mixed-1mb|total|baseline|1|0|1|1'
)
$actual=@($schedule|ForEach-Object {@($_.cohort,$_.fixture,$_.role,$_.refresh_reuse,$_.samples,$_.warmups,$_.block,$_.position)-join '|'})
if(($actual-join "`n")-cne ($literal-join "`n")-or @($schedule|Where-Object {$_.preparation-cne 'indexed'-or $_.anchor_layout-cne 'optimized'}).Count){throw 'Refresh counterbalanced schedule differs'}
function Roots($baseline=1000,$optimized=500){foreach($s in $schedule){[pscustomobject]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation=$s.preparation;anchor_layout=$s.anchor_layout;refresh_reuse=$s.refresh_reuse;block=$s.block;position=$s.position;wall_ms=2000;ui_cpu_ms=$(if($s.refresh_reuse-ceq 'baseline'){$baseline}else{$optimized})}}}
function Work {
 foreach($s in $schedule|Where-Object role -CEQ stages){
  foreach($stage in @('refresh_build','reservation_rebuild','reservation_reuse','composition_reuse','refresh_unchanged')){
   $calls=if($stage-ceq 'refresh_build'){1}elseif($stage-ceq 'reservation_rebuild'){[int]($s.refresh_reuse-ceq 'baseline')}elseif($stage-ceq 'reservation_reuse'){[int]($s.refresh_reuse-ceq 'optimized')}else{0}
   [pscustomobject]@{cohort=$s.cohort;stage=$stage;calls=$calls}
  }
 }
}
$cases=1;$result=Get-Phase8RefreshReuseComparison -Roots @(Roots) -RefreshWork @(Work)
if(-not $result.accepted-or $result.ui_cpu_reduction_percent-ne 50-or $result.total_pairs-ne 2-or $result.pairs.Count-ne 4-or -not $result.paired_reuse_path_passed-or $result.reuse_pairs.Count-ne 2){throw 'Refresh literal acceptance differs'};$cases++
foreach($case in @('below-threshold','boundary','counter-margin','wrong-pair','incomplete-total','incomplete-stage','duplicate-root','case-alias','preparation','anchors','policy','NaN','no-reservation-path','mismatched-builds','mismatched-reservations','composition','opposite-branch','missing-work','duplicate-work','wrong-work-cohort','wrong-work-stage','negative-work','overflow-work')){
 $roots=@(Roots);$work=@(Work);$missing=@();$reject=$false;$want=$false
 switch($case){
  below-threshold{$roots=@(Roots 1000 901)}
  boundary{$roots=@(Roots 1000 900);$want=$true}
  counter-margin{$roots=@(Roots 100 80)}
  wrong-pair{$roots[-2].ui_cpu_ms=1200}
  incomplete-total{$missing=@($roots[-1].cohort);$roots=$roots[0..($roots.Count-2)]}
  incomplete-stage{$missing=@('native-0-stages-baseline');$roots=@($roots|Where-Object cohort -CNE native-0-stages-baseline);$work=@($work|Where-Object cohort -CNE native-0-stages-baseline)}
  duplicate-root{$roots+=,$roots[0];$reject=$true}
  case-alias{$roots[0].cohort=$roots[0].cohort.ToUpperInvariant();$reject=$true}
  preparation{$roots[0].preparation='legacy';$reject=$true}
  anchors{$roots[0].anchor_layout='baseline';$reject=$true}
  policy{$roots[0].refresh_reuse='wrong';$reject=$true}
  NaN{$roots[0].ui_cpu_ms='NaN';$reject=$true}
  no-reservation-path{foreach($r in $work){if($r.stage-ceq 'reservation_rebuild'-or $r.stage-ceq 'reservation_reuse'){$r.calls=0}}}
  mismatched-builds{$work[5].calls=2}
  mismatched-reservations{$work[7].calls=2}
  composition{$work[3].calls=1;$work[8].calls=1}
  opposite-branch{$work[2].calls=1}
  missing-work{$work=$work[1..($work.Count-1)];$reject=$true}
  duplicate-work{$work+=,$work[0];$reject=$true}
  wrong-work-cohort{$work[0].cohort='control-10kb-baseline';$reject=$true}
  wrong-work-stage{$work[0].stage='unknown';$reject=$true}
  negative-work{$work[0].calls='-1';$reject=$true}
  overflow-work{$work[0].calls='18446744073709551616';$reject=$true}
 }
 $message=$null;$r=$null;try{$r=Get-Phase8RefreshReuseComparison -Roots $roots -RefreshWork $work -Incomplete $missing}catch{$message=$_.Exception.Message}
 if($reject){if(-not $message){throw "Refresh invalid gate input accepted: $case"}}elseif($message-or $r.accepted-ne $want){throw "Refresh gate differs: $case/$message"};$cases++
}
$intervals=@(
 [pscustomobject]@{seq=2;parent=1;root=1;kind='sample';sample=0;stage='live_refresh';wall_ns=10000000;ui_cpu_ns=8000000},
 [pscustomobject]@{seq=3;parent=2;root=1;kind='sample';sample=0;stage='parse';wall_ns=3000000;ui_cpu_ns=2000000},
 [pscustomobject]@{seq=4;parent=2;root=1;kind='sample';sample=0;stage='projection';wall_ns=2000000;ui_cpu_ns=1000000},
 [pscustomobject]@{seq=5;parent=2;root=1;kind='sample';sample=0;stage='caret_stops';wall_ns=1000000;ui_cpu_ns=0},
 [pscustomobject]@{seq=6;parent=2;root=1;kind='sample';sample=0;stage='overlay_build';wall_ns=1000000;ui_cpu_ns=0},
 [pscustomobject]@{seq=7;parent=1;root=1;kind='sample';sample=0;stage='live_refresh';wall_ns=2000000;ui_cpu_ns=0},
 [pscustomobject]@{seq=8;parent=7;root=1;kind='sample';sample=0;stage='overlay_build';wall_ns=1000000;ui_cpu_ns=0},
 [pscustomobject]@{seq=10;parent=9;root=9;kind='startup';sample=0;stage='live_refresh';wall_ns=1000000;ui_cpu_ns=0}
)
$breakdown=@(Get-Phase8RefreshReuseBreakdown -Intervals $intervals)
if($breakdown.Count-ne 3-or $breakdown[0].refresh_ordinal-ne 1-or $breakdown[0].wall_ms-ne 10-or $breakdown[0].ui_cpu_ms-ne 8-or $breakdown[0].parse_scopes-ne 1-or $breakdown[0].parse_ui_cpu_ms-ne 2-or $breakdown[0].projection_ui_cpu_ms-ne 1-or $breakdown[0].caret_stops_ui_cpu_ms-ne 0-or $breakdown[1].refresh_ordinal-ne 2-or $breakdown[1].parse_scopes-ne 0-or $breakdown[1].overlay_build_scopes-ne 1-or $breakdown[2].refresh_ordinal-ne 1){throw 'Refresh per-root ordinal/child attribution differs'};$cases++
Write-Output "PASS: $cases refresh reuse schedule/time/path/breakdown cases"
