. (Join-Path $PSScriptRoot 'phase8-native-anchor-layout-evidence.ps1')
. (Join-Path $PSScriptRoot 'phase8-native-refresh-reuse.ps1')
function Get-Phase8RefreshReuseSchedule {
 foreach($s in (Get-Phase8AnchorLayoutSchedule)){
  [pscustomobject]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation='indexed';anchor_layout='optimized';refresh_reuse=$s.anchor_layout;samples=$s.samples;warmups=$s.warmups;block=$s.block;position=$s.position}
 }
}
function Get-Phase8RefreshReuseRawFiles { @(Get-Phase8AnchorLayoutRawFiles) }
function Get-Phase8RefreshReuseToolFiles {
 @(Get-Phase8AnchorLayoutToolFiles)+@('scripts/phase8-native-refresh-reuse.ps1','scripts/phase8-native-refresh-reuse-evidence.ps1','scripts/tests/phase8-native-refresh-reuse.ps1','scripts/tests/phase8-native-refresh-reuse-evidence.ps1','scripts/tests/phase8-native-refresh-reuse-audit.ps1','scripts/tests/support/native-refresh-reuse-fixture.ps1','docs/performance/2026-12-03-refresh-reuse/audit-evidence.ps1')
}
function Get-Phase8RefreshReuseBreakdown {
 param([object[]]$Intervals)
 $ordinals=@{}
 foreach($live in @($Intervals|Where-Object stage -CEQ live_refresh|Sort-Object {[long]$_.seq})){
  $key=[string]$live.root
  if(-not $ordinals.ContainsKey($key)){$ordinals[$key]=0};$ordinals[$key]++
  $record=[ordered]@{root=$live.root;kind=$live.kind;sample=$live.sample;refresh_ordinal=$ordinals[$key];live_seq=$live.seq;wall_ms=([decimal]$live.wall_ns/1000000);ui_cpu_ms=([decimal]$live.ui_cpu_ns/1000000)}
  foreach($stage in @('parse','projection','caret_stops','overlay_build')){
   $children=@($Intervals|Where-Object {[string]$_.parent-ceq [string]$live.seq-and $_.stage-ceq $stage})
   $wall=[decimal]0;$cpu=[decimal]0;foreach($child in $children){$wall+=[decimal]$child.wall_ns;$cpu+=[decimal]$child.ui_cpu_ns}
   $record[$stage+'_scopes']=$children.Count;$record[$stage+'_wall_ms']=$wall/1000000;$record[$stage+'_ui_cpu_ms']=$cpu/1000000
  }
  [pscustomobject]$record
 }
}
function Get-Phase8RefreshReuseComparison {
 param([object[]]$Roots,[object[]]$RefreshWork,[string[]]$Incomplete=@())
 $schedule=@(Get-Phase8RefreshReuseSchedule)
 try{$time=Get-Phase8NativeMatchedTimeComparison -Roots $Roots -Incomplete $Incomplete -Schedule $schedule -IdentityFields @('fixture','role','preparation','anchor_layout','refresh_reuse','block','position')}catch{throw "Refresh time gate: $($_.Exception.Message)"}
 $observed=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($root in $Roots){$null=$observed.Add([string]$root.cohort)}
 $groups=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
 foreach($s in $schedule){if($s.role-ceq 'stages'-and $observed.Contains($s.cohort)){$groups[$s.cohort]=@{}}}
 $names=@('refresh_build','reservation_rebuild','reservation_reuse','composition_reuse','refresh_unchanged')
 foreach($r in $RefreshWork){
  if(-not $groups.ContainsKey([string]$r.cohort)-or $r.stage-cnotin $names-or $groups[$r.cohort].ContainsKey($r.stage)){throw 'Refresh work gate membership differs'}
  $calls=0L;if([string]$r.calls-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$r.calls,[ref]$calls)-or $calls-gt 1000000){throw 'Refresh work gate integer differs'}
  $groups[$r.cohort][$r.stage]=[decimal]$calls
 }
 foreach($group in $groups.Values){if($group.Count-ne 5){throw 'Refresh work gate incomplete branches'}}
 $pairs=[Collections.Generic.List[object]]::new()
 for($block=0;$block-lt 2;$block++){
  $left="native-$block-stages-baseline";$right="native-$block-stages-optimized"
  if(-not $groups.ContainsKey($left)-or -not $groups.ContainsKey($right)){continue}
  $a=$groups[$left];$b=$groups[$right]
  $matched=$a.refresh_build-gt 0-and $a.refresh_build-eq $b.refresh_build-and $a.reservation_rebuild-gt 0-and $a.reservation_rebuild-eq $b.reservation_reuse-and $a.reservation_reuse-eq 0-and $b.reservation_rebuild-eq 0-and $a.composition_reuse-eq 0-and $b.composition_reuse-eq 0
  $pairs.Add([pscustomobject]@{block=$block;baseline_cohort=$left;optimized_cohort=$right;baseline_fresh_builds=$a.refresh_build;optimized_fresh_builds=$b.refresh_build;baseline_reservation_rebuilds=$a.reservation_rebuild;optimized_reservation_reuses=$b.reservation_reuse;baseline_opposite_branch=$a.reservation_reuse;optimized_opposite_branch=$b.reservation_rebuild;baseline_composition_reuses=$a.composition_reuse;optimized_composition_reuses=$b.composition_reuse;matched=$matched})
 }
 $matched=$pairs.Count-eq 2-and @($pairs|Where-Object {-not $_.matched}).Count-eq 0
 $time.accepted=$time.accepted-and $matched
 $time|Add-Member -NotePropertyName paired_reuse_path_passed -NotePropertyValue $matched
 $time|Add-Member -NotePropertyName reuse_pairs -NotePropertyValue $pairs.ToArray()
 return $time
}
