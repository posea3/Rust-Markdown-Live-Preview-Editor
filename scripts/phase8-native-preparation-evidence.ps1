. (Join-Path $PSScriptRoot 'phase8-native-evidence.ps1')
function Get-Phase8PreparationSchedule {
 foreach($row in @(@('10kb','legacy',0),@('10kb','indexed',1),@('100kb','indexed',0),@('100kb','legacy',1))){
  [pscustomobject]@{cohort=('control-'+$row[0]+'-'+$row[1]);fixture=('mixed-'+$row[0]);role='total';preparation=$row[1];samples=3;warmups=1;block=-1;position=$row[2]}
 }
 for($block=0;$block-lt 2;$block++){
  $roles=if($block-eq 0){@('total','stages')}else{@('stages','total')}
  $strategies=if($block-eq 0){@('legacy','indexed')}else{@('indexed','legacy')}
  foreach($role in $roles){for($position=0;$position-lt 2;$position++){
   $strategy=$strategies[$position]
   [pscustomobject]@{cohort="native-$block-$role-$strategy";fixture='mixed-1mb';role=$role;preparation=$strategy;samples=1;warmups=0;block=$block;position=$position}
  }}
 }
}
function Get-Phase8PreparationRawFiles {
 @(Get-Phase8NativeRawFiles -Protocol 2)+@('preparation.csv')
}
function Get-Phase8PreparationToolFiles {
 @(Get-Phase8NativeToolFiles -Protocol 2)+@('scripts/phase8-native-preparation.ps1','scripts/phase8-native-preparation-evidence.ps1','scripts/tests/phase8-native-preparation.ps1','scripts/tests/phase8-native-preparation-evidence.ps1','scripts/tests/phase8-native-preparation-audit.ps1','scripts/tests/support/native-preparation-fixture.ps1','docs/performance/2026-12-02-render-preparation/audit-evidence.ps1','docs/performance/2026-12-02-render-preparation-initial/audit-evidence.ps1')
}
function Get-Phase8PreparationComparison {
 param([object[]]$Roots,[string[]]$Incomplete=@())
 function Number($value){$n=[decimal]0;if([string]$value-cnotmatch '^[0-9]+(?:\.[0-9]+)?$'-or -not [decimal]::TryParse([string]$value,[Globalization.NumberStyles]::Number,[Globalization.CultureInfo]::InvariantCulture,[ref]$n)){throw 'Preparation gate numeric observation differs'};return $n}
 function Median($values){$sorted=@($values|Sort-Object);if(-not $sorted.Count){return [decimal]0};$mid=[int][Math]::Floor($sorted.Count/2);if($sorted.Count%2){return [decimal]$sorted[$mid]};return ([decimal]$sorted[$mid-1]+[decimal]$sorted[$mid])/2}
 $schedule=@(Get-Phase8PreparationSchedule);$expected=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal);foreach($s in $schedule){$expected[$s.cohort]=$s}
 $missing=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($name in $Incomplete){if(-not $expected.ContainsKey($name)-or -not $missing.Add($name)){throw 'Preparation incomplete membership differs'}}
 $observed=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
 foreach($r in $Roots){
  if(-not $expected.ContainsKey($r.cohort)-or $observed.ContainsKey($r.cohort)-or $missing.Contains($r.cohort)){throw 'Preparation gate root membership differs'}
  $s=$expected[$r.cohort]
  foreach($field in @('fixture','role','preparation','block','position')){if([string]$r.$field-cne [string]$s.$field){throw 'Preparation gate schedule/strategy differs'}}
  $wall=Number $r.wall_ms;$cpu=Number $r.ui_cpu_ms
  if($wall-le 0){throw 'Preparation gate wall must be positive'}
  $observed[$r.cohort]=[pscustomobject]@{row=$r;wall=$wall;cpu=$cpu}
 }
 if($observed.Count+$missing.Count-ne $schedule.Count){throw 'Preparation gate undeclared missing roots'}
 $pairs=[Collections.Generic.List[object]]::new()
 for($block=0;$block-lt 2;$block++){foreach($role in @('total','stages')){
  $left="native-$block-$role-legacy";$right="native-$block-$role-indexed"
  if(-not $observed.ContainsKey($left)-or -not $observed.ContainsKey($right)){continue}
  $a=$observed[$left];$b=$observed[$right];$saved=$a.cpu-$b.cpu
  $percent=if($a.cpu-gt 0){$saved*100/$a.cpu}else{[decimal]0}
  $pairs.Add([pscustomobject]@{block=$block;role=$role;legacy_cohort=$left;indexed_cohort=$right;legacy_wall_ms=$a.wall;indexed_wall_ms=$b.wall;legacy_ui_cpu_ms=$a.cpu;indexed_ui_cpu_ms=$b.cpu;ui_cpu_saved_ms=$saved;ui_cpu_reduction_percent=$percent;counter_margin_passed=($saved-gt [decimal]'31.25')})
 }}
 $totals=@($pairs|Where-Object role -CEQ 'total')
 $before=Median $totals.legacy_ui_cpu_ms;$after=Median $totals.indexed_ui_cpu_ms
 $reduction=if($before-gt 0){($before-$after)*100/$before}else{[decimal]0}
 $complete=$missing.Count-eq 0-and $pairs.Count-eq 4
 $margin=$totals.Count-eq 2-and @($totals|Where-Object {-not $_.counter_margin_passed}).Count-eq 0
 [pscustomobject]@{accepted=($complete-and $margin-and $before-gt 0-and $reduction-ge 10);complete=$complete;total_pairs=$totals.Count;counter_margin_ms=[decimal]'31.25';required_ui_reduction_percent=10;median_legacy_ui_cpu_ms=$before;median_indexed_ui_cpu_ms=$after;ui_cpu_reduction_percent=$reduction;paired_counter_margin_passed=$margin;pairs=$pairs.ToArray()}
}
