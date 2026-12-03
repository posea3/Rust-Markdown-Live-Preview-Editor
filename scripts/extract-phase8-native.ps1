#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory,[switch]$AllowDevelopment)
$ErrorActionPreference='Stop'
$outputs=@('verification.json','intervals.csv','summary.csv','preparation-summary.csv')
$Directory=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Directory))
if(-not(Test-Path -LiteralPath $Directory -PathType Container)-or ((Get-Item -LiteralPath $Directory -Force).Attributes-band [IO.FileAttributes]::ReparsePoint)){throw 'Native run ownership directory differs'}
$marker=Join-Path $Directory '.native-profile-run';$ownerCapture=Join-Path $Directory capture.json
foreach($path in @($marker,$ownerCapture)){
 if(-not(Test-Path -LiteralPath $path -PathType Leaf)-or ((Get-Item -LiteralPath $path -Force).Attributes-band [IO.FileAttributes]::ReparsePoint)){throw 'Native run ownership marker/capture missing or linked'}
}
$ownerRun=[IO.File]::ReadAllText($marker).Trim()
$owner=Get-Content -LiteralPath $ownerCapture -Raw|ConvertFrom-Json
if($ownerRun-cnotmatch '^[a-f0-9]{32}$'-or $owner.run_id-cne $ownerRun-or $owner.features-cne 'native-host-profiling'-or $owner.schema-notin @(2,3,4,5,6)){throw 'Native run ownership binding differs'}
foreach($file in $outputs){
 $path=Join-Path $Directory $file
 if(Test-Path -LiteralPath $path){if(-not(Test-Path -LiteralPath $path -PathType Leaf)-or ((Get-Item -LiteralPath $path -Force).Attributes-band [IO.FileAttributes]::ReparsePoint)){throw 'Native owned output is not a regular file'}}
}
foreach($file in $outputs){$path=Join-Path $Directory $file;if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
. (Join-Path $PSScriptRoot 'phase8-native-models.ps1')
function N($text){$n=0L;if([string]$text-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$text,[ref]$n)){throw 'Native integer is invalid'};return [decimal]$n}
function D($text){$n=0UL;if([string]$text-cnotmatch '^[0-9]+$'-or -not [UInt64]::TryParse([string]$text,[ref]$n)){throw 'Native digest is invalid'};return [string]$text}
function Csv($name,$header){
 $path=Join-Path $Directory $name
 if((Get-Item -LiteralPath $path).Length-gt 20000000){throw 'Native CSV exceeds bound'}
 $text=[IO.File]::ReadAllText($path);if(-not $text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'Native CSV has an unconfirmed tail'}
 $lines=@($text.Replace("`r`n","`n").TrimEnd("`n")-split "`n");$width=($header-split '\|').Count
 foreach($line in $lines){if(($line-split ',').Count-ne $width){throw 'Native CSV column membership differs'}}
 $rows=@($text|ConvertFrom-Csv)
 if($rows.Count-eq 0-or $rows.Count-gt 20000-or ($rows[0].PSObject.Properties.Name-join '|')-cne $header){throw 'Native CSV schema/membership differs'}
 return $rows
}
function Median($values){$v=@($values|Sort-Object);$mid=[int][Math]::Floor($v.Count/2);if($v.Count%2){return $v[$mid]};return ($v[$mid-1]+$v[$mid])/2}
$m=Get-Content -LiteralPath (Join-Path $Directory 'metadata.json') -Raw|ConvertFrom-Json
$p=Get-Content -LiteralPath (Join-Path $Directory 'process.json') -Raw|ConvertFrom-Json
if($m.schema-notin @(2,3,4,5,6)-or $m.run_id-cnotmatch '^[a-f0-9]{32}$'-or $m.role-cnotin @('total','stages')-or $m.binary_sha256-cnotmatch '^[A-F0-9]{64}$'-or (-not $AllowDevelopment-and $m.source_commit-cnotmatch '^[a-f0-9]{40}$')){throw 'Native run metadata differs'}
if($m.schema-in @(3,4,5,6)){. (Join-Path $PSScriptRoot 'phase8-native-preparation.ps1')}else{$outputs=@('verification.json','intervals.csv','summary.csv')}
if($m.schema-eq 4){. (Join-Path $PSScriptRoot 'phase8-native-anchor-layout.ps1')}
if($m.schema-eq 5){. (Join-Path $PSScriptRoot 'phase8-native-refresh-reuse.ps1')}
if($m.schema-eq 6){. (Join-Path $PSScriptRoot 'phase8-native-first-refresh.ps1')}
$capture=Get-Content -LiteralPath (Join-Path $Directory 'capture.json') -Raw|ConvertFrom-Json
if($capture.schema-ne $m.schema-or (Get-Content -LiteralPath (Join-Path $Directory '.native-profile-run') -Raw).Trim()-cne $m.run_id-or $capture.run_id-cne $m.run_id-or $capture.features-cne 'native-host-profiling'){throw 'Native fresh capture/run binding differs'}
if($m.schema-eq 2-and (($m.PSObject.Properties.Name-ccontains 'preparation')-or ($capture.PSObject.Properties.Name-ccontains 'preparation')-or (Test-Path -LiteralPath (Join-Path $Directory 'preparation.csv')))){throw 'Native protocol2 contains protocol3-only records'}
if($m.schema-in @(3,4,5,6)-and ($m.preparation-cnotin @('legacy','indexed')-or $capture.preparation-cne $m.preparation)){throw 'Native preparation strategy binding differs'}
if($m.schema-lt 4-and (($m.PSObject.Properties.Name-ccontains 'anchor_layout')-or ($capture.PSObject.Properties.Name-ccontains 'anchor_layout')-or ($p.PSObject.Properties.Name-ccontains 'process_exit_100ns'))){throw 'Native protocol contains protocol4-only fields'}
if($m.schema-ge 4-and ($m.preparation-cne 'indexed'-or $m.anchor_layout-cnotin @('baseline','optimized')-or $capture.anchor_layout-cne $m.anchor_layout)){throw 'Native anchor-layout policy binding differs'}
if($m.schema-lt 5-and (($m.PSObject.Properties.Name-ccontains 'refresh_reuse')-or ($capture.PSObject.Properties.Name-ccontains 'refresh_reuse'))){throw 'Native protocol contains protocol5-only fields'}
if($m.schema-ge 5-and ($m.anchor_layout-cne 'optimized'-or $m.refresh_reuse-cnotin @('baseline','optimized')-or $capture.refresh_reuse-cne $m.refresh_reuse)){throw 'Native refresh-reuse policy binding differs'}
if($m.schema-lt 6-and (($m.PSObject.Properties.Name-ccontains 'first_refresh')-or ($capture.PSObject.Properties.Name-ccontains 'first_refresh')-or ($m.PSObject.Properties.Name-ccontains 'action')-or ($capture.PSObject.Properties.Name-ccontains 'action'))){throw 'Native protocol contains protocol6-only fields'}
if($m.schema-eq 6-and ($m.refresh_reuse-cne 'optimized'-or $m.first_refresh-cnotin @('baseline','optimized')-or $capture.first_refresh-cne $m.first_refresh-or $m.action-cnotin @('edit','selection')-or $capture.action-cne $m.action)){throw 'Native first-refresh policy/action binding differs'}
foreach($field in @('source_commit','binary_sha256','fixture','role','samples','warmups')){if([string]$capture.$field-cne [string]$m.$field){throw 'Native capture metadata binding differs'}}
if(-not $AllowDevelopment){
 $manifest=Join-Path $Directory 'build-manifest.json'
 if($capture.formal-isnot [bool]-or -not $capture.formal-or $capture.source_dirty-isnot [bool]-or $capture.source_dirty-or $capture.build_manifest_sha256-cne (Get-FileHash -LiteralPath $manifest).Hash){throw 'Native frozen manifest binding differs'}
 $build=Get-Content -LiteralPath $manifest -Raw|ConvertFrom-Json
 if($build.schema-ne 2-or $build.source_commit-cne $m.source_commit-or $build.binary_sha256-cne $m.binary_sha256-or $build.features-cne 'native-host-profiling'){throw 'Native producer manifest differs'}
 . (Join-Path $PSScriptRoot 'phase8-native-provenance.ps1')
 Assert-Phase8NativeProducerProtocol -Build $build -Protocol $m.schema -Repository (Split-Path $PSScriptRoot -Parent)
}
$fixture=Get-Phase8NativeFixture $m.fixture
if((N $m.source_bytes)-ne $fixture.source_bytes-or (D $m.source_digest)-cne $fixture.source_digest){throw 'Native fixture identity differs'}
$samples=N $m.samples;$warmups=N $m.warmups;$pidValue=N $m.pid;$tid=N $m.thread_id;$frequency=N $m.stopwatch_frequency;$cores=N $m.logical_processors
if($samples-lt 1-or $samples-gt 10-or $warmups-gt 3-or $pidValue-eq 0-or $tid-eq 0-or (N $m.client_pid)-ne $pidValue-or (N $m.window_pid)-ne $pidValue-or (N $m.process_creation_100ns)-le 0-or (N $m.thread_creation_100ns)-lt (N $m.process_creation_100ns)-or $frequency-le 0-or $cores-lt 1-or $cores-gt 1024){throw 'Native owned process/thread/count identity differs'}
$elapsed=0.0
if($m.schema-eq 6-and (($p.PSObject.Properties.Name-cnotcontains 'shutdown_grace_seconds')-or [string]$p.shutdown_grace_seconds-cne '5')){throw 'Native shutdown guard differs'}
if($p.run_id-cne $m.run_id-or (N $p.pid)-ne $pidValue-or $p.status-cne 'completed'-or $p.exit_code-ne 0-or $p.done-isnot [bool]-or -not $p.done-or (N $p.timeout_seconds)-ne 90-or (N $p.max_working_set_bytes)-ne 1500000000-or (N $p.observed_peak_working_set_bytes)-le 0-or (N $p.observed_peak_working_set_bytes)-gt 1500000000-or -not [double]::TryParse([string]$p.elapsed_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$elapsed)-or -not [double]::IsFinite($elapsed)-or $elapsed-le 0-or $elapsed-gt 90000){throw 'Native process outcome/observed guard differs'}
$lifetimeMs=[decimal]$elapsed
if($m.schema-ge 4){
 $json=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText((Join-Path $Directory 'capture.json')))
 try{$lifetime=Get-Phase8NativeAnchorLifetime -Metadata $m -Process $p -StartedUtc $json.RootElement.GetProperty('started_utc').GetString()}finally{$json.Dispose()}
 if($lifetime.lifetime_ms-gt 95000){throw 'Native actual process lifetime exceeds guard envelope'}
 $lifetimeMs=$lifetime.lifetime_ms
}
$rows=@(Csv native.csv 'record|run_id|seq|parent|kind|sample|stage|wall_ns|thread_user_100ns|thread_kernel_100ns|process_user_100ns|process_kernel_100ns|observer_tick|thread_id')
$expectedRoots=@(@('startup','0','startup'),@('control','0','control_empty'),@('control','1','control_busy'),@('control','2','control_sleep'))
foreach($kind in @('warmup','sample')){$count=if($kind-ceq 'warmup'){$warmups}else{$samples};for($i=0;$i-lt $count;$i++){$expectedRoots+=,@($kind,[string]$i,'edit_total')}}
$allowed=@('layout_refresh','parse','scan','blocks','delimiters','projection','caret_stops','widget_sync','widget_reservations','asset_ready','accessibility','text_prepare','surface_acquire','queue_submit','present')
if($m.schema-in @(3,4,5,6)){$allowed+=@(Get-Phase8NativePreparationStages)}
if($m.schema-ge 4){$allowed+=@(Get-Phase8NativeAnchorLayoutStages)}
$counters=@('thread_user_100ns','thread_kernel_100ns','process_user_100ns','process_kernel_100ns','observer_tick')
$previous=@{};$stack=[Collections.Generic.List[object]]::new();$intervals=[Collections.Generic.List[object]]::new();$begins=@{};$next=0L;$rootIndex=0;$rootWall=[decimal]0;$rootIds=[Collections.Generic.List[long]]::new()
foreach($r in $rows){
 if($r.run_id-cne $m.run_id-or (N $r.thread_id)-ne $tid){throw 'Native row run/thread identity differs'}
 foreach($field in $counters){$value=N $r.$field;if($previous.ContainsKey($field)-and $value-lt $previous[$field]){throw 'Native cumulative counter decreased'};$previous[$field]=$value}
 $rowUi=(N $r.thread_user_100ns)+(N $r.thread_kernel_100ns);$rowProcess=(N $r.process_user_100ns)+(N $r.process_kernel_100ns)
 if($rowUi-gt (N $p.ui_cpu_100ns)-or $rowProcess-gt (N $p.process_cpu_100ns)-or $rowUi-gt $rowProcess+312500){throw 'Native endpoint/process lifetime CPU differs'}
 $id=N $r.seq;$parent=N $r.parent;$wall=N $r.wall_ns;$sample=N $r.sample
 if($r.record-ceq 'begin'){
  $next++;$expectedParent=if($stack.Count){$stack[-1].id}else{0}
  if($id-ne $next-or $parent-ne $expectedParent-or $wall-ne 0-or $stack.Count-gt 15){throw 'Native begin sequence/nesting differs'}
  if($parent-eq 0){
   if($rootIndex-ge $expectedRoots.Count-or (@($r.kind,$r.sample,$r.stage)-join '|')-cne ($expectedRoots[$rootIndex]-join '|')){throw 'Native root/control/sample membership differs'}
   $rootIndex++;$rootIds.Add([long]$id)
  }else{
   if($m.role-cne 'stages'-or $r.kind-cne $stack[0].row.kind-or $r.sample-cne $stack[0].row.sample-or $r.stage-cnotin $allowed-or $stack[0].row.kind-ceq 'control'-or @($stack|Where-Object {$_.row.stage-ceq $r.stage}).Count){throw 'Native child scope identity differs'}
  }
  $entry=[pscustomobject]@{id=$id;row=$r;root=$(if($stack.Count){$stack[0].id}else{$id});depth=$stack.Count;child_wall=[decimal]0}
  $stack.Add($entry);$begins[[string]$id]=$entry
 }elseif($r.record-ceq 'end'){
  if($stack.Count-eq 0-or $stack[-1].id-ne $id){throw 'Native scope ended out of order'}
  $entry=$stack[-1];$start=$entry.row
  foreach($field in @('parent','kind','sample','stage')){if($r.$field-cne $start.$field){throw 'Native end scope identity differs'}}
  $window=((N $r.observer_tick)-(N $start.observer_tick))*1000000000/$frequency
  $user=((N $r.thread_user_100ns)-(N $start.thread_user_100ns))*100;$kernel=((N $r.thread_kernel_100ns)-(N $start.thread_kernel_100ns))*100;$ui=$user+$kernel
  $process=(((N $r.process_user_100ns)+(N $r.process_kernel_100ns))-((N $start.process_user_100ns)+(N $start.process_kernel_100ns)))*100
  if($wall-gt $window+1000-or $wall-lt $entry.child_wall-or $ui-gt $window+31250000-or $process-gt ($window+31250000)*$cores-or $ui-gt $process+31250000){throw 'Native interval/counter bracket bounds differ'}
  if($parent-eq 0-and $r.stage-cin @('control_busy','control_sleep')-and $wall-lt 80000000){throw 'Native 80ms control wall bound differs'}
  $intervals.Add([pscustomobject]@{run_id=$m.run_id;fixture=$m.fixture;role=$m.role;seq=$id;parent=$parent;root=$entry.root;depth=$entry.depth;kind=$r.kind;sample=$sample;stage=$r.stage;wall_ns=$wall;ui_user_ns=$user;ui_kernel_ns=$kernel;ui_cpu_ns=$ui;process_cpu_ns=$process;observer_window_ns=$window;boundary_ns=($window-$wall);accounting_overshoot_ns=[Math]::Max([decimal]0,$ui-$wall);non_cpu_residual_ns=[Math]::Max([decimal]0,$wall-$ui);counter_relative_non_cpu_lower_ns=[Math]::Max([decimal]0,$wall-$ui-31250000)})
  $stack.RemoveAt($stack.Count-1);if($stack.Count){$stack[-1].child_wall+=$wall}else{$rootWall+=$wall}
 }else{throw 'Native unknown record kind'}
}
if($stack.Count-or $rootIndex-ne $expectedRoots.Count-or $rootWall-gt [decimal]$elapsed*1000000+1000000){throw 'Native incomplete roots or process wall bound'}
if((N $p.ui_cpu_100ns)-gt (N $p.process_cpu_100ns)+312500-or (N $p.ui_cpu_100ns)*100-gt [decimal]$elapsed*1000000+1000000000-or (N $p.process_cpu_100ns)*100-gt ([decimal]$elapsed*1000000+1000000000)*$cores){throw 'Native lifetime CPU bounds differ'}
if($m.schema-ge 4){
 Assert-Phase8NativeAnchorObserverSpan -Rows $rows -Frequency $frequency -ElapsedMs $elapsed -Lifetime $lifetime
 if($rootWall-gt $lifetimeMs*1000000+1000000-or (N $p.ui_cpu_100ns)*100-gt $lifetime.thread_lifetime_ms*1000000+31250000-or (N $p.process_cpu_100ns)*100-gt ($lifetimeMs*1000000+31250000)*$cores){throw 'Native actual lifetime counter bounds differ'}
}
foreach($root in $rootIds){
 $rootEntry=$begins[[string]$root]
 if($m.role-ceq 'stages'-and $rootEntry.row.kind-cne 'control'){
  $children=@($begins.Values|Where-Object {$_.root-eq $root-and $_.id-ne $root}|Sort-Object id)
  if($m.schema-eq 3){Assert-Phase8NativePreparationGraph -Children $children -Root $root;continue}
  if($m.schema-ge 4){
   # A source-changing edit and startup dirty the first text preparation.
   # Only the source-stable selection scenario can preserve the display.
   $unchangedText=$m.schema-eq 6-and $m.action-ceq 'selection'-and $rootEntry.row.kind-cne 'startup'
   Assert-Phase8NativeAnchorLayoutGraph -Children $children -Root $root -AllowProjectionOnly:($m.schema-eq 6) -AllowUnchangedText:$unchangedText;continue
  }
  $direct=@($children|Where-Object {$_.row.parent-ceq [string]$root})
  $graph=($direct|ForEach-Object {$_.row.stage})-join ','
  $attempt='asset_ready,layout_refresh,widget_sync,widget_reservations,(?:layout_refresh,)?accessibility,(?:text_prepare,)?surface_acquire,'
  if($graph-cnotmatch ('\A(?:layout_refresh,)*(?:'+$attempt+')+queue_submit,present\z')){throw 'Native render attempt/submit/present stage graph differs'}
  $parsed=0
  foreach($layout in ($direct|Where-Object {$_.row.stage-ceq 'layout_refresh'})){
   $chain=@($children|Where-Object {$_.row.parent-ceq [string]$layout.id})
   if($chain.Count){if(($chain|ForEach-Object {$_.row.stage})-join ','-cne 'parse,scan,blocks,delimiters,projection,caret_stops'){throw 'Native parser stage graph differs'};$parsed++}
  }
  if($parsed-eq 0-or @($children|Where-Object {$_.depth-gt 2-or ($_.depth-eq 2-and $begins[[string]$_.row.parent].row.stage-cne 'layout_refresh')}).Count){throw 'Native parser parent graph differs'}
 }
}
$contexts=@(Csv contexts.csv 'run_id|kind|sample|point|caret|anchor|selections|width|height|scale_bits|scroll_line|scroll_vertical_bits|scroll_horizontal_bits|reservations_digest')
$contextMap=@{};foreach($c in $contexts){$contextMap[(@($c.point,$c.kind,$c.sample)-join '|')]=$c}
$frames=@(Csv frames.csv 'run_id|record|kind|sample|source_bytes|source_digest|display_digest|revision|presents|projection_current|reference_digest|after_end_ack')
$expectedFrames=@($expectedRoots|Where-Object {$_[0]-cne 'control'})
$expectedRecords=@([pscustomobject]@{record='frame';kind='startup';sample='0';edited=$false;revision=0})
$expectedContexts=@([pscustomobject]@{kind='startup';sample='0';point='frame';caret=0})
for($i=1;$i-lt $expectedFrames.Count;$i++){
 $key=$expectedFrames[$i]
 foreach($record in @('frame','reset')){$edited=$record-ceq 'frame';$expectedRecords+=[pscustomobject]@{record=$record;kind=$key[0];sample=$key[1];edited=$edited;revision=$(if($m.schema-eq 6-and $m.action-ceq 'selection'){0}else{$i*2-[int]$edited})}}
 foreach($point in @('before','frame','reset')){$expectedContexts+=[pscustomobject]@{kind=$key[0];sample=$key[1];point=$point;caret=[int]($point-ceq 'frame')}}
}
if($frames.Count-ne $expectedRecords.Count){throw 'Native frame/reset membership differs'}
$display=$null;$originalDisplay=$null;$identities=@{};$displayContext=$null
for($i=0;$i-lt $frames.Count;$i++){
 $f=$frames[$i];$expected=$expectedRecords[$i];$sourceChanged=$expected.edited-and -not ($m.schema-eq 6-and $m.action-ceq 'selection');$source=if($sourceChanged){$fixture.edit_digest}else{$fixture.source_digest}
 if($f.run_id-cne $m.run_id-or $f.record-cne $expected.record-or $f.kind-cne $expected.kind-or $f.sample-cne $expected.sample-or (N $f.source_bytes)-ne ($fixture.source_bytes+[int]$sourceChanged)-or (D $f.source_digest)-cne $source-or (N $f.revision)-ne $expected.revision-or $f.presents-cne '1'-or $f.projection_current-cne '1'-or $f.after_end_ack-cne '1'){throw 'Native frame/source/revision/present identity differs'}
 $hash=D $f.display_digest;$reference=D $f.reference_digest
 if($hash-ceq '0'-or $hash-cne $reference){throw 'Native fresh known-source display reference differs'}
 if($i-eq 0){$originalDisplay=$hash}
 $ctx=$contextMap[(@($f.record,$f.kind,$f.sample)-join '|')];$res=D $ctx.reservations_digest
 $identity=$source+'|'+$res
 if($m.schema-eq 6){$identity+='|'+$ctx.caret+'|'+$ctx.anchor+'|'+$ctx.selections}
 if($identities.ContainsKey($identity)-and $identities[$identity]-cne $hash){throw 'Native source/reservation display identity drift'};$identities[$identity]=$hash
 if($expected.edited){if($sourceChanged-and $hash-ceq $originalDisplay){throw 'Native stale startup display'};$display=$hash;$displayContext=$res}
}

if($contexts.Count-ne $expectedContexts.Count){throw 'Native before/frame/reset context membership differs'}
$viewport=$null
for($i=0;$i-lt $contexts.Count;$i++){
 $c=$contexts[$i];$e=$expectedContexts[$i]
 if($c.run_id-cne $m.run_id-or $c.kind-cne $e.kind-or $c.sample-cne $e.sample-or $c.point-cne $e.point-or (N $c.caret)-ne $e.caret-or (N $c.anchor)-ne $e.caret-or $c.selections-cne '1'){throw 'Native actual caret/selection context differs'}
 $scale=[BitConverter]::Int64BitsToDouble([long](N $c.scale_bits))
 if((N $c.width)-le 0-or (N $c.width)-gt 16384-or (N $c.height)-le 0-or (N $c.height)-gt 16384-or -not [double]::IsFinite($scale)-or $scale-le 0-or $scale-gt 8-or (N $c.scroll_line)-ne 0-or (N $c.scroll_vertical_bits)-ne 0-or (N $c.scroll_horizontal_bits)-ne 0){throw 'Native viewport/scroll context differs'}
 $key=@($c.width,$c.height,$c.scale_bits)-join '|';if($null-ne $viewport-and $key-cne $viewport){throw 'Native viewport changed during run'};$viewport=$key
}
$details=$null;if($m.schema-eq 3){$details=Read-Phase8NativePreparation -Directory $Directory -Metadata $m -Frames $frames -Intervals $intervals.ToArray()}
if($m.schema-eq 4){$details=Read-Phase8NativeAnchorLayout -Directory $Directory -Metadata $m -Frames $frames -Intervals $intervals.ToArray()}
if($m.schema-eq 5){$details=Read-Phase8NativeRefreshReuse -Directory $Directory -Metadata $m -Frames $frames -Intervals $intervals.ToArray()}
if($m.schema-eq 6){$details=Read-Phase8NativeFirstRefresh -Directory $Directory -Metadata $m -Frames $frames -Intervals $intervals.ToArray()}
$perFrame=@(foreach($group in ($intervals|Group-Object kind,sample,stage)){$first=$group.Group[0];$wall=[decimal]0;$ui=[decimal]0;$proc=[decimal]0;$lower=[decimal]0;foreach($v in $group.Group){$wall+=$v.wall_ns;$ui+=$v.ui_cpu_ns;$proc+=$v.process_cpu_ns;$lower+=$v.counter_relative_non_cpu_lower_ns};[pscustomobject]@{kind=$first.kind;stage=$first.stage;wall_ms=$wall/1000000;ui_cpu_ms=$ui/1000000;process_cpu_ms=$proc/1000000;non_cpu_lower_ms=$lower/1000000}})
$summary=@(foreach($group in ($perFrame|Group-Object kind,stage)){$first=$group.Group[0];[pscustomobject]@{fixture=$m.fixture;role=$m.role;kind=$first.kind;stage=$first.stage;frames=$group.Count;min_wall_ms=($group.Group.wall_ms|Measure-Object -Minimum).Minimum;median_wall_ms=(Median $group.Group.wall_ms);max_wall_ms=($group.Group.wall_ms|Measure-Object -Maximum).Maximum;median_ui_cpu_ms=(Median $group.Group.ui_cpu_ms);median_process_cpu_ms=(Median $group.Group.process_cpu_ms);median_counter_relative_non_cpu_lower_ms=(Median $group.Group.non_cpu_lower_ms)}})
$staged=@{};$published=$false
try{
 foreach($file in $outputs){$staged[$file]=Join-Path $Directory ('.native-'+[guid]::NewGuid().ToString('N')+'-'+$file)}
 $intervals|Sort-Object seq|Export-Csv -LiteralPath $staged['intervals.csv'] -NoTypeInformation
 $summary|Sort-Object kind,stage|Export-Csv -LiteralPath $staged['summary.csv'] -NoTypeInformation
 if($m.schema-in @(3,4,5,6)){$details.summary|Sort-Object kind,sample,stage|Export-Csv -LiteralPath $staged['preparation-summary.csv'] -NoTypeInformation}
 $verification=@{protocol=[int]$m.schema;formal=(-not $AllowDevelopment);resets=($samples+$warmups);contexts=$contexts.Count;viewport=$viewport;display_context_digest=$displayContext;run_id=$m.run_id;fixture=$m.fixture;role=$m.role;samples=$samples;warmups=$warmups;startup=1;controls=3;intervals=$intervals.Count;counter_margin_ns=31250000;display_digest=$display}
 if($m.schema-in @(3,4,5,6)){$verification.preparation=$m.preparation;$verification.mapping_proofs=$details.mapping_proofs}
 if($m.schema-ge 4){$verification.anchor_layout=$m.anchor_layout}
 if($m.schema-ge 5){$verification.refresh_reuse=$m.refresh_reuse}
 if($m.schema-eq 6){$verification.first_refresh=$m.first_refresh;$verification.action=$m.action}
 $verification|ConvertTo-Json|Set-Content -LiteralPath $staged['verification.json']
 foreach($file in (@($outputs|Where-Object {$_-cne 'verification.json'})+@('verification.json'))){Move-Item -LiteralPath $staged[$file] -Destination (Join-Path $Directory $file) -Force};$published=$true
}finally{foreach($path in $staged.Values){if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}};if(-not $published){foreach($file in $outputs){$path=Join-Path $Directory $file;if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}}}
Get-Content -LiteralPath (Join-Path $Directory 'verification.json')
