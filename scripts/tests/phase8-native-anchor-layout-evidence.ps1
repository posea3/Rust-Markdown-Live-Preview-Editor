#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo 'scripts/phase8-native-anchor-layout-evidence.ps1';if(Test-Path $helper){. $helper}
$schedule=@(Get-Phase8AnchorLayoutSchedule)
$literal=@('control-10kb-baseline','control-10kb-optimized','control-100kb-optimized','control-100kb-baseline','native-0-total-baseline','native-0-total-optimized','native-0-stages-baseline','native-0-stages-optimized','native-1-stages-optimized','native-1-stages-baseline','native-1-total-optimized','native-1-total-baseline')
if(($schedule.cohort-join '|')-cne ($literal-join '|')-or @($schedule|Where-Object preparation -CNE indexed).Count){throw 'Anchor balanced schedule differs'}
function Roots($baseline=1000,$optimized=500){foreach($s in $schedule){[pscustomobject]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation=$s.preparation;anchor_layout=$s.anchor_layout;block=$s.block;position=$s.position;wall_ms=2000;ui_cpu_ms=$(if($s.anchor_layout-ceq 'baseline'){$baseline}else{$optimized})}}}
$cases=1;$result=Get-Phase8AnchorLayoutComparison -Roots @(Roots)
if(-not $result.accepted-or $result.ui_cpu_reduction_percent-ne 50-or $result.total_pairs-ne 2-or $result.pairs.Count-ne 4){throw 'Anchor literal positive gate differs'};$cases++
foreach($case in @('below-threshold','boundary','wrong-pair','counter-margin','incomplete','duplicate','case-alias','preparation','policy','NaN')){
 $roots=@(Roots);$missing=@();$reject=$false;$want=$false
 switch($case){
  below-threshold{$roots=@(Roots 1000 901)}
  boundary{$roots=@(Roots 1000 900);$want=$true}
  wrong-pair{$roots[-2].ui_cpu_ms=1200}
  counter-margin{$roots=@(Roots 100 80)}
  incomplete{$missing=@($roots[-1].cohort);$roots=$roots[0..($roots.Count-2)]}
  duplicate{$roots+=,$roots[0];$reject=$true}
  case-alias{$roots[0].cohort=$roots[0].cohort.ToUpperInvariant();$reject=$true}
  preparation{$roots[0].preparation='legacy';$reject=$true}
  policy{$roots[0].anchor_layout='wrong';$reject=$true}
  NaN{$roots[0].ui_cpu_ms='NaN';$reject=$true}
 }
 $message=$null;$r=$null;try{$r=Get-Phase8AnchorLayoutComparison -Roots $roots -Incomplete $missing}catch{$message=$_.Exception.Message}
 if($reject){if(-not $message){throw "Anchor invalid gate input accepted: $case"}}elseif($message-or $r.accepted-ne $want){throw "Anchor gate differs: $case/$message"};$cases++
}
Write-Output "PASS: $cases anchor-layout schedule/gate cases"
