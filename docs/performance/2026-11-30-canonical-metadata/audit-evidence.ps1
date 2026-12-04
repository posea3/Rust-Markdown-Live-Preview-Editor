#Requires -Version 7.0
param([string]$Directory=$PSScriptRoot,[string]$Repository=([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))))
$ErrorActionPreference='Stop'
. (Join-Path $Repository 'scripts/phase8-csv-records.ps1')
. (Join-Path $Repository 'scripts/phase8-storage-identities.ps1')
. (Join-Path $Repository 'scripts/phase8-storage-models.ps1')
$metrics=@('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
$innerStages=@('source_text','parser_init','decode_events','syntax_and_parser_drop','source_drop','total')
$cohorts=@(Import-Csv (Join-Path $Directory 'cohorts.csv'))
$expectedCohorts=@(foreach($phase in @('before','after')){foreach($mode in @('normal','allocation','detail')){foreach($suffix in @('warmed','10mb')){$mode+'-'+$phase+'-'+$suffix}}})
$expectedCohorts+=@('detail-before-censored','confirm-a1','confirm-b1','confirm-b2','confirm-a2','confirm10-a1','confirm10-b1','confirm10-b2','confirm10-a2')
if($cohorts.Count-ne 21-or (Compare-Object @($cohorts.cohort|Sort-Object) @($expectedCohorts|Sort-Object))){throw 'Incomplete/duplicate cohort manifest'}
$environment=Get-Content (Join-Path $Directory 'environment.json') -Raw|ConvertFrom-Json -AsHashtable
$verifiedIdentities=Test-Phase8StorageIdentities $Directory $Repository $environment
$lockHash=(Get-FileHash (Join-Path $Directory 'Cargo.lock.snapshot') -Algorithm SHA256).Hash
$rawByCohort=@{};$outerByCohort=@{};$parseByCohort=@{};$shapeByCohort=@{}
$fixtureFiles=0;$timingGroups=0;$counterGroups=0;$outerLinks=0;$completeCalls=0;$censorCount=0;$frames=0
function Median($values){$sorted=@($values|Sort-Object);$m=[int][Math]::Floor($sorted.Count/2);if($sorted.Count%2){$sorted[$m]}else{($sorted[$m-1]+$sorted[$m])/2}}
function Identity($row){@($row.fixture,$row.kind,$row.sample,$row.phase)-join '|'}
function Audit-Timings($rows,$summary){
 $summaryIndex=@{};foreach($item in $summary){$key=@($item.fixture,$item.phase,$item.stage)-join '|';if($summaryIndex.ContainsKey($key)){throw 'Duplicate timing summary'};$summaryIndex[$key]=$item}
 $groups=@($rows|Where-Object kind -eq sample|Group-Object fixture,phase,stage)
 if($groups.Count-ne $summary.Count){throw 'Timing summary group count differs'}
 foreach($group in $groups){
  $first=$group.Group[0];$match=@($summaryIndex[(@($first.fixture,$first.phase,$first.stage)-join '|')])
  $values=@($group.Group|ForEach-Object{[double]$_.ns/1e6}|Sort-Object)
  if($match.Count-ne 1-or [int]$match[0].completed_samples-ne $values.Count-or [Math]::Abs([double]$match[0].min_ms-$values[0])-gt 1e-8-or [Math]::Abs([double]$match[0].median_ms-(Median $values))-gt 1e-8-or [Math]::Abs([double]$match[0].max_ms-$values[-1])-gt 1e-8){throw ('Timing summary differs: '+$group.Name)}
 }
 $groups.Count
}
function Audit-Counters($outer,$parse,$summary){
 $summaryIndex=@{};foreach($item in $summary){$key=@($item.scope,$item.fixture,$item.phase,$item.stage,$item.metric)-join '|';if($summaryIndex.ContainsKey($key)){throw 'Duplicate counter summary'};$summaryIndex[$key]=$item}
 $flat=@(foreach($row in (@($outer)+@($parse))){if($row.kind-eq 'sample'-and $row.complete-eq 'True'){foreach($metric in $metrics){
  [pscustomobject]@{scope=$row.scope;fixture=$row.fixture;phase=$row.phase;stage=$row.stage;metric=$metric;value=[decimal]$row.$metric}
 }}})
 $groups=@($flat|Group-Object scope,fixture,phase,stage,metric)
 if($groups.Count-ne $summary.Count){throw 'Counter summary group count differs'}
 foreach($group in $groups){
  $first=$group.Group[0];$match=@($summaryIndex[(@($first.scope,$first.fixture,$first.phase,$first.stage,$first.metric)-join '|')])
  $values=@($group.Group.value|Sort-Object)
  if($match.Count-ne 1-or [int]$match[0].completed_samples-ne $values.Count-or [decimal]$match[0].min-ne $values[0]-or [decimal]$match[0].median-ne (Median $values)-or [decimal]$match[0].max-ne $values[-1]){throw ('Counter summary differs: '+$group.Name)}
 }
 $groups.Count
}
foreach($cohort in $cohorts){
 $mode=if($cohort.cohort-match '^confirm(?:10)?-'){'normal'}else{($cohort.cohort-split '-')[0]}
 $variant=if($cohort.cohort-match '^confirm(?:10)?-a'){'before'}elseif($cohort.cohort-match '^confirm(?:10)?-b'){'after'}else{($cohort.cohort-split '-')[1]}
 $fixtures=if($cohort.cohort-like 'confirm10-*'){'mixed-10mb'}elseif($cohort.cohort-like 'confirm-*'){'mixed-1mb'}elseif($cohort.cohort-like '*10mb'-or $cohort.cohort-like '*censored'){'mixed-10mb'}else{'mixed-10kb|mixed-100kb|mixed-1mb|single-line|metadata-dense'}
 $identity=$environment.variants[$variant];$binary=$identity.binaries[$mode]
 $features=switch($mode){normal{''}allocation{'allocation-profiling'}detail{'parse-allocation-profiling'}}
 if($cohort.variant-cne $variant-or $cohort.mode-cne $mode-or $cohort.fixtures-cne $fixtures-or $cohort.features-cne $features-or $binary.features-cne $features-or $cohort.source_commit-cne $identity.source_commit-or $cohort.source_commit-cnotmatch '^[a-f0-9]{40}$'-or $cohort.binary-cne "$mode-$variant.exe"-or $cohort.binary-cne $binary.binary-or $cohort.binary_sha256-cne $binary.sha256-or $cohort.binary_sha256-cnotmatch '^[A-F0-9]{64}$'-or $identity.source_sha256['Cargo.lock']-cne $lockHash){throw 'Cohort source/binary/feature/lock provenance differs'}
 $bounded=$cohort.cohort-like '*10mb' -or $cohort.cohort-like 'confirm10-*' -or $cohort.cohort-like '*-censored'
 $expectedDeadline=if($cohort.cohort-like '*-censored'){1}else{90}
 if([int]$cohort.deadline-ne $expectedDeadline-or [long]$cohort.max_working_set_bytes-ne 1500000000-or [int]$cohort.samples-ne $(if($bounded){1}else{5})-or [int]$cohort.warmups-ne $(if($bounded){0}else{1})-or $cohort.layout-ne 'False'){throw 'Manifest differs from published guard/protocol'}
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
  if($cohort.mode-eq 'normal'-and (Select-String -LiteralPath $log -Pattern '^(alloc|init|ownership|builder|storage)-')){throw 'Normal build emitted allocator diagnostics'}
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
  if($cohort.mode-eq 'detail'){
   & (Join-Path $Repository 'scripts/extract-phase8-storage-pipeline.ps1') -Directory $dir|Out-Null
  }else{
   & (Join-Path $Repository 'scripts/extract-phase8-allocations.ps1') -Directory $dir|Out-Null
  }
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
   if($censors.Count-ne 2-or $inner.Count-ne 0){throw 'Actual interruption completion prefix differs'}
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
 foreach($suffix in @('warmed','10mb')){
  foreach($mode in @('allocation','detail')){$metadataMatches+=Compare-Metadata ('normal-'+$phase+'-'+$suffix) ($mode+'-'+$phase+'-'+$suffix) $true}
  $outer=$outerByCohort['allocation-'+$phase+'-'+$suffix];$inner=$parseByCohort['detail-'+$phase+'-'+$suffix]
  foreach($row in ($outer|Where-Object stage -eq 'parse')){
   $matching=@($inner|Where-Object{(Identity $_)-ceq (Identity $row)-and $_.stage-eq 'total'-and $_.complete-eq 'True'})
   if($matching.Count-ne 1){throw 'Missing actual-streaming/detailed total pair'}
   foreach($metric in $metrics){if($matching[0].$metric-ne $row.$metric){throw 'Detailed total differs from actual streaming request count'};$totalCounterMatches++}
  }
 }
}
foreach($pair in @(@('confirm-a1','confirm-b1'),@('confirm-a2','confirm-b2'),@('confirm10-a1','confirm10-b1'),@('confirm10-a2','confirm10-b2'))){$metadataMatches+=Compare-Metadata $pair[0] $pair[1]}
$confirmationMatches=0
foreach($control in ($cohorts|Where-Object cohort -Match '^confirm(?:10)?-')){
 $suffix=if($control.cohort-like 'confirm10-*'){'10mb'}else{'warmed'}
 $primary='normal-'+$control.variant+'-'+$suffix
 $a=@($rawByCohort[$control.cohort]|Where-Object kind -like 'meta-*'|Select-Object fixture,kind,sample,phase,stage,items|ConvertTo-Csv -NoTypeInformation)
 $b=@($rawByCohort[$primary]|Where-Object{$_.fixture-ceq $control.fixtures-and $_.kind-like 'meta-*'}|Select-Object fixture,kind,sample,phase,stage,items|ConvertTo-Csv -NoTypeInformation)
 if(Compare-Object $a $b){throw ('Confirmation metadata differs from primary workload: '+$control.cohort+'/'+$primary)}
 $confirmationMatches+=$a.Count-1
}
$initByCohort=@{};$initShapesByCohort=@{};$initCalls=0;$initCensors=0;$treeModels=0
foreach($cohort in ($cohorts|Where-Object mode -eq 'detail')){
 $dir=Join-Path $Directory $cohort.cohort
 $init=@(Import-Csv (Join-Path $dir 'init-allocations.csv'));$initShape=@(Import-Csv (Join-Path $dir 'init-shape.csv'))
 $initByCohort[$cohort.cohort]=$init;$initShapesByCohort[$cohort.cohort]=$initShape
 $initSummary=@(Import-Csv (Join-Path $dir 'init-summary.csv'))
 foreach($row in (@($init)+@($initSummary))){$row|Add-Member -NotePropertyName scope -NotePropertyValue init}
 $counterGroups+=Audit-Counters $init @() $initSummary
 $initCensors+=@(Import-Csv (Join-Path $dir 'init-censored.csv')).Count
 foreach($shape in ($initShape|Where-Object complete -eq 'True')){
  $call=@($init|Where-Object{$_.fixture-ceq $shape.fixture-and $_.call-ceq $shape.call-and $_.complete-ceq 'True'})
  if(($call.stage-join '|')-cne 'tree_nodes|tree_spine|storage_vectors|other|total'){throw 'Constructor partition membership differs'}
  $parent=@($parseByCohort[$cohort.cohort]|Where-Object{$_.fixture-ceq $shape.fixture-and $_.call-ceq $shape.call-and $_.stage-ceq 'parser_init'-and $_.complete-ceq 'True'})
  if($parent.Count-ne 1){throw 'Constructor missing completed enclosing init'}
  foreach($metric in $metrics){
   $sum=[decimal]0;foreach($row in $call[0..3]){$sum+=[decimal]$row.$metric}
   if($sum-ne [decimal]$call[4].$metric-or $sum-ne [decimal]$parent[0].$metric){throw 'Constructor partition differs from raw enclosing init'}
  }
  $setup=@($rawByCohort[$cohort.cohort]|Where-Object{$_.fixture-ceq $shape.fixture-and $_.kind-ceq 'meta-setup'-and $_.stage-ceq 'source_bytes'})
  if($setup.Count-ne 1-or [long]$shape.source_bytes-ne ([long]$setup[0].items+[int]($shape.phase-ceq 'edit'))){throw 'Constructor source length differs'}
  if([long]$call[0].bytes_allocated-[long]$call[0].bytes_deallocated-ne [long]$shape.node_capacity*[long]$shape.node_bytes-or [long]$call[1].bytes_allocated-[long]$call[1].bytes_deallocated-ne [long]$shape.spine_capacity*8){throw 'Tree/spine retained request model differs'}
  $initCalls++;$treeModels++
 }
}
$ownershipFrames=@{};$ownershipCells=@{};$ownershipInputs=@{};$ownershipCalls=0;$ownershipGroups=0;$ownershipCensors=0;$ownershipInputFrames=0
$ownershipMetrics=@('calls','input_bytes','output_capacity')+$metrics
foreach($cohort in ($cohorts|Where-Object mode -eq 'detail')){
 $dir=Join-Path $Directory $cohort.cohort
 $cells=@(Import-Csv (Join-Path $dir 'ownership.csv'));$ownedFrames=@(Import-Csv (Join-Path $dir 'ownership-frames.csv'))
 $ownershipFrames[$cohort.cohort]=$ownedFrames;$ownershipCells[$cohort.cohort]=$cells
 $inputs=@{}
 foreach($frame in $ownedFrames){
  if($frame.complete-cne 'True'){continue};$identity=Identity $frame
  if($inputs.ContainsKey($identity)){throw 'Duplicate completed ownership input frame'}
  $inputs[$identity]=@{}
 }
 foreach($cell in $cells){
  if($cell.complete-cne 'True'){continue};$identity=Identity $cell;$key=$cell.field+'|'+$cell.representation
  if(-not $inputs.ContainsKey($identity)-or $inputs[$identity].ContainsKey($key)){throw 'Orphan/duplicate ownership input cell'}
  $inputs[$identity][$key]=$cell
 }
 $ownershipInputs[$cohort.cohort]=$inputs
 $ownershipCensors+=@(Import-Csv (Join-Path $dir 'ownership-censored.csv')).Count
 $summary=@(Import-Csv (Join-Path $dir 'ownership-summary.csv'));$summaryIndex=@{}
 foreach($row in $summary){$key=@($row.fixture,$row.phase,$row.field,$row.representation,$row.metric)-join '|';if($summaryIndex.ContainsKey($key)){throw 'Duplicate ownership summary'};$summaryIndex[$key]=$row}
 $expectedGroups=0
 foreach($group in ($cells|Where-Object{$_.complete-ceq 'True'-and $_.kind-ceq 'sample'}|Group-Object fixture,phase,field,representation)){
  $first=$group.Group[0]
  foreach($metric in $ownershipMetrics){
   $key=@($first.fixture,$first.phase,$first.field,$first.representation,$metric)-join '|';$found=$summaryIndex[$key]
   $values=@($group.Group|ForEach-Object{[decimal]$_.$metric}|Sort-Object)
   if($null-eq $found-or [int]$found.completed_samples-ne $values.Count-or [decimal]$found.min-ne $values[0]-or [decimal]$found.max-ne $values[-1]-or [decimal]$found.median-ne (Median $values)){throw 'Ownership summary differs from observed cells'}
   $expectedGroups++
  }
 }
 if($expectedGroups-ne $summary.Count){throw 'Ownership summary membership differs'};$ownershipGroups+=$expectedGroups
 $completedParents=@($parseByCohort[$cohort.cohort]|Where-Object{$_.stage-ceq 'syntax_and_parser_drop'-and $_.complete-ceq 'True'})
 if(@($ownedFrames|Where-Object complete -eq True).Count-ne $completedParents.Count){throw 'Ownership frame membership differs'}
 foreach($parent in $completedParents){
  $frame=@($ownedFrames|Where-Object{(Identity $_)-ceq (Identity $parent)-and $_.call-ceq $parent.call-and $_.complete-ceq 'True'})
  if($frame.Count-ne 1){throw 'Missing ownership frame'}
  $observed=@($cells|Where-Object{(Identity $_)-ceq (Identity $parent)-and $_.call-ceq $parent.call-and $_.complete-ceq 'True'})
  if([int]$frame[0].declared_cells-ne $observed.Count-or [int]$frame[0].emitted_cells-ne $observed.Count){throw 'Ownership sparse cell count differs'}
  foreach($metric in $ownershipMetrics){$sum=[decimal]0;foreach($cell in $observed){$sum+=[decimal]$cell.$metric};if($sum-ne [decimal]$frame[0].$metric){throw 'Ownership frame sum differs'}}
  foreach($metric in $metrics[0..4]){if([decimal]$frame[0].$metric-gt [decimal]$parent.$metric){throw 'Ownership cells exceed residual work'}}
  $ownershipCalls++
 }
}
$builderByCohort=@{};$builderShapes=@{};$builderCalls=0;$builderCensors=0;$builderSummaryGroups=0
foreach($cohort in ($cohorts|Where-Object mode -eq 'detail')){
 $dir=Join-Path $Directory $cohort.cohort
 $records=@(Import-Csv (Join-Path $dir 'builder-allocations.csv'));$shapes=@(Import-Csv (Join-Path $dir 'builder-shape.csv'))
 $builderByCohort[$cohort.cohort]=$records;$builderShapes[$cohort.cohort]=$shapes
 $builderCensors+=@(Import-Csv (Join-Path $dir 'builder-censored.csv')).Count
 $summary=@(Import-Csv (Join-Path $dir 'builder-summary.csv'));$index=@{}
 foreach($row in $summary){$key=@($row.fixture,$row.phase,$row.stage,$row.metric)-join '|';if($index.ContainsKey($key)){throw 'Duplicate builder summary'};$index[$key]=$row}
 $groups=0
 foreach($group in ($records|Where-Object{$_.complete-ceq 'True'-and $_.kind-ceq 'sample'}|Group-Object fixture,phase,stage)){
  $first=$group.Group[0]
  foreach($metric in $metrics){
   $key=@($first.fixture,$first.phase,$first.stage,$metric)-join '|';$found=$index[$key];$values=@($group.Group|ForEach-Object{[decimal]$_.$metric}|Sort-Object)
   if($null-eq $found-or [int]$found.completed_samples-ne $values.Count-or [decimal]$found.min-ne $values[0]-or [decimal]$found.max-ne $values[-1]-or [decimal]$found.median-ne (Median $values)){throw 'Builder summary differs'};$groups++
  }
 }
 if($groups-ne $summary.Count){throw 'Builder summary membership differs'};$builderSummaryGroups+=$groups
 $parents=@($parseByCohort[$cohort.cohort]|Where-Object{$_.stage-ceq 'syntax_and_parser_drop'-and $_.complete-ceq 'True'})
 if(@($records|Where-Object complete -eq True).Count-ne 6*$parents.Count-or @($shapes|Where-Object complete -eq True).Count-ne $parents.Count){throw 'Builder frame membership differs'}
 foreach($parent in $parents){
  $call=@($records|Where-Object{(Identity $_)-ceq (Identity $parent)-and $_.call-ceq $parent.call-and $_.complete-ceq 'True'})
  if($call.Count-ne 6){throw 'Missing builder partition'}
  foreach($metric in $metrics){$sum=[decimal]0;foreach($row in $call[0..4]){$sum+=[decimal]$row.$metric};if($sum-ne [decimal]$call[5].$metric-or $sum-ne [decimal]$parent.$metric){throw 'Builder partition differs from residual'}}
  $structure=@($shapeByCohort[$cohort.cohort]|Where-Object{(Identity $_)-ceq (Identity $parent)})
  if($structure.Count-ne 1-or [decimal]$call[0].bytes_allocated-[decimal]$call[0].bytes_deallocated-ne [decimal]$structure[0].child_slots*[decimal]$structure[0].node_bytes){throw 'Child retained requests differ from slots'}
  $strings=@($ownershipFrames[$cohort.cohort]|Where-Object{(Identity $_)-ceq (Identity $parent)-and $_.complete-ceq 'True'})
  if($strings.Count-ne 1){throw 'Missing builder/string pair'}
  foreach($metric in $metrics){if($call[3].$metric-cne $strings[0].$metric){throw 'Builder string counters differ from ownership'}}
  $builderCalls++
 }
}
$storageInputs=@{};$storageCalls=0;$storageCensors=0;$storageCategoryPairs=0;$storageBuilderFrames=0
foreach($cohort in ($cohorts|Where-Object mode -eq 'detail')){
 $dir=Join-Path $Directory $cohort.cohort
 $storedFrames=@(Import-Csv (Join-Path $dir 'storage-frames.csv'))
 $inputs=@{}
 foreach($frame in ($storedFrames|Where-Object complete -eq True)){
  $key=Identity $frame
  if($inputs.ContainsKey($key)){throw 'Duplicate completed storage frame'}
  $inputs[$key]=@{metadata=@();child_categories=@();frame=$frame}
 }
 foreach($pair in @(@('storage-meta.csv','metadata'),@('storage-children.csv','child_categories'))){
  foreach($cell in (Import-Csv (Join-Path $dir $pair[0])|Where-Object complete -eq True)){
   $key=Identity $cell
   if(-not $inputs.ContainsKey($key)-or $cell.call-cne $inputs[$key].frame.call){throw 'Orphan storage category'}
   $inputs[$key][$pair[1]]+=@($cell)
  }
 }
 $parents=@($parseByCohort[$cohort.cohort]|Where-Object{$_.stage-ceq 'syntax_and_parser_drop'-and $_.complete-ceq 'True'})
 if($inputs.Count-ne $parents.Count){throw 'Storage frame membership differs'}
 foreach($parent in $parents){
  $entry=$inputs[(Identity $parent)]
  if($null-eq $entry-or $entry.frame.call-cne $parent.call-or [int]$entry.frame.meta_rows-ne $entry.metadata.Count-or [int]$entry.frame.child_rows-ne $entry.child_categories.Count){throw 'Missing storage frame/categories'}
  $profile=@($builderShapes[$cohort.cohort]|Where-Object{(Identity $_)-ceq (Identity $parent)-and $_.call-ceq $parent.call-and $_.complete-ceq 'True'})
  if($profile.Count-ne 1){throw 'Missing storage/builder census pair'}
  Test-Phase8StorageBuilderShape $entry.child_categories $profile[0];$storageBuilderFrames++
  $storageCalls++
 }
 $storageCensors+=@(Import-Csv (Join-Path $dir 'storage-censored.csv')).Count
 $storageInputs[$cohort.cohort]=$inputs
}
foreach($suffix in @('warmed','10mb')){
 $before=$shapeByCohort['detail-before-'+$suffix];$after=$shapeByCohort['detail-after-'+$suffix]
 foreach($shape in $before){
  $matching=@($after|Where-Object{(Identity $_)-ceq (Identity $shape)})
  if($matching.Count-ne 1){throw 'Unmatched syntax shape'};$next=$matching[0]
  foreach($field in @('nodes','metadata_nodes','node_bytes','metadata_bytes')){if($shape.$field-ne $next.$field){throw 'Syntax storage changed outside this slice'}}
  $fixedA=@($parseByCohort['detail-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-notin @('syntax_and_parser_drop','total')-and $_.complete-ceq 'True'})
  $fixedB=@($parseByCohort['detail-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-notin @('syntax_and_parser_drop','total')-and $_.complete-ceq 'True'})
  Test-Phase8UnchangedCounters $fixedA $fixedB
  $fixedA=@($initByCohort['detail-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.complete-ceq 'True'})
  $fixedB=@($initByCohort['detail-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.complete-ceq 'True'})
  Test-Phase8UnchangedCounters $fixedA $fixedB
  $initShapeA=@($initShapesByCohort['detail-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.complete-ceq 'True'})
  $initShapeB=@($initShapesByCohort['detail-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.complete-ceq 'True'})
  if($initShapeA.Count-ne 1-or $initShapeB.Count-ne 1){throw 'Missing unchanged constructor shape pair'}
  foreach($field in @('source_bytes','node_bytes','nodes','node_capacity','spine_capacity','link_capacity','cow_capacity','alignment_capacity','heading_capacity')){if($initShapeA[0].$field-cne $initShapeB[0].$field){throw 'Unchanged constructor storage differs'}}
  $a=@($outerByCohort['allocation-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-eq 'parse'})
  $b=@($outerByCohort['allocation-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-eq 'parse'})
  if($a.Count-ne 1-or $b.Count-ne 1){throw 'Missing allocator retention pair'}
  $oldNet=[long]$a[0].bytes_allocated-[long]$a[0].bytes_deallocated;$newNet=[long]$b[0].bytes_allocated-[long]$b[0].bytes_deallocated
  $ownedA=@($ownershipFrames['detail-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.complete-ceq 'True'})
  $ownedB=@($ownershipFrames['detail-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.complete-ceq 'True'})
  if($ownedA.Count-ne 1-or $ownedB.Count-ne 1){throw 'Missing ownership retention model pair'}
  $childrenA=@($builderByCohort['detail-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-ceq 'children'-and $_.complete-ceq 'True'})
  $childrenB=@($builderByCohort['detail-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-ceq 'children'-and $_.complete-ceq 'True'})
  if($childrenA.Count-ne 1-or $childrenB.Count-ne 1){throw 'Missing child request pair'}
  foreach($stage in @('builder_stack','metadata_strings','other')){
   $fixedA=@($builderByCohort['detail-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-ceq $stage-and $_.complete-ceq 'True'})
   $fixedB=@($builderByCohort['detail-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-ceq $stage-and $_.complete-ceq 'True'})
   if($fixedA.Count-ne 1-or $fixedB.Count-ne 1){throw 'Unchanged builder component missing'}
   foreach($metric in $metrics){if($fixedA[0].$metric-cne $fixedB[0].$metric){throw 'Unchanged builder component differs'}}
  }
  $payloadA=@($builderByCohort['detail-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-ceq 'node_payload'-and $_.complete-ceq 'True'})
  $payloadB=@($builderByCohort['detail-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.stage-ceq 'node_payload'-and $_.complete-ceq 'True'})
  if($payloadA.Count-ne 1-or $payloadB.Count-ne 1){throw 'Missing metadata payload pair'}
  $storageA=$storageInputs['detail-before-'+$suffix][(Identity $shape)]
  $storageB=$storageInputs['detail-after-'+$suffix][(Identity $shape)]
  if($null-eq $storageA-or $null-eq $storageB){throw 'Missing storage model pair'}
  $savings=Test-Phase8StorageRetention `
   @{shape=$shape;outer=$a[0];children=$childrenA[0];payload=$payloadA[0];strings=$ownedA[0];metadata=$storageA.metadata;child_categories=$storageA.child_categories} `
   @{shape=$next;outer=$b[0];children=$childrenB[0];payload=$payloadB[0];strings=$ownedB[0];metadata=$storageB.metadata;child_categories=$storageB.child_categories}
  $storageCategoryPairs+=$storageA.metadata.Count+$storageA.child_categories.Count
  $profileA=@($builderShapes['detail-before-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.complete-ceq 'True'})
  $profileB=@($builderShapes['detail-after-'+$suffix]|Where-Object{(Identity $_)-ceq (Identity $shape)-and $_.complete-ceq 'True'})
  if($profileA.Count-ne 1-or $profileB.Count-ne 1){throw 'Missing builder shape pair'}
  foreach($field in @('paragraphs','paragraph_one','paragraph_two','paragraph_many','list_items','list_one','list_two','list_slots')){if($profileA[0].$field-cne $profileB[0].$field){throw 'Builder input distribution changed'}}
  if([long]$shape.child_slots-[long]$next.child_slots-ne [long]$profileA[0].paragraph_slots-[long]$profileB[0].paragraph_slots){throw 'Child slot change outside selected paragraph policy'}
  foreach($field in @('calls','input_bytes','output_capacity')){if($ownedA[0].$field-cne $ownedB[0].$field){throw 'Metadata input ownership changed'}}
  $identity=Identity $shape;$left=$ownershipInputs['detail-before-'+$suffix][$identity];$right=$ownershipInputs['detail-after-'+$suffix][$identity]
  if($null-eq $left-or $null-eq $right-or $left.Count-ne $right.Count){throw 'Ownership input distribution changed within frame'}
  foreach($key in $left.Keys){
   if(-not $right.ContainsKey($key)){throw 'Ownership input distribution changed within frame'}
   foreach($field in (@('calls','input_bytes','output_capacity')+$metrics)){if($left[$key].$field-cne $right[$key].$field){throw 'Ownership input distribution changed within frame'}}
  }
  $ownershipInputFrames++
  $retentionModels+=[pscustomobject]@{fixture=$shape.fixture;kind=$shape.kind;sample=$shape.sample;phase=$shape.phase;before_net_requested_bytes=$oldNet;after_net_requested_bytes=$newNet;child_capacity_saved_bytes=$savings.children;metadata_box_saved_bytes=$savings.metadata;eliminated_metadata_boxes=$savings.boxes}
  $shapePairs++
 }
 $left=@(Import-Csv (Join-Path $Directory ('detail-before-'+$suffix+'/init-summary.csv')));$right=@(Import-Csv (Join-Path $Directory ('detail-after-'+$suffix+'/init-summary.csv')))
 foreach($row in $left){
  $matching=@($right|Where-Object{$_.fixture-ceq $row.fixture-and $_.phase-ceq $row.phase-and $_.stage-ceq $row.stage-and $_.metric-ceq $row.metric})
  if($matching.Count-ne 1-or $row.completed_samples-cne $matching[0].completed_samples){throw 'Unmatched constructor summary'}
  $allocationComparisons+=[pscustomobject]@{before='detail-before-'+$suffix;after='detail-after-'+$suffix;scope='init';fixture=$row.fixture;phase=$row.phase;stage=$row.stage;metric=$row.metric;samples=$row.completed_samples;before_median=$row.median;after_median=$matching[0].median}
 }
}
$ownershipComparisons=@()
foreach($suffix in @('warmed','10mb')){
 $before='detail-before-'+$suffix;$after='detail-after-'+$suffix
 $left=@(Import-Csv (Join-Path $Directory ($before+'/ownership-summary.csv')));$right=@(Import-Csv (Join-Path $Directory ($after+'/ownership-summary.csv')))
 $index=@{};foreach($row in $right){$key=@($row.fixture,$row.phase,$row.field,$row.representation,$row.metric)-join '|';if($index.ContainsKey($key)){throw 'Duplicate ownership pair'};$index[$key]=$row}
 if($left.Count-ne $right.Count){throw 'Ownership pair membership differs'}
 foreach($row in $left){
  $key=@($row.fixture,$row.phase,$row.field,$row.representation,$row.metric)-join '|';$next=$index[$key]
  if($null-eq $next-or $row.completed_samples-cne $next.completed_samples){throw 'Missing ownership comparison'}
  if($row.metric-in @('calls','input_bytes')-and $row.median-cne $next.median){throw 'Ownership input distribution changed'}
  $ownershipComparisons+=[pscustomobject]@{before=$before;after=$after;fixture=$row.fixture;phase=$row.phase;field=$row.field;representation=$row.representation;metric=$row.metric;samples=$row.completed_samples;before_median=$row.median;after_median=$next.median}
 }
}
$ownershipComparisons|Export-Csv (Join-Path $Directory 'ownership-comparison.csv') -NoTypeInformation -Encoding utf8
$timingComparisons|Export-Csv (Join-Path $Directory 'timing-comparison.csv') -NoTypeInformation -Encoding utf8
$allocationComparisons|Export-Csv (Join-Path $Directory 'allocation-comparison.csv') -NoTypeInformation -Encoding utf8
$retentionModels|Export-Csv (Join-Path $Directory 'retention-model.csv') -NoTypeInformation -Encoding utf8
[pscustomobject]@{cohorts=$cohorts.Count;unique_fixture_files=$fixtureFiles;completed_pipeline_frames=$frames;timing_summary_groups=$timingGroups;counter_summary_groups=$counterGroups;complete_outer_counter_links=$outerLinks;completed_detailed_calls=$completeCalls;matching_semantic_metadata_rows=$metadataMatches;confirmation_primary_metadata_matches=$confirmationMatches;verified_source_pins=$verifiedIdentities.sources;verified_tool_pins=$verifiedIdentities.tools;matching_actual_streaming_counter_values=$totalCounterMatches;verified_retention_models=$shapePairs;verified_ownership_input_frames=$ownershipInputFrames;completed_builder_calls=$builderCalls;builder_summary_groups=$builderSummaryGroups;censored_builder_calls=$builderCensors;completed_ownership_calls=$ownershipCalls;ownership_comparisons=$ownershipComparisons.Count;ownership_summary_groups=$ownershipGroups;censored_ownership_calls=$ownershipCensors;completed_constructor_calls=$initCalls;verified_tree_request_models=$treeModels;censored_constructor_calls=$initCensors;timing_comparisons=$timingComparisons.Count;allocation_comparisons=$allocationComparisons.Count;censored_scopes=$censorCount}|ConvertTo-Json|Set-Content (Join-Path $Directory 'verification.json') -Encoding utf8
$verification=Get-Content (Join-Path $Directory 'verification.json') -Raw|ConvertFrom-Json -AsHashtable
$verification.completed_storage_calls=$storageCalls;$verification.censored_storage_calls=$storageCensors;$verification.verified_storage_category_pairs=$storageCategoryPairs
$verification.verified_storage_builder_frames=$storageBuilderFrames
$verification|ConvertTo-Json|Set-Content (Join-Path $Directory 'verification.json') -Encoding utf8
Get-Content (Join-Path $Directory 'verification.json')
