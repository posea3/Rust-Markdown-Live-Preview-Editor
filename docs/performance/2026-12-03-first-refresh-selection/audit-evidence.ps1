#Requires -Version 7.3
param([string]$Directory=$PSScriptRoot,[string]$Repository=([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))),[string]$Action='selection')
$ErrorActionPreference='Stop'
$Directory=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Directory))
$outputs=@('verification.json','comparison.csv','pairs.csv','process-observations.csv','scope-gaps.csv','preparation-comparison.csv','source-pairs.csv','first-refresh-breakdown.csv')
function Require($condition,$message){if(-not $condition){throw "First-refresh archive: $message"}}
Require ((Test-Path -LiteralPath $Directory -PathType Container)-and -not ((Get-Item -LiteralPath $Directory).Attributes-band [IO.FileAttributes]::ReparsePoint)) 'archive ownership directory differs'
$marker=Join-Path $Directory '.native-first-refresh-archive'
Require ((Test-Path -LiteralPath $marker -PathType Leaf)-and [IO.File]::ReadAllText($marker)-ceq 'mdedit-native-first-refresh-v1') 'archive ownership marker missing'
$identityPath=Join-Path $Directory validation.json
Require ((Test-Path -LiteralPath $identityPath -PathType Leaf)-and -not ((Get-Item -LiteralPath $identityPath).Attributes-band [IO.FileAttributes]::ReparsePoint)) 'archive action ownership file missing or linked'
$identity=Get-Content -LiteralPath $identityPath -Raw|ConvertFrom-Json -AsHashtable
Require ($Action-cin @('selection','edit')-and $identity.protocol-eq 6-and $identity.action-ceq $Action) 'archive action ownership differs'
. (Join-Path $Repository 'scripts/phase8-native-first-refresh-evidence.ps1')
$owned=[Collections.Generic.List[string]]::new()
foreach($file in $outputs){$owned.Add((Join-Path $Directory $file))}
foreach($s in (Get-Phase8FirstRefreshSchedule -Action $Action)){
 $dir=[IO.Path]::GetFullPath((Join-Path $Directory $s.cohort))
 Require ($dir.StartsWith($Directory+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)) 'owned destination escapes archive'
 if(Test-Path -LiteralPath $dir){Require (-not ((Get-Item -LiteralPath $dir).Attributes-band [IO.FileAttributes]::ReparsePoint)) 'owned destination is a link'}
 foreach($file in @('verification.json','intervals.csv','summary.csv','preparation-summary.csv')){$owned.Add((Join-Path $dir $file))}
}
foreach($path in $owned){if(Test-Path -LiteralPath $path){Require (-not ((Get-Item -LiteralPath $path).Attributes-band [IO.FileAttributes]::ReparsePoint)) 'owned output is a link'}}
function Invalidate {
 foreach($path in $owned){if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
}
function Number($value){$n=0L;Require ([string]$value-cmatch '^[0-9]+$'-and [long]::TryParse([string]$value,[ref]$n)) 'invalid observation';return [decimal]$n}
Invalidate
$published=$false;$staged=@{}
try{
 . (Join-Path $Repository 'scripts/phase8-native-first-refresh-evidence.ps1')
 . (Join-Path $Repository 'scripts/phase8-parse-latency-identities.ps1')
 $v=Get-Content (Join-Path $Directory 'validation.json') -Raw|ConvertFrom-Json -AsHashtable
 Require ($v.protocol-eq 6-and $v.action-ceq $Action) 'archive protocol/action differs'
 $tools=@(Get-Phase8FirstRefreshToolFiles)
 Require (-not (Compare-Object @($tools|Sort-Object) @($v.tool_sha256.Keys|Sort-Object))) 'tool inventory differs'
 foreach($file in $tools){Assert-Phase8Identity $v.tool_sha256[$file] ([IO.File]::ReadAllBytes((Join-Path $Repository $file))) "First-refresh tool identity differs: $file"}
 $envPath=Join-Path $Directory 'environment.json';Require ((Get-FileHash $envPath).Hash-ceq $v.environment_sha256) 'environment identity differs'
 $environment=Get-Content $envPath -Raw|ConvertFrom-Json -AsHashtable
 Require ($environment.schema-eq 2-and $environment.source_commit-cmatch '^[a-f0-9]{40}$'-and $environment.binary_sha256-cmatch '^[A-F0-9]{64}$'-and $environment.features-ceq 'native-host-profiling') 'frozen producer differs'
 $tree=Get-Phase8LatencyGitTree $Repository $environment.source_commit
 $names=@($tree.Keys|Where-Object {$_-in @('Cargo.toml','rust-toolchain.toml','scripts/build-phase8-native.ps1','scripts/profile-phase8-native.ps1','scripts/extract-phase8-native.ps1')-or $_-match '^(examples/ime-lab|crates|vendor/pulldown-cmark|vendor/winit)/'-or $_-like 'scripts/phase8-native-*'-or $_-like 'scripts/tests/phase8-native*'})
 Require (-not (Compare-Object @($names|Sort-Object) @($environment.source_sha256.Keys|Sort-Object))) 'producer source inventory differs'
 foreach($file in $names){
  $rawHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($tree[$file]))
  if($rawHash-cne $environment.source_sha256[$file]){Assert-Phase8Identity $environment.source_sha256[$file] $tree[$file] "First-refresh producer source differs: $file"}
 }
 Assert-Phase8Identity $environment.recipe_sha256 $tree['scripts/build-phase8-native.ps1'] 'First-refresh recipe differs'
 $lock=(Get-FileHash (Join-Path $Directory 'Cargo.lock.snapshot')).Hash
 Require ($lock-ceq $environment.lock_sha256-and $lock-ceq [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($tree['docs/performance/2026-12-01-parse-latency/Cargo.lock.snapshot']))) 'dependency lock differs'
 $schedule=@(Get-Phase8FirstRefreshSchedule -Action $Action);$cohorts=@(Import-Csv (Join-Path $Directory 'cohorts.csv'))
 Require ($cohorts.Count-eq $schedule.Count) 'cohort membership differs'
 for($i=0;$i-lt $schedule.Count;$i++){foreach($field in @('cohort','fixture','role','preparation','anchor_layout','refresh_reuse','first_refresh','action','samples','warmups','block','position')){Require ([string]$cohorts[$i].$field-ceq [string]$schedule[$i].$field) "schedule differs: $i/$field"}}
 Require (-not (Compare-Object @((Get-ChildItem -LiteralPath $Directory -Directory).Name|Sort-Object) @($schedule.cohort|Sort-Object))) 'directory membership differs'
 $rawPath=Join-Path $Directory 'raw-captures.csv';Require ((Get-FileHash $rawPath).Hash-ceq $v.raw_manifest_sha256) 'raw manifest identity differs'
 $raw=@(Import-Csv $rawPath);$expectedRaw=@(foreach($s in $schedule){foreach($file in (Get-Phase8FirstRefreshRawFiles)){[pscustomobject]@{cohort=$s.cohort;file=$file}}})
 Require ($raw.Count-eq $expectedRaw.Count) 'raw membership differs'
 for($i=0;$i-lt $raw.Count;$i++){Require ($raw[$i].cohort-ceq $expectedRaw[$i].cohort-and $raw[$i].file-ceq $expectedRaw[$i].file) 'raw order differs';Require ((Get-FileHash (Join-Path $Directory ($raw[$i].cohort+'/'+$raw[$i].file))).Hash-ceq $raw[$i].sha256) 'raw identity differs'}
 $runs=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lifetimes=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 $comparison=[Collections.Generic.List[object]]::new();$details=[Collections.Generic.List[object]]::new();$observations=[Collections.Generic.List[object]]::new();$gaps=[Collections.Generic.List[object]]::new();$refreshes=[Collections.Generic.List[object]]::new();$roots=[Collections.Generic.List[object]]::new();$incomplete=[Collections.Generic.List[string]]::new()
 $accepted=0;$samples=0;$warmups=0;$intervalCount=0;$proofs=0;$contexts=0;$adapter=$null;$viewport=$null;$lastEnd=$null;$display=@{};$geometry=@{}
 foreach($s in $cohorts){
  $dir=Join-Path $Directory $s.cohort;$capture=Get-Content (Join-Path $dir 'capture.json') -Raw|ConvertFrom-Json;$meta=Get-Content (Join-Path $dir 'metadata.json') -Raw|ConvertFrom-Json;$process=Get-Content (Join-Path $dir 'process.json') -Raw|ConvertFrom-Json
  Require ($s.run_id-cmatch '^[a-f0-9]{32}$'-and $runs.Add($s.run_id)-and $capture.run_id-ceq $s.run_id-and $meta.run_id-ceq $s.run_id-and $process.run_id-ceq $s.run_id-and (Get-Content (Join-Path $dir '.native-profile-run') -Raw).Trim()-ceq $s.run_id) 'fresh run binding differs'
  Require ($capture.schema-eq 6-and $meta.schema-eq 6-and $capture.formal-is [bool]-and $capture.formal-and $capture.source_dirty-is [bool]-and -not $capture.source_dirty-and $capture.features-ceq 'native-host-profiling'-and $capture.build_manifest_sha256-ceq $v.environment_sha256-and (Get-FileHash (Join-Path $dir 'build-manifest.json')).Hash-ceq $v.environment_sha256) 'frozen capture/manifest binding differs'
  foreach($field in @('source_commit','binary_sha256')){Require ($capture.$field-ceq $environment[$field]-and $meta.$field-ceq $environment[$field]) "producer binding differs: $field"}
  foreach($field in @('fixture','role','preparation','anchor_layout','refresh_reuse','first_refresh','action','samples','warmups')){Require ([string]$capture.$field-ceq [string]$s.$field-and [string]$meta.$field-ceq [string]$s.$field) "protocol binding differs: $field"}
  Require ((Number $meta.pid)-gt 0-and $meta.pid-eq $process.pid-and $meta.client_pid-eq $meta.pid-and $meta.window_pid-eq $meta.pid-and (Number $meta.thread_id)-gt 0-and (Number $meta.process_creation_100ns)-gt 0-and (Number $meta.thread_creation_100ns)-ge (Number $meta.process_creation_100ns)-and $lifetimes.Add(([string]$meta.pid+'|'+$meta.process_creation_100ns))) 'owned process lifetime differs'
  $elapsed=0.0;Require ([double]::TryParse([string]$process.elapsed_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$elapsed)-and [double]::IsFinite($elapsed)-and $elapsed-gt 0-and $elapsed-lt 95000) 'observed elapsed differs'
  $json=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText((Join-Path $dir 'capture.json')))
  try{$started=$json.RootElement.GetProperty('started_utc').GetString();$start=[DateTimeOffset]::Parse($started,[Globalization.CultureInfo]::InvariantCulture)}finally{$json.Dispose()}
  $lifetime=Get-Phase8NativeAnchorLifetime -Metadata $meta -Process $process -StartedUtc $started
  Require ($lifetime.lifetime_ms-le 95000-and ($null-eq $lastEnd-or ($start-ge $lastEnd-and $lifetime.creation-ge $lastEnd))) 'overlapping/out-of-order actual process lifetime'
  $lastEnd=$lifetime.exit
  Require ($process.status-ceq $s.status-and $s.accepted-cin @('True','False')-and (Number $process.timeout_seconds)-eq 90-and (Number $process.shutdown_grace_seconds)-eq 5-and (Number $process.max_working_set_bytes)-eq 1500000000) 'guard declaration differs'
  $peak=Number $process.observed_peak_working_set_bytes;$ui=Number $process.ui_cpu_100ns;$cpu=Number $process.process_cpu_100ns
  Require ($peak-gt 0-and $cpu+312500-ge $ui-and $ui*100-le $lifetime.thread_lifetime_ms*1000000+31250000-and $cpu*100-le ($lifetime.lifetime_ms*1000000+31250000)*$environment.logical_processors) 'lifetime CPU/memory bounds differ'
  $log=[IO.File]::ReadAllText((Join-Path $dir 'stderr.log'));$gpu=@($log-split '\r?\n'|Where-Object {$_-like '*wgpu: adapter=*'})
  Require ($gpu.Count-eq 1-and ($null-eq $adapter-or $adapter-ceq $gpu[0])-and $log-match 'selected=Fifo') 'GPU/present context differs';$adapter=$gpu[0]
  if($s.accepted-ceq 'True'){
   Require ($process.status-ceq 'completed'-and $process.exit_code-eq 0-and $process.done-is [bool]-and $process.done-and $peak-le 1500000000-and $s.reason-ceq ''-and $log-match '\[mdedit-native\] event loop returned'-and $log-notmatch '(render error:|projection error:|insert error:|panicked at)') 'accepted outcome differs'
   & (Join-Path $Repository 'scripts/extract-phase8-native.ps1') -Directory $dir|Out-Null
   $verified=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
   Require ($verified.protocol-eq 6-and $verified.formal-eq $true-and $verified.preparation-ceq 'indexed'-and $verified.anchor_layout-ceq $s.anchor_layout-and $verified.refresh_reuse-ceq $s.refresh_reuse-and $verified.first_refresh-ceq $s.first_refresh-and $verified.action-ceq $Action-and $verified.mapping_proofs-eq (1+2*([int]$s.samples+[int]$s.warmups))) 'mapping/policy certification differs'
   Require ($null-eq $viewport-or $viewport-ceq $verified.viewport) 'peer viewport differs';$viewport=$verified.viewport
   $frameRows=@(Import-Csv (Join-Path $dir 'frames.csv'));$contextRows=@(Import-Csv (Join-Path $dir 'contexts.csv'))
   foreach($context in $contextRows){
    $key=@($s.fixture,$context.kind,$context.sample,$context.point)-join '|'
    $value=@($context.caret,$context.anchor,$context.selections,$context.width,$context.height,$context.scale_bits,$context.scroll_line,$context.scroll_vertical_bits,$context.scroll_horizontal_bits,$context.reservations_digest)-join '|'
    if($display.ContainsKey($key)){Require ($display[$key]-ceq $value) 'peer scenario context differs'}else{$display[$key]=$value}
    if($context.point-ceq 'reset'){
     $before=@($contextRows|Where-Object {$_.kind-ceq $context.kind-and $_.sample-ceq $context.sample-and $_.point-ceq 'before'})[0]
     $restored=@($before.caret,$before.anchor,$before.selections,$before.width,$before.height,$before.scale_bits,$before.scroll_line,$before.scroll_vertical_bits,$before.scroll_horizontal_bits,$before.reservations_digest)-join '|'
     Require ($value-ceq $restored) 'peer before/reset context differs'
    }
   }
   foreach($proof in (Import-Csv (Join-Path $dir 'preparation.csv')|Where-Object record -CEQ 'mapping')){
    $frame=@($frameRows|Where-Object {$_.record-ceq $proof.point-and $_.kind-ceq $proof.kind-and $_.sample-ceq $proof.sample})[0];$context=@($contextRows|Where-Object {$_.point-ceq $proof.point-and $_.kind-ceq $proof.kind-and $_.sample-ceq $proof.sample})[0]
    $key=@($s.fixture,$proof.kind,$proof.sample,$proof.point)-join '|'
    $value=@($frame.source_bytes,$frame.source_digest,$frame.display_digest,$proof.calls,$proof.digest)-join '|'
    if($geometry.ContainsKey($key)){Require ($geometry[$key]-ceq $value) 'peer widget cursor/geometry differs'}else{$geometry[$key]=$value}
   }
   foreach($r in (Import-Csv (Join-Path $dir 'summary.csv'))){$comparison.Add([pscustomobject]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation=$s.preparation;anchor_layout=$s.anchor_layout;refresh_reuse=$s.refresh_reuse;first_refresh=$s.first_refresh;action=$s.action;block=$s.block;position=$s.position;kind=$r.kind;stage=$r.stage;frames=$r.frames;median_wall_ms=$r.median_wall_ms;median_ui_cpu_ms=$r.median_ui_cpu_ms;median_process_cpu_ms=$r.median_process_cpu_ms;median_counter_relative_non_cpu_lower_ms=$r.median_counter_relative_non_cpu_lower_ms});if($r.kind-ceq 'sample'-and $r.stage-ceq 'edit_total'){$roots.Add([pscustomobject]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation=$s.preparation;anchor_layout=$s.anchor_layout;refresh_reuse=$s.refresh_reuse;first_refresh=$s.first_refresh;action=$s.action;block=$s.block;position=$s.position;wall_ms=$r.median_wall_ms;ui_cpu_ms=$r.median_ui_cpu_ms})}}
   foreach($r in (Import-Csv (Join-Path $dir 'preparation-summary.csv'))){$details.Add([pscustomobject]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation=$s.preparation;anchor_layout=$s.anchor_layout;refresh_reuse=$s.refresh_reuse;first_refresh=$s.first_refresh;action=$s.action;kind=$r.kind;sample=$r.sample;stage=$r.stage;calls=$r.calls;units=$r.units;wall_ms=$r.wall_ms;unit=$r.unit})}
   if($s.role-ceq 'stages'){
    $trace=@(Import-Csv (Join-Path $dir 'native.csv'));$intervals=@(Import-Csv (Join-Path $dir 'intervals.csv'))
    foreach($r in (Get-Phase8FirstRefreshBreakdown -Intervals $intervals)){
     $record=[ordered]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation=$s.preparation;anchor_layout=$s.anchor_layout;refresh_reuse=$s.refresh_reuse;action=$s.action;first_refresh=$s.first_refresh}
     foreach($property in $r.PSObject.Properties){$record[$property.Name]=$property.Value};$refreshes.Add([pscustomobject]$record)
    }
    foreach($root in ($trace|Where-Object {$_.record-ceq 'begin'-and $_.parent-ceq '0'-and $_.kind-cne 'control'})){
     $children=@($trace|Where-Object {$_.record-ceq 'begin'-and $_.parent-ceq $root.seq}|Sort-Object {[long]$_.seq});$end=@($trace|Where-Object {$_.record-ceq 'end'-and $_.seq-ceq $root.seq})[0]
     $previous=$root;$before=$root.stage+'.begin';$sum=[decimal]0
     for($i=0;$i-le $children.Count;$i++){
      $point=if($i-lt $children.Count){$children[$i]}else{$end};$after=$point.stage+$(if($i-lt $children.Count){'.begin'}else{'.end'})
      $gap=(([decimal]$point.thread_user_100ns+[decimal]$point.thread_kernel_100ns)-([decimal]$previous.thread_user_100ns+[decimal]$previous.thread_kernel_100ns))*100
      $gaps.Add([pscustomobject]@{cohort=$s.cohort;role=$s.role;preparation=$s.preparation;anchor_layout=$s.anchor_layout;refresh_reuse=$s.refresh_reuse;first_refresh=$s.first_refresh;action=$s.action;root=$root.seq;kind=$root.kind;sample=$root.sample;before=$before;after=$after;ui_cpu_ns=$gap;observer_gap_ns=(([decimal]$point.observer_tick-[decimal]$previous.observer_tick)*1000000000/[decimal]$meta.stopwatch_frequency)})
      $sum+=$gap;if($i-lt $children.Count){$previous=@($trace|Where-Object {$_.record-ceq 'end'-and $_.seq-ceq $point.seq})[0];$before=$point.stage+'.end'}
     }
     foreach($child in ($intervals|Where-Object parent -CEQ $root.seq)){$sum+=[decimal]$child.ui_cpu_ns}
     Require ($sum-eq [decimal]@($intervals|Where-Object seq -CEQ $root.seq)[0].ui_cpu_ns) 'direct scope/gap partition differs'
    }
   }
   $accepted++;$samples+=[int]$s.samples;$warmups+=[int]$s.warmups;$intervalCount+=[int]$verified.intervals;$proofs+=[int]$verified.mapping_proofs;$contexts+=[int]$verified.contexts
  }else{
   $deadline=$process.status-ceq 'timeout'-and $process.error-ceq 'Native deadline'-and $elapsed-ge 90000-and $lifetime.lifetime_ms-ge 90000-and $peak-le 1500000000
   $shutdown=$process.status-ceq 'timeout'-and $process.error-ceq 'Native shutdown deadline (5 seconds)'-and $process.done-eq $true-and $elapsed-ge 5000-and $lifetime.lifetime_ms-ge 5000-and $peak-le 1500000000
   $memory=$process.status-ceq 'memory'-and $process.error-ceq 'Native working-set guard'-and $peak-gt 1500000000
   Require ($process.exit_code-ne 0-and $process.done-is [bool]-and $s.reason-ceq $process.error-and ($deadline-or $shutdown-or $memory)) 'uncertified guard outcome differs'
   $incomplete.Add($s.cohort)
  }
  $observations.Add([pscustomobject]@{cohort=$s.cohort;role=$s.role;preparation=$s.preparation;anchor_layout=$s.anchor_layout;refresh_reuse=$s.refresh_reuse;first_refresh=$s.first_refresh;action=$s.action;accepted=$s.accepted;status=$process.status;elapsed_ms=$elapsed;actual_lifetime_ms=$lifetime.lifetime_ms;creation_utc=$lifetime.creation.UtcDateTime.ToString('o');exit_utc=$lifetime.exit.UtcDateTime.ToString('o');ui_lifetime_cpu_ms=$ui/10000;process_lifetime_cpu_ms=$cpu/10000;peak_working_set_bytes=$peak;adapter=$gpu[0]})
 }
 $stateWork=@($details|Where-Object {$_.role-ceq 'stages'-and $_.kind-ceq 'sample'-and $_.stage-cin @(Get-Phase8NativeFirstRefreshWork|Select-Object -Skip 9)}|Select-Object cohort,stage,calls)
 $gate=Get-Phase8FirstRefreshComparison -Action $Action -Roots $roots.ToArray() -SourceWork $stateWork -Incomplete $incomplete.ToArray()
 foreach($file in $outputs){$staged[$file]=Join-Path $Directory ('.first-refresh-'+[guid]::NewGuid().ToString('N')+'-'+$file)}
 $comparison|Export-Csv $staged['comparison.csv'] -NoTypeInformation;$gate.pairs|Export-Csv $staged['pairs.csv'] -NoTypeInformation;$observations|Export-Csv $staged['process-observations.csv'] -NoTypeInformation;$gaps|Export-Csv $staged['scope-gaps.csv'] -NoTypeInformation;$details|Export-Csv $staged['preparation-comparison.csv'] -NoTypeInformation;$gate.source_pairs|Export-Csv $staged['source-pairs.csv'] -NoTypeInformation;$refreshes|Export-Csv $staged['first-refresh-breakdown.csv'] -NoTypeInformation
 @{protocol=6;action=$Action;preparation='indexed';anchor_layout='optimized';refresh_reuse='optimized';first_refresh_policies=@('baseline','optimized');cohorts=$cohorts.Count;accepted_cohorts=$accepted;censored_cohorts=$incomplete.Count;accepted_samples=$samples;accepted_warmups=$warmups;accepted_intervals=$intervalCount;mapping_proofs=$proofs;contexts=$contexts;source_pins=$names.Count;tool_pins=$tools.Count;raw_pins=$raw.Count;viewport=$viewport;fixture_identity_groups=$display.Count;mapping_identity_groups=$geometry.Count;optimization_accepted=$gate.accepted;paired_source_path_passed=$gate.paired_source_path_passed;source_stage_pairs=$gate.source_pairs.Count;refresh_breakdown_rows=$refreshes.Count;median_baseline_ui_cpu_ms=$gate.median_baseline_ui_cpu_ms;median_optimized_ui_cpu_ms=$gate.median_optimized_ui_cpu_ms;ui_cpu_reduction_percent=$gate.ui_cpu_reduction_percent;paired_counter_margin_passed=$gate.paired_counter_margin_passed;counter_margin_ms=$gate.counter_margin_ms;required_ui_reduction_percent=$gate.required_ui_reduction_percent;non_regression_passed=$gate.non_regression_passed;max_ui_cpu_increase_ms=$gate.max_ui_cpu_increase_ms}|ConvertTo-Json|Set-Content $staged['verification.json']
 foreach($file in (@($outputs|Where-Object {$_-cne 'verification.json'})+@('verification.json'))){Move-Item -LiteralPath $staged[$file] -Destination (Join-Path $Directory $file) -Force}
 $published=$true
}finally{
 foreach($path in $staged.Values){if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
 if(-not $published){Invalidate}
}
Get-Content (Join-Path $Directory 'verification.json')
