. (Join-Path $PSScriptRoot 'phase8-native-preparation-evidence.ps1')
. (Join-Path $PSScriptRoot 'phase8-native-anchor-layout.ps1')
function Get-Phase8AnchorLayoutSchedule {
 foreach($row in @(@('10kb','baseline',0),@('10kb','optimized',1),@('100kb','optimized',0),@('100kb','baseline',1))){
  [pscustomobject]@{cohort=('control-'+$row[0]+'-'+$row[1]);fixture=('mixed-'+$row[0]);role='total';preparation='indexed';anchor_layout=$row[1];samples=3;warmups=1;block=-1;position=$row[2]}
 }
 for($block=0;$block-lt 2;$block++){
  $roles=if($block-eq 0){@('total','stages')}else{@('stages','total')};$policies=if($block-eq 0){@('baseline','optimized')}else{@('optimized','baseline')}
  foreach($role in $roles){for($position=0;$position-lt 2;$position++){$policy=$policies[$position];[pscustomobject]@{cohort="native-$block-$role-$policy";fixture='mixed-1mb';role=$role;preparation='indexed';anchor_layout=$policy;samples=1;warmups=0;block=$block;position=$position}}}
 }
}
function Get-Phase8AnchorLayoutRawFiles { @(Get-Phase8PreparationRawFiles) }
function Get-Phase8AnchorLayoutToolFiles {
 @(Get-Phase8PreparationToolFiles)+@('scripts/phase8-native-anchor-layout.ps1','scripts/phase8-native-anchor-layout-evidence.ps1','scripts/tests/phase8-native-anchor-layout.ps1','scripts/tests/phase8-native-anchor-layout-evidence.ps1','scripts/tests/phase8-native-anchor-layout-audit.ps1','scripts/tests/support/native-anchor-layout-fixture.ps1','docs/performance/2026-12-03-anchor-layout/audit-evidence.ps1')
}
function Get-Phase8AnchorLayoutComparison {
 param([object[]]$Roots,[string[]]$Incomplete=@())
 Get-Phase8NativeMatchedTimeComparison -Roots $Roots -Incomplete $Incomplete -Schedule @(Get-Phase8AnchorLayoutSchedule) -IdentityFields @('fixture','role','preparation','anchor_layout','block','position')
}
function Get-Phase8NativeMatchedTimeComparison {
 param([object[]]$Roots,[string[]]$Incomplete,[object[]]$Schedule,[string[]]$IdentityFields)
 function Number($value){$n=[decimal]0;if([string]$value-cnotmatch '^[0-9]+(?:\.[0-9]+)?$'-or -not [decimal]::TryParse([string]$value,[Globalization.NumberStyles]::Number,[Globalization.CultureInfo]::InvariantCulture,[ref]$n)){throw 'Anchor gate numeric observation differs'};return $n}
 function Median($values){$s=@($values|Sort-Object);if(-not $s.Count){return [decimal]0};$mid=[int][Math]::Floor($s.Count/2);if($s.Count%2){return [decimal]$s[$mid]};return ([decimal]$s[$mid-1]+[decimal]$s[$mid])/2}
 $expected=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal);foreach($s in $Schedule){$expected[$s.cohort]=$s}
 $missing=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);foreach($name in $Incomplete){if(-not $expected.ContainsKey($name)-or -not $missing.Add($name)){throw 'Anchor incomplete membership differs'}}
 $observed=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
 foreach($r in $Roots){
  if(-not $expected.ContainsKey($r.cohort)-or $observed.ContainsKey($r.cohort)-or $missing.Contains($r.cohort)){throw 'Anchor root membership differs'}
  $s=$expected[$r.cohort];foreach($field in $IdentityFields){if([string]$r.$field-cne [string]$s.$field){throw 'Anchor schedule/policy differs'}}
  $wall=Number $r.wall_ms;$cpu=Number $r.ui_cpu_ms;if($wall-le 0){throw 'Anchor gate wall must be positive'};$observed[$r.cohort]=[pscustomobject]@{wall=$wall;cpu=$cpu}
 }
 if($observed.Count+$missing.Count-ne $schedule.Count){throw 'Anchor undeclared missing roots'}
 $pairs=[Collections.Generic.List[object]]::new()
 for($block=0;$block-lt 2;$block++){foreach($role in @('total','stages')){
  $left="native-$block-$role-baseline";$right="native-$block-$role-optimized";if(-not $observed.ContainsKey($left)-or -not $observed.ContainsKey($right)){continue}
  $a=$observed[$left];$b=$observed[$right];$saved=$a.cpu-$b.cpu;$percent=if($a.cpu-gt 0){$saved*100/$a.cpu}else{[decimal]0}
  $pairs.Add([pscustomobject]@{block=$block;role=$role;baseline_cohort=$left;optimized_cohort=$right;baseline_wall_ms=$a.wall;optimized_wall_ms=$b.wall;baseline_ui_cpu_ms=$a.cpu;optimized_ui_cpu_ms=$b.cpu;ui_cpu_saved_ms=$saved;ui_cpu_reduction_percent=$percent;counter_margin_passed=($saved-gt [decimal]'31.25')})
 }}
 $total=@($pairs|Where-Object role -CEQ total);$before=Median $total.baseline_ui_cpu_ms;$after=Median $total.optimized_ui_cpu_ms;$reduction=if($before-gt 0){($before-$after)*100/$before}else{[decimal]0}
 $complete=$missing.Count-eq 0-and $pairs.Count-eq 4;$margin=$total.Count-eq 2-and @($total|Where-Object {-not $_.counter_margin_passed}).Count-eq 0
 [pscustomobject]@{accepted=($complete-and $margin-and $before-gt 0-and $reduction-ge 10);complete=$complete;total_pairs=$total.Count;counter_margin_ms=[decimal]'31.25';required_ui_reduction_percent=10;median_baseline_ui_cpu_ms=$before;median_optimized_ui_cpu_ms=$after;ui_cpu_reduction_percent=$reduction;paired_counter_margin_passed=$margin;pairs=$pairs.ToArray()}
}
