. (Join-Path $PSScriptRoot 'phase8-native-refresh-reuse-evidence.ps1')
. (Join-Path $PSScriptRoot 'phase8-native-first-refresh.ps1')
function Get-Phase8FirstRefreshSchedule {
 param([string]$Action='selection')
 if($Action-cnotin @('selection','edit')){throw 'First-refresh action differs'}
 foreach($s in (Get-Phase8RefreshReuseSchedule)){
  [pscustomobject]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation='indexed';anchor_layout='optimized';refresh_reuse='optimized';first_refresh=$s.refresh_reuse;action=$Action;samples=$s.samples;warmups=$s.warmups;block=$s.block;position=$s.position}
 }
}
function Get-Phase8FirstRefreshRawFiles { @(Get-Phase8RefreshReuseRawFiles) }
function Get-Phase8FirstRefreshToolFiles {
 @(Get-Phase8RefreshReuseToolFiles)+@('scripts/phase8-native-first-refresh.ps1','scripts/phase8-native-first-refresh-evidence.ps1','scripts/tests/phase8-native-first-refresh.ps1','scripts/tests/phase8-native-first-refresh-evidence.ps1','scripts/tests/phase8-native-first-refresh-audit.ps1','scripts/tests/support/native-first-refresh-fixture.ps1','docs/performance/2026-12-03-first-refresh-selection/audit-evidence.ps1')
}
function Get-Phase8FirstRefreshBreakdown {
 param([object[]]$Intervals)
 foreach($r in (Get-Phase8RefreshReuseBreakdown -Intervals $Intervals)){
  foreach($stage in @('scan','blocks','delimiters')){
   $children=@($Intervals|Where-Object {[string]$_.parent-ceq [string]$r.live_seq-and $_.stage-ceq $stage})
   $wall=[decimal]0;$cpu=[decimal]0;foreach($child in $children){$wall+=[decimal]$child.wall_ns;$cpu+=[decimal]$child.ui_cpu_ns}
   $r|Add-Member -NotePropertyName ($stage+'_scopes') -NotePropertyValue $children.Count
   $r|Add-Member -NotePropertyName ($stage+'_wall_ms') -NotePropertyValue ($wall/1000000)
   $r|Add-Member -NotePropertyName ($stage+'_ui_cpu_ms') -NotePropertyValue ($cpu/1000000)
  }
  $r
 }
}
function Get-Phase8FirstRefreshComparison {
 param([string]$Action,[object[]]$Roots,[object[]]$SourceWork,[string[]]$Incomplete=@())
 $schedule=@(Get-Phase8FirstRefreshSchedule -Action $Action)
 try{$time=Get-Phase8NativeMatchedTimeComparison -Roots $Roots -Incomplete $Incomplete -Schedule $schedule -IdentityFields @('fixture','role','preparation','anchor_layout','refresh_reuse','first_refresh','action','block','position')}catch{throw "First-refresh time gate: $($_.Exception.Message)"}
 # The shared numeric reader remains unchanged. Edit is an independently named
 # non-regression experiment; it never inherits selection's speedup verdict.
 $nonRegression=$false
 if($Action-ceq 'edit'){
  foreach($p in $time.pairs){$p|Add-Member -NotePropertyName non_regression_passed -NotePropertyValue ($p.ui_cpu_saved_ms-ge [decimal]'-31.25')}
  $total=@($time.pairs|Where-Object role -CEQ total)
  $nonRegression=$time.complete-and $total.Count-eq 2-and @($total|Where-Object {-not $_.non_regression_passed}).Count-eq 0-and ($time.median_optimized_ui_cpu_ms-$time.median_baseline_ui_cpu_ms)-le [decimal]'31.25'
  $time.accepted=$nonRegression
  $time.required_ui_reduction_percent=$null
 }
 $time|Add-Member -NotePropertyName action -NotePropertyValue $Action
 $time|Add-Member -NotePropertyName non_regression_passed -NotePropertyValue $nonRegression
 $time|Add-Member -NotePropertyName max_ui_cpu_increase_ms -NotePropertyValue $(if($Action-ceq 'edit'){[decimal]'31.25'}else{$null})
 $observed=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($r in $Roots){$null=$observed.Add([string]$r.cohort)}
 $groups=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
 foreach($s in $schedule){if($s.role-ceq 'stages'-and $observed.Contains($s.cohort)){$groups[$s.cohort]=@{}}}
 $names=@(Get-Phase8NativeFirstRefreshWork|Select-Object -Skip 9)
 foreach($r in $SourceWork){
  if(-not $groups.ContainsKey([string]$r.cohort)-or $r.stage-cnotin $names-or $groups[$r.cohort].ContainsKey($r.stage)){throw 'First-refresh work gate membership differs'}
  $n=0L;if([string]$r.calls-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$r.calls,[ref]$n)-or $n-gt 1000000){throw 'First-refresh work gate integer differs'}
  $groups[$r.cohort][$r.stage]=[decimal]$n
 }
 foreach($g in $groups.Values){if($g.Count-ne 11){throw 'First-refresh work gate incomplete'}}
 $pairs=[Collections.Generic.List[object]]::new()
 for($block=0;$block-lt 2;$block++){
  $left="native-$block-stages-baseline";$right="native-$block-stages-optimized"
  if(-not $groups.ContainsKey($left)-or -not $groups.ContainsKey($right)){continue}
  $a=$groups[$left];$b=$groups[$right]
  $matched=$true
  foreach($stage in @('reservation_rebuild','reservation_reuse','composition_reuse','refresh_unchanged')){$matched=$matched-and $a[$stage]-eq $b[$stage]}
  foreach($g in @($a,$b)){
   $matched=$matched-and $g.reservation_rebuild-eq 0-and $g.composition_reuse-eq 0-and $g.source_prepare-eq $g.refresh_build-and $g.source_snapshot-eq $g.source_prepare-and $g.source_reuse-eq $g.refresh_projection-and $g.source_check-eq ($g.refresh_build+$g.refresh_projection)
  }
  $matched=$matched-and $a.refresh_build-gt 0-and $a.source_reuse-eq 0-and $a.source_release-eq $a.source_prepare-and $a.source_check-eq $b.source_check
  if($Action-ceq 'selection'){
   $matched=$matched-and $b.source_prepare-eq 0-and $b.source_reuse-eq $a.source_prepare-and $b.source_release-eq 0
  }else{
   # The first edit refresh prepares once; later same-revision projection
   # refreshes may reuse it. Equal source_check counts already match total
   # projection/stops construction across both policies.
   $matched=$matched-and $b.source_prepare-eq 1-and $b.source_release-eq 1
  }
  $pairs.Add([pscustomobject]@{block=$block;action=$Action;baseline_cohort=$left;optimized_cohort=$right;baseline_preparations=$a.source_prepare;optimized_preparations=$b.source_prepare;baseline_reuses=$a.source_reuse;optimized_reuses=$b.source_reuse;baseline_releases=$a.source_release;optimized_releases=$b.source_release;baseline_projection_builds=$a.source_check;optimized_projection_builds=$b.source_check;matched=$matched})
 }
 $matched=$pairs.Count-eq 2-and @($pairs|Where-Object {-not $_.matched}).Count-eq 0
 $time.accepted=$time.accepted-and $matched
 $time|Add-Member -NotePropertyName paired_source_path_passed -NotePropertyValue $matched
 $time|Add-Member -NotePropertyName source_pairs -NotePropertyValue $pairs.ToArray()
 $time
}
function Assert-Phase8FirstRefreshCombinedRuns {
 param([object[]]$Runs,[string]$SelectionEnvironmentHash,[string]$EditEnvironmentHash)
 function CombinedNumber($value){$n=0L;if([string]$value-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$value,[ref]$n)-or $n-le 0){throw 'First-refresh combined integer differs'};return $n}
 if($SelectionEnvironmentHash-cnotmatch '^[A-F0-9]{64}$'-or $EditEnvironmentHash-cne $SelectionEnvironmentHash){throw 'First-refresh combined frozen producer differs'}
 $expected=@(foreach($actionName in @('selection','edit')){Get-Phase8FirstRefreshSchedule -Action $actionName})
 if($Runs.Count-ne 24){throw 'First-refresh combined run membership differs'}
 $ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 $lifetimes=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 $previous=0L
 for($i=0;$i-lt $Runs.Count;$i++){
  $r=$Runs[$i];$s=$expected[$i]
  if($r.action-cne $s.action-or $r.cohort-cne $s.cohort-or $r.run_id-cnotmatch '^[a-f0-9]{32}$'-or -not $ids.Add($r.run_id)){throw 'First-refresh combined action/cohort/run identity differs'}
  $pidValue=CombinedNumber $r.pid;$created=CombinedNumber $r.creation_100ns;$exited=CombinedNumber $r.exit_100ns;$started=CombinedNumber $r.capture_started_100ns
  if(-not $lifetimes.Add(([string]$pidValue+'|'+$created))-or $started-gt $created-or $exited-le $created-or $started-lt $previous-or $created-lt $previous){throw 'First-refresh combined process/capture overlap or lifetime differs'}
  $previous=$exited
 }
 [pscustomobject]@{runs=$Runs.Count;non_overlapping=$true;environment_sha256=$SelectionEnvironmentHash}
}
# Adds joint conditions after both archives have independently passed their
# canonical audits; it writes no certificate and never invalidates either root.
function Assert-Phase8FirstRefreshCombinedEvidence {
 param([string]$SelectionDirectory,[string]$EditDirectory)
 $runs=[Collections.Generic.List[object]]::new();$hashes=@{}
 foreach($actionName in @('selection','edit')){
  $directory=if($actionName-ceq 'selection'){$SelectionDirectory}else{$EditDirectory}
  $v=Get-Content (Join-Path $directory verification.json) -Raw|ConvertFrom-Json
  if($v.protocol-ne 6-or $v.action-cne $actionName-or $v.accepted_cohorts-ne 12){throw 'First-refresh combined independent certification differs'}
  $hashes[$actionName]=(Get-FileHash (Join-Path $directory environment.json)).Hash
  $cohorts=@(Import-Csv (Join-Path $directory cohorts.csv))
  foreach($s in $cohorts){
   $dir=Join-Path $directory $s.cohort;$m=Get-Content (Join-Path $dir metadata.json) -Raw|ConvertFrom-Json;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json
   $json=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText((Join-Path $dir capture.json)))
   try{$started=[DateTimeOffset]::Parse($json.RootElement.GetProperty('started_utc').GetString(),[Globalization.CultureInfo]::InvariantCulture).ToFileTime()}finally{$json.Dispose()}
   if($s.run_id-cne $m.run_id-or $p.run_id-cne $m.run_id-or $p.pid-ne $m.pid-or $m.action-cne $actionName){throw 'First-refresh combined raw process binding differs'}
   $runs.Add([pscustomobject]@{action=$m.action;cohort=$s.cohort;run_id=$m.run_id;pid=$m.pid;capture_started_100ns=[string]$started;creation_100ns=$m.process_creation_100ns;exit_100ns=$p.process_exit_100ns})
  }
 }
 Assert-Phase8FirstRefreshCombinedRuns -Runs $runs.ToArray() -SelectionEnvironmentHash $hashes.selection -EditEnvironmentHash $hashes.edit
}
