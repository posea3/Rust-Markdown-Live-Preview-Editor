#Requires -Version 7.0
param([string]$Directory=$PSScriptRoot,[string]$Repository=([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))))
$ErrorActionPreference='Stop'
. (Join-Path $Repository 'scripts/phase8-csv-records.ps1')
$metrics=@('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
$innerStages=@('source_text','parser_init','decode_events','syntax_and_parser_drop','source_drop','total')
$cohorts=@(Import-Csv (Join-Path $Directory 'cohorts.csv'))
$expectedCohorts=@(foreach($phase in @('before','after')){foreach($mode in @('normal','allocation','detail')){foreach($suffix in @('warmed','10mb','core','dense')){$mode+'-'+$phase+'-'+$suffix}}})
$expectedCohorts+=@('normal-before-no-layout-10mb','normal-after-no-layout-10mb','detail-before-censored','confirm-a1','confirm-b1','confirm-b2','confirm-a2')
if($cohorts.Count-ne 31-or (Compare-Object @($cohorts.cohort|Sort-Object) @($expectedCohorts|Sort-Object))){throw 'Incomplete/duplicate cohort manifest'}
$rawByCohort=@{};$outerByCohort=@{};$parseByCohort=@{};$shapeByCohort=@{}
$fixtureFiles=0;$timingGroups=0;$counterGroups=0;$outerLinks=0;$completeCalls=0;$censorCount=0;$frames=0
function Median($values){$sorted=@($values|Sort-Object);$m=[int][Math]::Floor($sorted.Count/2);if($sorted.Count%2){$sorted[$m]}else{($sorted[$m-1]+$sorted[$m])/2}}
function Identity($row){@($row.fixture,$row.kind,$row.sample,$row.phase)-join '|'}
function Audit-Timings($rows,$summary){
 $groups=@($rows|Where-Object kind -eq sample|Group-Object fixture,phase,stage)
 if($groups.Count-ne $summary.Count){throw 'Timing summary group count differs'}
 foreach($group in $groups){
  $first=$group.Group[0];$match=@($summary|Where-Object{$_.fixture-eq $first.fixture-and $_.phase-eq $first.phase-and $_.stage-eq $first.stage})
  $values=@($group.Group|ForEach-Object{[double]$_.ns/1e6}|Sort-Object)
  if($match.Count-ne 1-or [int]$match[0].completed_samples-ne $values.Count-or [Math]::Abs([double]$match[0].min_ms-$values[0])-gt 1e-8-or [Math]::Abs([double]$match[0].median_ms-(Median $values))-gt 1e-8-or [Math]::Abs([double]$match[0].max_ms-$values[-1])-gt 1e-8){throw ('Timing summary differs: '+$group.Name)}
 }
 $groups.Count
}
function Audit-Counters($outer,$parse,$summary){
 $flat=@(foreach($row in (@($outer)+@($parse))){if($row.kind-eq 'sample'-and $row.complete-eq 'True'){foreach($metric in $metrics){
  [pscustomobject]@{scope=$row.scope;fixture=$row.fixture;phase=$row.phase;stage=$row.stage;metric=$metric;value=[decimal]$row.$metric}
 }}})
 $groups=@($flat|Group-Object scope,fixture,phase,stage,metric)
 if($groups.Count-ne $summary.Count){throw 'Counter summary group count differs'}
 foreach($group in $groups){
  $first=$group.Group[0];$match=@($summary|Where-Object{$_.scope-eq $first.scope-and $_.fixture-eq $first.fixture-and $_.phase-eq $first.phase-and $_.stage-eq $first.stage-and $_.metric-eq $first.metric})
  $values=@($group.Group.value|Sort-Object)
  if($match.Count-ne 1-or [int]$match[0].completed_samples-ne $values.Count-or [decimal]$match[0].min-ne $values[0]-or [decimal]$match[0].median-ne (Median $values)-or [decimal]$match[0].max-ne $values[-1]){throw ('Counter summary differs: '+$group.Name)}
 }
 $groups.Count
}
foreach($cohort in $cohorts){
 $bounded=$cohort.cohort-like '*10mb'-or $cohort.cohort-like '*-censored'
 $expectedDeadline=if($cohort.cohort-like '*-censored'){1}else{90}
 if([int]$cohort.deadline-ne $expectedDeadline-or [long]$cohort.max_working_set_bytes-ne 1500000000-or [int]$cohort.samples-ne $(if($bounded){1}else{5})-or [int]$cohort.warmups-ne $(if($bounded){0}else{1})-or $cohort.layout-ne [string]($cohort.cohort-match '^normal-(before|after)-(warmed|10mb)$')){throw 'Manifest differs from published guard/protocol'}
 $dir=Join-Path $Directory $cohort.cohort;$processes=@(Import-Csv (Join-Path $dir 'processes.csv'));$rows=@()
 if(($processes.fixture-join '|')-cne $cohort.fixtures){throw 'Fixture identity/order differs from cohort manifest'}
 foreach($process in $processes){
  if([int]$process.timeout_seconds-ne [int]$cohort.deadline-or [long]$process.max_working_set_bytes-ne 1500000000-or [int]$process.samples_requested-ne [int]$cohort.samples-or [int]$process.warmups-ne [int]$cohort.warmups-or $process.layout-ne $cohort.layout-or $process.source_visible-ne 'False'){throw ('Recorded guard/protocol mismatch: '+$cohort.cohort)}
  if($cohort.cohort-like '*-censored'){
   if($process.status-ne 'timeout'-or [int]$process.timeout_seconds-ne 1){throw 'Actual interrupted control differs'}
  }elseif($process.status-ne 'completed'-or [int]$process.exit_code-ne 0){throw 'Unexpected incomplete main cohort'}
  if([long]$process.observed_peak_working_set_bytes-le 0-or [long]$process.observed_peak_working_set_bytes-gt 1500000000){throw 'Observed process peak outside published budget'}
  $csv=Read-Phase8Csv -LiteralPath (Join-Path $dir ($process.fixture+'.csv')) -Interrupted ($process.status-ne 'completed')
  $raw=@($csv.Rows);$fixtureFiles++
  if(@($raw|Group-Object fixture,kind,sample,phase,stage|Where-Object Count -gt 1).Count){throw 'Duplicate raw timing/metadata identity'}
  if(@($raw|Where-Object{$_.fixture-cne $process.fixture}).Count){throw 'Raw CSV fixture mismatch'}
  if(@($raw|Where-Object{$_.stage-eq 'raw_fallback'-and [long]$_.items-ne 0}).Count){throw 'Unexpected raw fallback'}
  $setup=@($raw|Where-Object kind -eq 'meta-setup')
  foreach($flag in @(@('schema_version',2),@('allocation_counter',[int]($cohort.mode-ne 'normal')),@('allocation_detail',[int]($cohort.mode-eq 'detail')))){
   if(@($setup|Where-Object{$_.stage-eq $flag[0]-and [long]$_.items-eq $flag[1]}).Count-ne 1){throw 'Raw schema/counter mode differs'}
  }
  $expectedBytes=switch($process.fixture){'mixed-10kb'{10000}'mixed-100kb'{100000}'mixed-1mb'{1000000}'mixed-10mb'{10000000}'single-line'{2666665}'metadata-dense'{1000010}default{throw 'Unknown fixture'}}
  if(@($setup|Where-Object{$_.stage-eq 'source_bytes'-and [long]$_.items-eq $expectedBytes}).Count-ne 1){throw 'Fixture source byte count differs'}
  $log=Join-Path $dir ($process.fixture+'.stages.log')
  if(Select-String -LiteralPath $log -Pattern '^(parse|parser|projection|extension)-'){throw 'Unrequested legacy diagnostic feature'}
  if($cohort.mode-eq 'normal'-and (Select-String -LiteralPath $log -Pattern '^alloc-')){throw 'Normal build emitted allocator diagnostics'}
  if($process.status-eq 'completed'){
   $expectedTiming=@{}
   if($cohort.layout-eq 'True'){$expectedTiming[(@($process.fixture,'setup','0','setup','font_system')-join '|')]=$true}
   foreach($kind in @('warmup','sample')){
    $count=if($kind-eq 'warmup'){[int]$cohort.warmups}else{[int]$cohort.samples}
    for($sample=0;$sample-lt $count;$sample++){
     foreach($phase in @('load','edit')){
      $timed=@($raw|Where-Object{$_.kind-eq $kind-and [int]$_.sample-eq $sample-and $_.phase-eq $phase})
      $expected=if($phase-eq 'load'){@('document','snapshot','parse','scan','blocks','delimiters','projection')}else{@('transaction','snapshot','parse','scan','blocks','delimiters','projection','caret_stops')}
      if($cohort.layout-eq 'True'){$expected=if($phase-eq 'load'){@('document','buffer_create','snapshot','parse','scan','blocks','delimiters','projection','buffer_set_text','shape_viewport')}else{@('transaction','snapshot','parse','scan','blocks','delimiters','projection','buffer_set_text','shape_viewport','caret_stops')}}
      foreach($stage in $expected){$expectedTiming[(@($process.fixture,$kind,[string]$sample,$phase,$stage)-join '|')]=$true}
      if(($timed.stage-join '|')-cne ($expected-join '|')){throw 'Incomplete/reordered load/edit/warmup protocol'}
      if(@($timed|Where-Object{$_.ns-notmatch '^[0-9]+$'}).Count){throw 'Invalid completed timing'}
      if(@($raw|Where-Object{$_.kind-eq ('meta-'+$kind)-and [int]$_.sample-eq $sample-and $_.phase-eq $phase-and $_.stage-eq 'raw_fallback'-and $_.items-eq '0'}).Count-ne 1){throw 'Completed frame missing fallback diagnostic'}
      $frames++
     }
    }
   }
   $actualTiming=@($raw|Where-Object kind -in @('setup','warmup','sample'))
   if($actualTiming.Count-ne $expectedTiming.Count){throw 'Timed row membership differs from requested protocol'}
   foreach($timing in $actualTiming){
    $key=@($timing.fixture,$timing.kind,$timing.sample,$timing.phase,$timing.stage)-join '|'
    if(-not $expectedTiming.ContainsKey($key)){throw 'Timed row membership outside requested protocol'}
   }
  }
  $rows+=$raw
 }
 $rawByCohort[$cohort.cohort]=$rows
 $timingGroups+=Audit-Timings $rows @(Import-Csv (Join-Path $dir 'summary.csv'))
 if($cohort.mode-ne 'normal'){
  & (Join-Path $Repository 'scripts/extract-phase8-allocations.ps1') -Directory $dir|Out-Null
  $outer=@(Import-Csv (Join-Path $dir 'allocation-outer.csv'));$inner=@(Import-Csv (Join-Path $dir 'allocation-parse.csv'));$shape=@(Import-Csv (Join-Path $dir 'allocation-shape.csv'));$censors=@(Import-Csv (Join-Path $dir 'allocation-censored.csv'))
  $outerByCohort[$cohort.cohort]=$outer;$parseByCohort[$cohort.cohort]=$inner;$shapeByCohort[$cohort.cohort]=$shape
  $counterGroups+=Audit-Counters $outer $inner @(Import-Csv (Join-Path $dir 'allocation-summary.csv'))
  foreach($timing in ($rows|Where-Object kind -in @('sample','warmup','setup'))){
   $matching=@($outer|Where-Object{$_.fixture-eq $timing.fixture-and $_.kind-eq $timing.kind-and $_.sample-eq $timing.sample-and $_.phase-eq $timing.phase-and $_.stage-eq $timing.stage-and $_.complete-eq 'True'})
   if($matching.Count-ne 1){throw 'Completed outer timing missing complete allocator record'}
   $outerLinks++
   if($cohort.mode-eq 'detail'-and $timing.stage-eq 'parse'){
    $call=@($inner|Where-Object{$_.fixture-eq $timing.fixture-and $_.kind-eq $timing.kind-and $_.sample-eq $timing.sample-and $_.phase-eq $timing.phase})
    if(@($call|Group-Object call).Count-ne 1-or ($call.stage-join '|')-cne ($innerStages-join '|')-or @($call|Where-Object complete -ne 'True').Count){throw 'Incomplete/multiple detailed calls in completed parse'}
    foreach($metric in $metrics){$sum=[decimal]0;foreach($row in $call[0..4]){$sum+=[decimal]$row.$metric};if($sum-ne [decimal]$call[5].$metric){throw 'Detailed counter sum differs'}}
    $shapeMatch=@($shape|Where-Object{$_.fixture-eq $timing.fixture-and $_.kind-eq $timing.kind-and $_.sample-eq $timing.sample-and $_.phase-eq $timing.phase-and $_.complete-eq 'True'})
    if($shapeMatch.Count-ne 1){throw 'Missing completed structural diagnostic'}
    $completeCalls++
   }
  }
  if($cohort.cohort-like '*-censored'){
   if($censors.Count-ne 2-or @($inner|Where-Object complete -eq 'True').Count){throw 'Actual partial call entered completed counts'}
  }elseif($censors.Count){throw 'Unexpected censor in completed main cohort'}
  $censorCount+=$censors.Count
 }
}
$metadataMatches=0;$totalCounterMatches=0;$shapePairs=0;$timingComparisons=@();$allocationComparisons=@();$retentionModels=@()
function Compare-Metadata($left,$right,[bool]$crossMode=$false){
 $a=@($rawByCohort[$left]|Where-Object{$_.kind-like 'meta-*'-and (-not $crossMode-or $_.stage-notin @('allocation_counter','allocation_detail','visible_layout_runs'))}|Select-Object fixture,kind,sample,phase,stage,items|ConvertTo-Csv -NoTypeInformation)
 $b=@($rawByCohort[$right]|Where-Object{$_.kind-like 'meta-*'-and (-not $crossMode-or $_.stage-notin @('allocation_counter','allocation_detail','visible_layout_runs'))}|Select-Object fixture,kind,sample,phase,stage,items|ConvertTo-Csv -NoTypeInformation)
 if(Compare-Object $a $b){throw ('Semantic metadata differs: '+$left+'/'+$right)}
 $a.Count-1
}
foreach($after in ($cohorts|Where-Object cohort -like '*-after-*')){
 $before=$after.cohort.Replace('-after-','-before-');$metadataMatches+=Compare-Metadata $before $after.cohort
 $a=@(Import-Csv (Join-Path $Directory ($before+'/summary.csv')));$b=@(Import-Csv (Join-Path $Directory ($after.cohort+'/summary.csv')))
 if($a.Count-ne $b.Count){throw 'Before/after timing group mismatch'}
 foreach($row in $a){
  $matching=@($b|Where-Object{$_.fixture-eq $row.fixture-and $_.phase-eq $row.phase-and $_.stage-eq $row.stage})
  if($matching.Count-ne 1-or $row.completed_samples-ne $matching[0].completed_samples){throw 'Unmatched timing sample count'}
  $timingComparisons+=[pscustomobject]@{before=$before;after=$after.cohort;fixture=$row.fixture;phase=$row.phase;stage=$row.stage;samples=$row.completed_samples;before_ms=$row.median_ms;after_ms=$matching[0].median_ms}
 }
 if($after.mode-ne 'normal'){
  $left=@(Import-Csv (Join-Path $Directory ($before+'/allocation-summary.csv')));$right=@(Import-Csv (Join-Path $Directory ($after.cohort+'/allocation-summary.csv')))
  if($left.Count-ne $right.Count){throw 'Before/after counter group mismatch'}
  foreach($row in $left){
   $matching=@($right|Where-Object{$_.scope-eq $row.scope-and $_.fixture-eq $row.fixture-and $_.phase-eq $row.phase-and $_.stage-eq $row.stage-and $_.metric-eq $row.metric})
   if($matching.Count-ne 1-or $row.completed_samples-ne $matching[0].completed_samples){throw 'Unmatched counter sample count'}
   $allocationComparisons+=[pscustomobject]@{before=$before;after=$after.cohort;scope=$row.scope;fixture=$row.fixture;phase=$row.phase;stage=$row.stage;metric=$row.metric;samples=$row.completed_samples;before_median=$row.median;after_median=$matching[0].median}
  }
 }
}
foreach($phase in @('before','after')){
 foreach($suffix in @('warmed','10mb','core','dense')){
  foreach($mode in @('allocation','detail')){$metadataMatches+=Compare-Metadata ('normal-'+$phase+'-'+$suffix) ($mode+'-'+$phase+'-'+$suffix) $true}
  $outer=$outerByCohort['allocation-'+$phase+'-'+$suffix];$inner=$parseByCohort['detail-'+$phase+'-'+$suffix]
  foreach($row in ($outer|Where-Object stage -eq 'parse')){
   $matching=@($inner|Where-Object{(Identity $_)-ceq (Identity $row)-and $_.stage-eq 'total'-and $_.complete-eq 'True'})
   if($matching.Count-ne 1){throw 'Missing actual-streaming/detailed total pair'}
   foreach($metric in $metrics){if($matching[0].$metric-ne $row.$metric){throw 'Detailed total differs from actual streaming request count'};$totalCounterMatches++}
  }
 }
 $metadataMatches+=Compare-Metadata ('normal-'+$phase+'-no-layout-10mb') ('allocation-'+$phase+'-10mb') $true
}
foreach($pair in @(@('confirm-a1','confirm-b1'),@('confirm-a2','confirm-b2'))){$metadataMatches+=Compare-Metadata $pair[0] $pair[1]}
foreach($suffix in @('warmed','10mb','core','dense')){
 $before=$shapeByCohort['detail-before-'+$suffix];$after=$shapeByCohort['detail-after-'+$suffix]
 foreach($shape in $before){
  $matching=@($after|Where-Object{(Identity $_)-ceq (Identity $shape)})
  if($matching.Count-ne 1){throw 'Unmatched structural shape'};$next=$matching[0]
  foreach($field in @('nodes','child_slots','metadata_nodes','metadata_bytes')){if($shape.$field-ne $next.$field){throw 'Semantic structure or child capacity changed'}}
  if([long]$shape.metadata_heap_bytes-ne 0-or [long]$next.metadata_heap_bytes-ne [long]$next.metadata_nodes*[long]$next.metadata_bytes){throw 'Metadata storage-byte model differs'}
  $a=@($outerByCohort['allocation-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-eq 'parse'})
  $b=@($outerByCohort['allocation-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-eq 'parse'})
  if($a.Count-ne 1-or $b.Count-ne 1){throw 'Missing independent allocator pair for storage model'}
  $oldNet=[long]$a[0].bytes_allocated-[long]$a[0].bytes_deallocated;$newNet=[long]$b[0].bytes_allocated-[long]$b[0].bytes_deallocated
  $model=[long]$shape.child_slots*[long]$shape.node_bytes+[long]$shape.metadata_heap_bytes-[long]$next.child_slots*[long]$next.node_bytes-[long]$next.metadata_heap_bytes
  if($oldNet-$newNet-ne $model-or [long]$b[0].allocations-[long]$a[0].allocations-ne [long]$next.metadata_nodes-or $a[0].reallocations-ne $b[0].reallocations){throw 'Actual retained request delta/call count does not match structural model'}
  $retentionModels+=[pscustomobject]@{fixture=$shape.fixture;kind=$shape.kind;sample=$shape.sample;phase=$shape.phase;before_node_bytes=$shape.node_bytes;after_node_bytes=$next.node_bytes;child_slots=$shape.child_slots;metadata_nodes=$shape.metadata_nodes;added_metadata_bytes=$next.metadata_heap_bytes;before_net_requested_bytes=$oldNet;after_net_requested_bytes=$newNet;model_saved_bytes=$model;added_allocation_calls=$next.metadata_nodes}
  $shapePairs++
 }
}
$timingComparisons|Export-Csv (Join-Path $Directory 'timing-comparison.csv') -NoTypeInformation -Encoding utf8
$allocationComparisons|Export-Csv (Join-Path $Directory 'allocation-comparison.csv') -NoTypeInformation -Encoding utf8
$retentionModels|Export-Csv (Join-Path $Directory 'retention-model.csv') -NoTypeInformation -Encoding utf8
[pscustomobject]@{cohorts=$cohorts.Count;unique_fixture_files=$fixtureFiles;completed_pipeline_frames=$frames;timing_summary_groups=$timingGroups;counter_summary_groups=$counterGroups;complete_outer_counter_links=$outerLinks;completed_detailed_calls=$completeCalls;matching_semantic_metadata_rows=$metadataMatches;matching_actual_streaming_counter_values=$totalCounterMatches;verified_retention_models=$shapePairs;timing_comparisons=$timingComparisons.Count;allocation_comparisons=$allocationComparisons.Count;censored_scopes=$censorCount}|ConvertTo-Json|Set-Content (Join-Path $Directory 'verification.json') -Encoding utf8
Get-Content (Join-Path $Directory 'verification.json')
