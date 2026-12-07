#Requires -Version 7.3
# Portable strict wire models. CPU counters are queried only by the runner.
function ConvertTo-Phase8EditCostNumber {
 param([string]$Value)
 $number=0L
 if($Value-cnotmatch '^(0|[1-9][0-9]*)$'-or -not [long]::TryParse($Value,[ref]$number)){throw 'Edit-cost integer differs or overflows'}
 return $number
}
function ConvertTo-Phase8EditCostDigest {
 param([string]$Value)
 $number=0UL
 if($Value-cnotmatch '^(0|[1-9][0-9]*)$'-or -not [ulong]::TryParse($Value,[ref]$number)){throw 'Edit-cost digest differs or overflows'}
 return $number
}
function Get-Phase8EditCostScanSlots {
 param([long]$Accepted,[string]$Policy,[ValidateSet(3,4,5)][int]$Protocol=3)
 if($Accepted-le 0-or $Policy-cnotin @('baseline','optimized')){throw 'Edit-cost frozen scan storage policy differs'}
 if($Protocol-ge 4-or $Policy-ceq 'optimized'){return $Accepted}
 # Frozen x64 Rust1.90 Vec<72-byte match>: four slots, then doubling.
 [decimal]$slots=4;while($slots-lt $Accepted){$slots*=2}
 if($slots-gt [long]::MaxValue){throw 'Edit-cost frozen scan capacity overflows'}
 return [long]$slots
}
function Get-Phase8EditCostExtensionMinimum {
 param([string]$Fixture)
 # Each complete232-byte corpus stanza has one wikilink and one callout.
 # Prefixing x leaves these two matches intact. Nested attributes add storage.
 $matches=switch($Fixture){'mixed-10kb'{86}'mixed-100kb'{862}'mixed-1mb'{8620}default{throw 'Edit-cost extension fixture differs'}}
 return [long]$matches*72
}
function Assert-Phase8EditCostHello {
 param([string]$Line,[string]$RunId,[long]$ProcessId,[string]$Fixture,[string]$Role,[string]$Policy,[string]$Measurement,[int]$Samples,[int]$Warmups,[long]$SourceBytes,[string]$SourceDigest,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 if($RunId-cnotmatch '^[a-f0-9]{32}$'-or $ProcessId-le 0-or $Fixture-cnotin @('mixed-10kb','mixed-100kb','mixed-1mb')-or $Role-cnotin @('total','stages')-or $Policy-cnotin @('baseline','optimized')-or $Measurement-cnotin @('cpu','allocation')-or $Samples-lt 1-or $Samples-gt 10-or $Warmups-lt 0-or $Warmups-gt 3){throw 'Edit-cost expected identity differs'}
 $null=ConvertTo-Phase8EditCostDigest $SourceDigest
 $expected=@('HELLO',[string]$Protocol,$RunId,[string]$ProcessId,$Fixture,$Role,$Policy,$Measurement,[string]$SourceBytes,$SourceDigest,[string]$Samples,[string]$Warmups)-join ','
 if($Line-cne $expected){throw 'Edit-cost observed HELLO identity differs'}
}
function New-Phase8EditCostScopeState {
 @{last=0L;stack=[Collections.Generic.List[object]]::new()}
}
function Assert-Phase8EditCostBoundary {
 param([hashtable]$State,[string]$Kind,[long]$Seq,[long]$Parent,[string]$Stage,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 $roots=@('control_empty','control_busy','control_heap','flatten','edit_total')
 $children=@('source_release','parse','scan','blocks','delimiters','projection','caret_stops','frame_copy','display_copy','overlay_match')
 if($Kind-cnotin @('begin','end')-or $Seq-le 0-or $Parent-lt 0){throw 'Edit-cost boundary fields differ'}
 if($Kind-ceq 'begin'){
  $expectedParent=if($State.stack.Count){$State.stack[-1].seq}else{0L}
  if($Seq-ne $State.last+1-or $Parent-ne $expectedParent-or $State.stack.Count-gt $(if($Protocol-ge 2){3}else{2})){throw 'Edit-cost scope order/parent/depth differs'}
  $projectionStages=@('validation','source_text','owner_index','reveal_grouping','reveal_materialize','conceal_spans','structural_padding','builtin_candidates','extension_candidates','normalize_ownership','shadow_filter','overlap_check','map','materialize','project_blocks','project_styles','project_widgets')|ForEach-Object {'projection.'+$_}
  $validStage=if($State.stack.Count-eq 0){$Stage-cin $roots}elseif($State.stack.Count-eq 1){$State.stack[0].stage-ceq 'edit_total'-and $Stage-cin $children}elseif($State.stack[-1].stage-ceq 'projection'){$Stage-cin $projectionStages}elseif($Protocol-ge 3-and $State.stack[-1].stage-ceq 'parse'){$Stage-cin @('parse.source_text','parse.parser_init','parse.stream_build','parse.source_drop')}elseif($Protocol-ge 3-and $State.stack[-1].stage-ceq 'scan'){$Stage-cin @('scan.validation','scan.source_text','scan.protected_ranges','scan.scanner.0','scan.candidate_filter.0','scan.pending_sort','scan.conflict_merge','scan.final_sort')}elseif($Protocol-ge 3-and $State.stack[-1].stage-ceq 'scan.scanner.0'){$Stage-cin @('scan.comments','scan.wikilinks','scan.highlights','scan.callouts','scan.block_ids')}elseif($Protocol-ge 2-and $State.stack[-1].stage-ceq 'caret_stops'){$Stage-cin @('caret.prepare','caret.materialize','caret.compact')}else{$Protocol-ge 2-and $State.stack[-1].stage-ceq 'projection.reveal_grouping'-and $Stage-cin @('reveal.btree','reveal.assign','reveal.sort','reveal.collect')}
  if(-not $validStage){throw 'Edit-cost scope stage differs'}
  $State.stack.Add([pscustomobject]@{seq=$Seq;parent=$Parent;stage=$Stage});$State.last=$Seq
 }else{
  if($State.stack.Count-eq 0){throw 'Edit-cost scope has no open begin'}
  $open=$State.stack[-1]
  if($open.seq-ne $Seq-or $open.parent-ne $Parent-or $open.stage-cne $Stage){throw 'Edit-cost scope close differs'}
  $State.stack.RemoveAt($State.stack.Count-1)
 }
}
function Get-Phase8EditCostCpuDelta {
 param($Before,$After,[decimal]$ObserverNs,[int]$LogicalProcessors)
 if($ObserverNs-lt 0-or $LogicalProcessors-lt 1-or $LogicalProcessors-gt 1024){throw 'Edit-cost observer bounds differ'}
 $beforeUser=ConvertTo-Phase8EditCostNumber ([string]$Before.user_100ns)
 $beforeKernel=ConvertTo-Phase8EditCostNumber ([string]$Before.kernel_100ns)
 $afterUser=ConvertTo-Phase8EditCostNumber ([string]$After.user_100ns)
 $afterKernel=ConvertTo-Phase8EditCostNumber ([string]$After.kernel_100ns)
 if($afterUser-lt $beforeUser-or $afterKernel-lt $beforeKernel){throw 'Edit-cost CPU counter moved backward'}
 $user=([decimal]$afterUser-$beforeUser)*100;$kernel=([decimal]$afterKernel-$beforeKernel)*100
 if($user+$kernel-gt $ObserverNs*$LogicalProcessors+31250000){throw 'Edit-cost CPU exceeds observer/process bound'}
 [pscustomobject]@{user_ns=$user;kernel_ns=$kernel;process_ns=($user+$kernel)}
}
function Read-Phase8EditCostRecords {
 param([string[]]$Lines,[object[]]$Cpu,$Capture,$Process,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 . (Join-Path $PSScriptRoot phase8-native-models.ps1)
 $m=$Capture;$p=$Process;$run=[string]$m.run_id
 if(($Protocol-ge 2-and $m.protocol-ne $Protocol)-or ($Protocol-eq 1-and $m.ContainsKey('protocol')-and $m.protocol-ne 1)){throw 'Edit-cost capture protocol differs'}
 $fixture=Get-Phase8NativeFixture $m.fixture
 if($m.schema-ne 1-or $p.schema-ne 1-or $p.run_id-cne $run-or $p.status-cne 'completed'-or $p.exit_code-ne 0-or $p.done-isnot [bool]-or -not $p.done-or $p.error-or $m.allocation_counter-isnot [bool]-or $m.allocation_counter-ne ($m.measurement-ceq 'allocation')){throw 'Edit-cost outcome/build identity differs'}
 foreach($name in @('pid','process_creation_100ns','process_exit_100ns','observed_peak_working_set_bytes','user_100ns','kernel_100ns','stopwatch_frequency','logical_processors','started_tick','done_tick','exit_tick')){$null=ConvertTo-Phase8EditCostNumber ([string]$p[$name])}
 $elapsed=0.0
 if(-not [double]::TryParse([string]$p.elapsed_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$elapsed)-or -not [double]::IsFinite($elapsed)-or $elapsed-le 0-or $elapsed-gt 90000-or $p.timeout_seconds-ne 90-or $p.max_working_set_bytes-ne 1500000000-or $p.shutdown_grace_seconds-ne 5-or [long]$p.observed_peak_working_set_bytes-le 0-or [long]$p.observed_peak_working_set_bytes-gt 1500000000-or [long]$p.process_exit_100ns-le [long]$p.process_creation_100ns-or [decimal]$p.process_exit_100ns-[decimal]$p.process_creation_100ns-gt 900000000-or $p.stopwatch_frequency-le 0-or $p.logical_processors-lt 1-or $p.logical_processors-gt 1024){throw 'Edit-cost process guards/lifetime differ'}
 if([long]$p.done_tick-lt [long]$p.started_tick-or [long]$p.exit_tick-lt [long]$p.done_tick-or ([decimal]$p.exit_tick-[decimal]$p.done_tick)/[decimal]$p.stopwatch_frequency-gt 5-or ([decimal]$p.exit_tick-[decimal]$p.started_tick)/[decimal]$p.stopwatch_frequency-gt 90){throw 'Edit-cost observed shutdown/lifetime guard differs'}
 $lifetimeNs=([decimal]$p.process_exit_100ns-[decimal]$p.process_creation_100ns)*100
 if(([decimal]$p.user_100ns+[decimal]$p.kernel_100ns)*100-gt $lifetimeNs*[decimal]$p.logical_processors+31250000){throw 'Edit-cost final CPU exceeds process lifetime'}
 Assert-Phase8EditCostHello -Line $Lines[0] -RunId $run -ProcessId $p.pid -Fixture $m.fixture -Role $m.role -Policy $m.policy -Measurement $m.measurement -Samples $m.samples -Warmups $m.warmups -SourceBytes $fixture.source_bytes -SourceDigest $fixture.source_digest -Protocol $Protocol
 $expected=[Collections.Generic.List[object]]::new();$scopes=[Collections.Generic.List[object]]::new();$proofs=[Collections.Generic.List[object]]::new()
 $private=@('validation','source_text','owner_index','reveal_grouping','reveal_materialize','conceal_spans','structural_padding','builtin_candidates','extension_candidates','normalize_ownership','shadow_filter','overlap_check','map','materialize','project_blocks','project_styles','project_widgets')
 $hostStages=@('source_release','parse','scan','blocks','delimiters','projection','caret_stops','frame_copy','display_copy','overlay_match')
 function Add-EditScope([string]$Stage,[long]$Parent,[string]$Kind,[int]$Sample){
  $scope=@{seq=($scopes.Count+1);parent=$Parent;stage=$Stage;kind=$Kind;sample=$Sample};$scopes.Add($scope)
  $expected.Add(@{type='BEGIN';scope=$scope})
  if($m.role-ceq 'stages'-and $Stage-ceq 'edit_total'){foreach($child in $hostStages){Add-EditScope $child $scope.seq $Kind $Sample}}
  if($m.role-ceq 'stages'-and $Stage-ceq 'projection'){foreach($child in $private){Add-EditScope ('projection.'+$child) $scope.seq $Kind $Sample}}
  if($m.role-ceq 'stages'-and $Protocol-ge 2){
   if($Stage-ceq 'caret_stops'){foreach($child in @('caret.prepare','caret.materialize','caret.compact')){Add-EditScope $child $scope.seq $Kind $Sample}}
   if($Stage-ceq 'projection.reveal_grouping'){$detail=if($Protocol-eq 2-and $m.policy-ceq 'baseline'){@('reveal.btree')}else{@('reveal.assign','reveal.sort','reveal.collect')};foreach($child in $detail){Add-EditScope $child $scope.seq $Kind $Sample}}
  }
  if($m.role-ceq 'stages'-and $Protocol-ge 3){
   $extra=switch($Stage){parse{@('parse.source_text','parse.parser_init','parse.stream_build','parse.source_drop')}scan{@('scan.validation','scan.source_text','scan.protected_ranges','scan.scanner.0','scan.candidate_filter.0','scan.pending_sort','scan.conflict_merge','scan.final_sort')}'scan.scanner.0'{@('scan.comments','scan.wikilinks','scan.highlights','scan.callouts','scan.block_ids')}default{@()}}
   foreach($child in $extra){Add-EditScope $child $scope.seq $Kind $Sample}
  }
  $expected.Add(@{type='END';scope=$scope})
 }
 for($i=0;$i-lt 4;$i++){
  $stage=@('control_empty','control_busy','control_heap','flatten')[$i]
  Add-EditScope $stage 0 control $i
  $expected.Add(@{type='ROW';scope=$scopes[-1]});$expected.Add(@{type='CONTROL';name=@('empty','busy','heap','flatten')[$i]})
 }
 $expected.Add(@{type='PROOF';kind='startup';sample=0;point='before';revision=0;edited=$false})
 for($i=0;$i-lt $m.warmups+$m.samples;$i++){
  $kind=if($i-lt $m.warmups){'warmup'}else{'sample'};$sample=if($i-lt $m.warmups){$i}else{$i-$m.warmups}
  $start=$scopes.Count;Add-EditScope edit_total 0 $kind $sample
  for($j=$start;$j-lt $scopes.Count;$j++){$expected.Add(@{type='ROW';scope=$scopes[$j]})}
  $expected.Add(@{type='PROOF';kind=$kind;sample=$sample;point='edit';revision=(2*$i+1);edited=$true})
  $expected.Add(@{type='PROOF';kind=$kind;sample=$sample;point='reset';revision=(2*$i+2);edited=$false})
 }
 $expected.Add(@{type='DONE'})
 if($Lines.Count-ne $expected.Count+1-or $Cpu.Count-ne $scopes.Count*2){throw 'Edit-cost record/boundary membership differs'}
 $cpuIndex=0;$lastTick=-1L;$lastUser=0L;$lastKernel=0L;$beforeProof=$null
 for($i=0;$i-lt $expected.Count;$i++){
  $e=$expected[$i];$parts=$Lines[$i+1]-split ','
  if($parts.Count-lt 3-or $parts[0]-cne $e.type-or $parts[1]-cne [string]$Protocol-or $parts[2]-cne $run){throw 'Edit-cost wire order/identity differs'}
  if($e.type-cin @('BEGIN','END')){
   $s=$e.scope;$identity=@($s.seq,$s.parent,$s.stage,$s.kind,$s.sample)-join ','
   if($parts.Count-ne 8-or ($parts[3..7]-join ',')-cne $identity){throw 'Edit-cost scope identity differs'}
   $c=$Cpu[$cpuIndex];$cpuIndex++
   if($c.point-cne $e.type-or $c.run_id-cne $run-or (@($c.seq,$c.parent,$c.stage,$c.kind,$c.sample)-join ',')-cne $identity){throw 'Edit-cost CPU boundary identity differs'}
   foreach($name in @('user_100ns','kernel_100ns','observer_tick','working_set_bytes')){$null=ConvertTo-Phase8EditCostNumber ([string]$c.$name)}
   $tick=[long]$c.observer_tick;$user=[long]$c.user_100ns;$kernel=[long]$c.kernel_100ns;$memory=[long]$c.working_set_bytes
   if($tick-le $lastTick-or $tick-lt [long]$p.started_tick-or $tick-gt [long]$p.done_tick-or $user-lt $lastUser-or $kernel-lt $lastKernel-or $user-gt [long]$p.user_100ns-or $kernel-gt [long]$p.kernel_100ns-or $memory-le 0-or $memory-gt [long]$p.observed_peak_working_set_bytes){throw 'Edit-cost CPU/time/memory counters differ'}
   $lastTick=$tick;$lastUser=$user;$lastKernel=$kernel
   $s[$e.type]=$c
  }elseif($e.type-ceq 'ROW'){
   $s=$e.scope
   if($parts.Count-ne $(if($Protocol-ge 3){37}elseif($Protocol-eq 2){29}else{21})-or ($parts[3..7]-join ',')-cne (@($s.seq,$s.parent,$s.kind,$s.sample,$s.stage)-join ',')){throw 'Edit-cost row identity differs'}
   $names=@('wall_ns','allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated','source_calls','source_input_bytes','source_chunks','source_wall_ns','source_generation','source_overflowed')
   if($Protocol-ge 2){$names+=@('work_generation','grapheme_passes','grapheme_bytes','boundary_emits','owner_queries','reveal_groups','reveal_slots','work_overflowed')}
   if($Protocol-ge 3){$names+=@('inline_groups','markdown_generation','parse_events','parse_nodes','scan_candidates','scan_accepted','scan_match_slots','markdown_overflowed')}
   for($j=0;$j-lt $names.Count;$j++){
    $text=$parts[$j+8];$value=0L
    if($names[$j]-ceq 'bytes_reallocated'){
     if($text-cnotmatch '^(0|-?[1-9][0-9]*)$'-or -not [long]::TryParse($text,[ref]$value)){throw 'Edit-cost signed allocation counter differs'}
    }else{$value=ConvertTo-Phase8EditCostNumber $text}
    $s[$names[$j]]=$value
   }
   $observer=([decimal]$s.END.observer_tick-[decimal]$s.BEGIN.observer_tick)*1000000000/[decimal]$p.stopwatch_frequency
   $delta=Get-Phase8EditCostCpuDelta $s.BEGIN $s.END $observer $p.logical_processors
   $s.process_ns=$delta.process_ns;$s.user_ns=$delta.user_ns;$s.kernel_ns=$delta.kernel_ns;$s.observer_ns=$observer
   $calls=if($s.stage-ceq 'flatten'){1}elseif($s.stage-ceq 'edit_total'){5}elseif($s.stage-cin @('parse','scan','blocks','delimiters','projection','projection.source_text')-or ($Protocol-ge 3-and $s.stage-cin @('parse.source_text','scan.source_text'))){1}else{0}
   $width=if($s.stage-ceq 'flatten'){$fixture.source_bytes}else{$fixture.source_bytes+1}
   if($s.wall_ns-gt $observer-or $s.source_wall_ns-gt $s.wall_ns-or $s.source_generation-ne 1-or $s.source_overflowed-ne 0-or $s.source_calls-ne $calls-or $s.source_input_bytes-ne $calls*$width-or ($calls-eq 0-and ($s.source_chunks-ne 0-or $s.source_wall_ns-ne 0))-or ($calls-gt 0-and ($s.source_chunks-lt $calls-or $s.source_chunks-gt $s.source_input_bytes))){throw 'Edit-cost source work/wall bounds differ'}
   if($m.measurement-ceq 'cpu'-and @($names[1..6]|Where-Object {$s[$_]-ne 0}).Count){throw 'Edit-cost allocation data in ordinary CPU build'}
   if($m.measurement-ceq 'allocation'-and ($s.allocations-lt $s.source_calls-or $s.bytes_allocated-lt $s.source_input_bytes)){throw 'Edit-cost owned source copy allocation minimum differs'}
  }elseif($e.type-ceq 'CONTROL'){
   if($parts.Count-ne 5-or $parts[3]-cne $e.name){throw 'Edit-cost control identity differs'}
   $null=ConvertTo-Phase8EditCostDigest $parts[4]
   if(($e.name-ceq 'empty'-and $parts[4]-cne '0')-or ($e.name-ceq 'heap'-and $parts[4]-cne '9996269761466311461')-or ($e.name-ceq 'flatten'-and $parts[4]-cne $fixture.source_digest)){throw 'Edit-cost control result differs'}
  }elseif($e.type-ceq 'PROOF'){
   $bytes=$fixture.source_bytes+[int]$e.edited;$caret=[int]$e.edited;$digest=if($e.edited){$fixture.edit_digest}else{$fixture.source_digest}
   if($parts.Count-ne $(if($Protocol-ge 3){26}elseif($Protocol-eq 2){24}else{23})-or ($parts[3..9]-join ',')-cne (@($e.kind,$e.sample,$e.point,$e.revision,$bytes,$caret,$digest)-join ',')){throw 'Edit-cost source/revision/selection proof differs'}
   foreach($j in @(10,14,15,16,17,18,19,21,22)){$null=ConvertTo-Phase8EditCostNumber $parts[$j]}
   if($Protocol-ge 2){$capacity=ConvertTo-Phase8EditCostNumber $parts[23];if($capacity-le 0){throw 'Edit-cost reveal proof capacity is impossible for these nonempty fixtures'}}
   if($Protocol-ge 3){$extensionHeap=ConvertTo-Phase8EditCostNumber $parts[24];if($extensionHeap-lt (Get-Phase8EditCostExtensionMinimum $m.fixture)){throw 'Edit-cost extension proof below fixture output storage'};$null=ConvertTo-Phase8EditCostDigest $parts[25]}
   foreach($j in 11..13){$null=ConvertTo-Phase8EditCostDigest $parts[$j]}
   if($parts[20]-cne 'projected'-or [long]$parts[18]-lt [long]$parts[17]-or [long]$parts[19]-lt [long]$parts[14]-or [long]$parts[22]-lt [long]$parts[10]-or [long]$parts[10]-ne [long]$parts[17]-or [long]$parts[14]-le 0-or [long]$parts[16]-ne 4*[long]$parts[14]){throw 'Edit-cost proof capacities/status/affinities differ'}
   if($null-eq $beforeProof){$beforeProof=$parts}
   if(-not $e.edited-and ($parts[10..17]-join ',')-cne ($beforeProof[10..17]-join ',')){throw 'Edit-cost reset semantics differ'}
   $proof=[pscustomobject]@{kind=$e.kind;sample=$e.sample;point=$e.point;revision=$e.revision;source_bytes=$bytes;source_digest=$digest;display_bytes=[long]$parts[10];display_digest=$parts[11];projection_digest=$parts[12];caret_digest=$parts[13];stops=[long]$parts[14];widgets=[long]$parts[15];projection_capacity=[long]$parts[18];stop_capacity=[long]$parts[19];widget_heap_bytes=[long]$parts[21];display_capacity=[long]$parts[22]}
   if($Protocol-ge 2){$proof|Add-Member -NotePropertyName reveal_heap_bytes -NotePropertyValue ([long]$parts[23])}
   if($Protocol-ge 3){$proof|Add-Member extension_heap_bytes ([long]$parts[24]);$proof|Add-Member extension_digest $parts[25]}
   $proofs.Add($proof)
  }elseif($Lines[$i+1]-cne ('DONE,'+$Protocol+','+$run+','+$m.samples+','+$m.warmups)){throw 'Edit-cost completion differs'}
 }
 if($Protocol-ge 2){Assert-Phase8TraversalWork -Scopes $scopes -Proofs $proofs -Capture $m -Protocol $Protocol}
 foreach($s in $scopes){
  if($s.parent){
   $parent=$scopes[$s.parent-1];if($s.wall_ns-gt $parent.wall_ns-or $s.process_ns-gt $parent.process_ns+31250000-or $s.source_chunks-gt $parent.source_chunks){throw 'Edit-cost child exceeds inclusive parent'}
   if($m.measurement-ceq 'allocation'){foreach($field in @('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated')){if($s[$field]-gt $parent[$field]){throw 'Edit-cost child allocation exceeds inclusive parent'}}}
  }
 }
 if($scopes[0].process_ns-gt 31250000-or $scopes[1].process_ns-lt 62500000-or $scopes[1].wall_ns-lt 150000000){throw 'Edit-cost CPU calibration differs'}
 if($m.measurement-ceq 'allocation'-and ($scopes[2].allocations-lt 1-or $scopes[2].bytes_allocated-lt 4096-or $scopes[2].deallocations-lt 1-or $scopes[2].bytes_deallocated-lt 4096-or $scopes[3].allocations-lt 1-or $scopes[3].bytes_allocated-lt $fixture.source_bytes)){throw 'Edit-cost allocation calibration differs'}
 [pscustomobject]@{rows=@($scopes|ForEach-Object {[pscustomobject]$_});proofs=$proofs.ToArray()}
}

function Assert-Phase8TraversalWork {
 param($Scopes,$Proofs,$Capture,[ValidateSet(2,3,4,5)][int]$Protocol=2)
 $fields=@('grapheme_passes','grapheme_bytes','boundary_emits','owner_queries','reveal_groups','reveal_slots')
 if($Protocol-ge 3){$fields+=@('inline_groups');Assert-Phase8MarkdownWork $Scopes $Proofs $Capture -Protocol $Protocol}
 foreach($s in $Scopes){
  if($Protocol-ge 3-and ($s.inline_groups-gt $s.reveal_groups-or ($Protocol-eq 3-and $Capture.policy-ceq 'baseline'-and $s.inline_groups-ne 0))){throw 'Edit-cost inline grouping policy/work differs'}
  if($s.work_generation-ne 1-or $s.work_overflowed-ne 0){throw 'Edit-cost traversal epoch/overflow differs'}
  if($s.parent){$parent=$Scopes[$s.parent-1];foreach($field in $fields){if($s[$field]-gt $parent[$field]){throw 'Edit-cost traversal child exceeds inclusive parent'}}}
  $children=@($Scopes|Where-Object parent -EQ $s.seq)
  if($children.Count){foreach($field in $fields){$sum=0L;foreach($child in $children){if([long]$child[$field]-gt [long]::MaxValue-$sum){throw 'Edit-cost child work sum overflow'};$sum+=[long]$child[$field]};if($sum-ne $s[$field]){throw 'Edit-cost traversal direct child sum differs'}}}
  if($s.stage-ceq 'reveal.assign'-and ($s.reveal_groups-or $s.reveal_slots-or ($Protocol-ge 3-and $s.inline_groups))){throw 'Edit-cost assign leaf emitted collection work'}
  if($s.stage-ceq 'reveal.collect'-and $s.owner_queries){throw 'Edit-cost collect leaf emitted owner queries'}
  $caret=$s.stage-cin @('edit_total','caret_stops','caret.prepare','caret.materialize')
  $group=$s.stage-cin @('edit_total','projection','projection.reveal_grouping','reveal.btree','reveal.assign','reveal.collect')
  if(-not $caret-and ($s.grapheme_passes-or $s.grapheme_bytes-or $s.boundary_emits)){throw 'Edit-cost unexpected grapheme work'}
  if(-not $group-and ($s.owner_queries-or $s.reveal_groups-or $s.reveal_slots-or ($Protocol-ge 3-and $s.inline_groups))){throw 'Edit-cost unexpected reveal work'}
  if($caret){
   $proof=@($Proofs|Where-Object {$_.kind-ceq $s.kind-and $_.sample-eq $s.sample-and $_.point-ceq 'edit'})
   if($proof.Count-ne 1){throw 'Edit-cost work proof membership differs'}
   $passes=if($s.stage-ceq 'caret.prepare'){[int]($Protocol-eq 2-and $Capture.policy-ceq 'baseline')}elseif($s.stage-ceq 'caret.materialize'){1}else{1+[int]($Protocol-eq 2-and $Capture.policy-ceq 'baseline')}
   $emits=if($s.stage-ceq 'caret.prepare'){0}else{$proof[0].stops}
   if($s.grapheme_passes-ne $passes-or $s.grapheme_bytes-ne $passes*$proof[0].display_bytes-or $s.boundary_emits-ne $emits){throw 'Edit-cost grapheme visit/emission work differs'}
  }
  if($s.stage-cin @('edit_total','projection','projection.reveal_grouping','reveal.btree')){
   if($s.owner_queries-lt $s.reveal_groups-or ($s.reveal_slots+$(if($Protocol-ge 3){$s.inline_groups}else{0}))-lt $s.owner_queries-or $s.reveal_groups-le 0){throw 'Edit-cost grouping work bounds differ'}
  }
  if($s.stage-ceq 'edit_total'){
   $proof=@($Proofs|Where-Object {$_.kind-ceq $s.kind-and $_.sample-eq $s.sample-and $_.point-ceq 'edit'})[0]
   [decimal]$outer=$s.reveal_groups
   if($Protocol-eq 2-and $Capture.policy-ceq 'baseline'){$outer=4;while($outer-lt [decimal]$s.reveal_groups){$outer*=2}}
   # Protocol2 freezes the x64 Rust1.90 layout and these collection policies.
   $expectedHeap=$outer*40+[decimal]$s.reveal_slots*12
   if([decimal]$proof.reveal_heap_bytes-ne $expectedHeap){throw 'Edit-cost reveal retained proof disagrees with work/layout'}
  }
  if(($Protocol-ge 3-or $Capture.policy-ceq 'optimized')-and $s.stage-cin @('edit_total','projection','projection.reveal_grouping')-and ($s.reveal_slots+$(if($Protocol-ge 3){$s.inline_groups}else{0}))-ne $s.owner_queries){throw 'Edit-cost exact delimiter slot work differs'}
 }
}

function Assert-Phase8MarkdownWork {
 param($Scopes,$Proofs,$Capture,[ValidateSet(3,4,5)][int]$Protocol=3)
 $fields=@('parse_events','parse_nodes','scan_candidates','scan_accepted','scan_match_slots')
 foreach($s in $Scopes){
  if($s.markdown_generation-ne 1-or $s.markdown_overflowed-ne 0){throw 'Edit-cost markdown epoch/overflow differs'}
  if($s.parent){$parent=$Scopes[$s.parent-1];foreach($field in $fields){if($s[$field]-gt $parent[$field]){throw 'Edit-cost markdown child exceeds inclusive parent'}}}
  $children=@($Scopes|Where-Object parent -EQ $s.seq)
  # Candidate count is recorded on callback return, after its builtin children.
  if($children.Count-and $s.stage-cne 'scan.scanner.0'){
   foreach($field in $fields){[decimal]$sum=0;foreach($child in $children){$sum+=[decimal]$child[$field]};if($sum-ne [decimal]$s[$field]){throw 'Edit-cost markdown direct child sum differs'}}
  }
  if($s.stage-cnotin @('edit_total','parse','parse.stream_build')-and ($s.parse_events-or $s.parse_nodes)){throw 'Edit-cost unexpected parse leaf work'}
  if($s.stage-cnotin @('edit_total','scan','scan.scanner.0')-and $s.scan_candidates){throw 'Edit-cost unexpected candidate leaf work'}
  if($s.stage-cnotin @('edit_total','scan','scan.conflict_merge')-and ($s.scan_accepted-or $s.scan_match_slots)){throw 'Edit-cost unexpected accepted leaf work'}
  if($s.stage-cin @('edit_total','parse','parse.stream_build')-and ($s.parse_events-le 0-or $s.parse_nodes-le 1-or $s.parse_nodes-gt $s.parse_events+1)){throw 'Edit-cost parse work bounds differ'}
  if($s.stage-cin @('edit_total','scan')-and ($s.scan_accepted-gt $s.scan_candidates-or $s.scan_match_slots-lt $s.scan_accepted)){throw 'Edit-cost scanner work/capacity bounds differ'}
  if($s.stage-cin @('edit_total','scan','scan.conflict_merge')-and $s.scan_match_slots-ne (Get-Phase8EditCostScanSlots $s.scan_accepted $Capture.policy -Protocol $Protocol)){throw 'Edit-cost scanner output differs from frozen storage policy'}
  if($s.stage-ceq 'edit_total'){
   $proof=@($Proofs|Where-Object {$_.point-ceq 'edit'-and $_.kind-ceq $s.kind-and $_.sample-eq $s.sample})
   # Frozen64-bit ExtensionMatch occupies72bytes; nested owned storage adds bytes.
   if($proof.Count-ne 1-or [decimal]$proof[0].extension_heap_bytes-lt [decimal]$s.scan_match_slots*72){throw 'Edit-cost extension heap proof below measured output storage'}
  }
 }
 # Work is deterministic for every edit, including warmups. A median must not
 # hide one malformed occurrence before cross-process agreement is checked.
 $roots=@($Scopes|Where-Object stage -CEQ edit_total)
 foreach($field in @('source_calls','source_input_bytes','source_chunks','owner_queries','reveal_groups','reveal_slots','inline_groups')+$fields){
  if(@($roots|ForEach-Object {[string]$_.$field}|Select-Object -Unique).Count-ne 1){throw "Edit-cost occurrence work differs before aggregation: $field"}
 }
}
