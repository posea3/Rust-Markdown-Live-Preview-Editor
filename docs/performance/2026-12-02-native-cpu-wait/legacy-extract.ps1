#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$Repository)
$ErrorActionPreference='Stop'
$outputs=@('verification.json','intervals.csv','summary.csv')
foreach($file in $outputs){$path=Join-Path $Directory $file;if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
# Legacy reproduction is restricted to the original byte-pinned protocol1 archive.
$archive=Split-Path ([IO.Path]::GetFullPath($Directory)) -Parent
$manifest=Join-Path $archive 'raw-captures.csv'
if((Get-FileHash -LiteralPath $manifest).Hash-cne 'E143D6F9104D76B4A3C64BF09F419F245589594069382BA6D22D0202AA4AEC88'){throw 'Native legacy archive manifest differs'}
$cohort=Split-Path $Directory -Leaf
$raw=@(Import-Csv -LiteralPath $manifest|Where-Object cohort -CEQ $cohort)
if($raw.Count-ne 8){throw 'Native legacy cohort differs'}
foreach($r in $raw){if($r.file-cnotin @('capture.json','metadata.json','process.json','native.csv','frames.csv','stderr.log','stdout.log','.native-profile-run')-or (Get-FileHash -LiteralPath (Join-Path $Directory $r.file)).Hash-cne $r.sha256){throw 'Native legacy raw identity differs'}}
. (Join-Path $Repository 'scripts/phase8-native-models.ps1')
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
if($m.schema-ne 1-or $m.run_id-cnotmatch '^[a-f0-9]{32}$'-or $m.role-cnotin @('total','stages')-or $m.binary_sha256-cnotmatch '^[A-F0-9]{64}$'-or $m.source_commit-cnotmatch '^[a-f0-9]{40}$'){throw 'Native run metadata differs'}
$fixture=Get-Phase8NativeFixture $m.fixture
if((N $m.source_bytes)-ne $fixture.source_bytes-or (D $m.source_digest)-cne $fixture.source_digest){throw 'Native fixture identity differs'}
$samples=N $m.samples;$warmups=N $m.warmups;$pidValue=N $m.pid;$tid=N $m.thread_id;$frequency=N $m.stopwatch_frequency;$cores=N $m.logical_processors
if($samples-lt 1-or $samples-gt 10-or $warmups-gt 3-or $pidValue-eq 0-or $tid-eq 0-or (N $m.client_pid)-ne $pidValue-or (N $m.window_pid)-ne $pidValue-or (N $m.process_creation_100ns)-le 0-or (N $m.thread_creation_100ns)-lt (N $m.process_creation_100ns)-or $frequency-le 0-or $cores-lt 1-or $cores-gt 1024){throw 'Native owned process/thread/count identity differs'}
$elapsed=0.0
if($p.run_id-cne $m.run_id-or (N $p.pid)-ne $pidValue-or $p.status-cne 'completed'-or $p.exit_code-ne 0-or $p.done-isnot [bool]-or -not $p.done-or (N $p.timeout_seconds)-ne 90-or (N $p.max_working_set_bytes)-ne 1500000000-or (N $p.observed_peak_working_set_bytes)-le 0-or (N $p.observed_peak_working_set_bytes)-gt 1500000000-or -not [double]::TryParse([string]$p.elapsed_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$elapsed)-or -not [double]::IsFinite($elapsed)-or $elapsed-le 0-or $elapsed-gt 90000){throw 'Native process outcome/observed guard differs'}
$rows=@(Csv native.csv 'record|run_id|seq|parent|kind|sample|stage|wall_ns|thread_user_100ns|thread_kernel_100ns|process_user_100ns|process_kernel_100ns|observer_tick|thread_id')
$expectedRoots=@(@('startup','0','startup'),@('control','0','control_empty'),@('control','1','control_busy'),@('control','2','control_sleep'))
foreach($kind in @('warmup','sample')){$count=if($kind-ceq 'warmup'){$warmups}else{$samples};for($i=0;$i-lt $count;$i++){$expectedRoots+=,@($kind,[string]$i,'edit_total')}}
$allowed=@('layout_refresh','parse','scan','blocks','delimiters','projection','caret_stops','widget_sync','widget_reservations','asset_ready','accessibility','text_prepare','surface_acquire','queue_submit','present')
$counters=@('thread_user_100ns','thread_kernel_100ns','process_user_100ns','process_kernel_100ns','observer_tick')
$previous=@{};$stack=[Collections.Generic.List[object]]::new();$intervals=[Collections.Generic.List[object]]::new();$begins=@{};$next=0L;$rootIndex=0;$rootWall=[decimal]0;$rootIds=[Collections.Generic.List[long]]::new()
foreach($r in $rows){
 if($r.run_id-cne $m.run_id-or (N $r.thread_id)-ne $tid){throw 'Native row run/thread identity differs'}
 foreach($field in $counters){$value=N $r.$field;if($previous.ContainsKey($field)-and $value-lt $previous[$field]){throw 'Native cumulative counter decreased'};$previous[$field]=$value}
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
  if($wall-gt $window+1000-or $wall-lt $entry.child_wall-or $ui-gt $window+31250000-or $process-gt ($window+31250000)*$cores){throw 'Native interval/counter bracket bounds differ'}
  $intervals.Add([pscustomobject]@{run_id=$m.run_id;fixture=$m.fixture;role=$m.role;seq=$id;parent=$parent;root=$entry.root;depth=$entry.depth;kind=$r.kind;sample=$sample;stage=$r.stage;wall_ns=$wall;ui_user_ns=$user;ui_kernel_ns=$kernel;ui_cpu_ns=$ui;process_cpu_ns=$process;observer_window_ns=$window;boundary_ns=($window-$wall);accounting_overshoot_ns=[Math]::Max([decimal]0,$ui-$wall);non_cpu_residual_ns=[Math]::Max([decimal]0,$wall-$ui);counter_relative_non_cpu_lower_ns=[Math]::Max([decimal]0,$wall-$ui-31250000)})
  $stack.RemoveAt($stack.Count-1);if($stack.Count){$stack[-1].child_wall+=$wall}else{$rootWall+=$wall}
 }else{throw 'Native unknown record kind'}
}
if($stack.Count-or $rootIndex-ne $expectedRoots.Count-or $rootWall-gt [decimal]$elapsed*1000000+1000000){throw 'Native incomplete roots or process wall bound'}
foreach($root in $rootIds){
 $rootEntry=$begins[[string]$root]
 if($m.role-ceq 'stages'-and $rootEntry.row.kind-cne 'control'){
  $stages=@($begins.Values|Where-Object {$_.root-eq $root-and $_.id-ne $root}|Sort-Object id|ForEach-Object {$_.row.stage})
  $chain=@($stages|Where-Object {$_-in @('parse','scan','blocks','delimiters','projection','caret_stops')})
  if(@($stages|Where-Object {$_-ceq 'present'}).Count-ne 1-or $chain.Count-eq 0-or $chain.Count%6-ne 0){throw 'Native parser/present stage membership differs'}
  for($i=0;$i-lt $chain.Count;$i++){if($chain[$i]-cne @('parse','scan','blocks','delimiters','projection','caret_stops')[$i%6]){throw 'Native parser stage order differs'}}
 }
}
$frames=@(Csv frames.csv 'run_id|kind|sample|source_bytes|source_digest|display_digest|revision|presents|projection_current')
$expectedFrames=@($expectedRoots|Where-Object {$_[0]-cne 'control'})
if($frames.Count-ne $expectedFrames.Count){throw 'Native frame membership differs'}
$display=$null
for($i=0;$i-lt $frames.Count;$i++){
 $f=$frames[$i];$startup=$i-eq 0;$expected=$expectedFrames[$i];$bytes=$fixture.source_bytes+[int](-not $startup);$source=if($startup){$fixture.source_digest}else{$fixture.edit_digest};$revision=if($startup){0}else{($i-1)*2+1}
 if($f.run_id-cne $m.run_id-or $f.kind-cne $expected[0]-or $f.sample-cne $expected[1]-or (N $f.source_bytes)-ne $bytes-or (D $f.source_digest)-cne $source-or (N $f.revision)-ne $revision-or $f.presents-cne '1'-or $f.projection_current-cne '1'){throw 'Native frame/source/revision/present identity differs'}
 $hash=D $f.display_digest
 if(-not $startup){if($null-ne $display-and $hash-cne $display){throw 'Native edited display identity drift'};$display=$hash}
}
$perFrame=@(foreach($group in ($intervals|Group-Object kind,sample,stage)){$first=$group.Group[0];$wall=[decimal]0;$ui=[decimal]0;$proc=[decimal]0;$lower=[decimal]0;foreach($v in $group.Group){$wall+=$v.wall_ns;$ui+=$v.ui_cpu_ns;$proc+=$v.process_cpu_ns;$lower+=$v.counter_relative_non_cpu_lower_ns};[pscustomobject]@{kind=$first.kind;stage=$first.stage;wall_ms=$wall/1000000;ui_cpu_ms=$ui/1000000;process_cpu_ms=$proc/1000000;non_cpu_lower_ms=$lower/1000000}})
$summary=@(foreach($group in ($perFrame|Group-Object kind,stage)){$first=$group.Group[0];[pscustomobject]@{fixture=$m.fixture;role=$m.role;kind=$first.kind;stage=$first.stage;frames=$group.Count;min_wall_ms=($group.Group.wall_ms|Measure-Object -Minimum).Minimum;median_wall_ms=(Median $group.Group.wall_ms);max_wall_ms=($group.Group.wall_ms|Measure-Object -Maximum).Maximum;median_ui_cpu_ms=(Median $group.Group.ui_cpu_ms);median_process_cpu_ms=(Median $group.Group.process_cpu_ms);median_counter_relative_non_cpu_lower_ms=(Median $group.Group.non_cpu_lower_ms)}})
$staged=@{};$published=$false
try{
 foreach($file in $outputs){$staged[$file]=Join-Path $Directory ('.native-'+[guid]::NewGuid().ToString('N')+'-'+$file)}
 $intervals|Sort-Object seq|Export-Csv -LiteralPath $staged['intervals.csv'] -NoTypeInformation
 $summary|Sort-Object kind,stage|Export-Csv -LiteralPath $staged['summary.csv'] -NoTypeInformation
 @{run_id=$m.run_id;fixture=$m.fixture;role=$m.role;samples=$samples;warmups=$warmups;startup=1;controls=3;intervals=$intervals.Count;protocol=1;exploratory=$true;boundary='includes pre-end projection check';reset_viewport_proof=$false;counter_margin_ns=31250000;display_digest=$display}|ConvertTo-Json|Set-Content -LiteralPath $staged['verification.json']
 foreach($file in @('intervals.csv','summary.csv','verification.json')){Move-Item -LiteralPath $staged[$file] -Destination (Join-Path $Directory $file) -Force};$published=$true
}finally{foreach($path in $staged.Values){if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}};if(-not $published){foreach($file in $outputs){$path=Join-Path $Directory $file;if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}}}
Get-Content -LiteralPath (Join-Path $Directory 'verification.json')
