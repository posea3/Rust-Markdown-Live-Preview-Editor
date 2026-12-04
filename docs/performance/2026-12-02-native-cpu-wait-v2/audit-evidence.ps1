#Requires -Version 7.3
param([string]$Directory=$PSScriptRoot,[string]$Repository=([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))))
$ErrorActionPreference='Stop'
$outputs=@('verification.json','comparison.csv','process-observations.csv','scope-gaps.csv')
foreach($file in $outputs){$path=Join-Path $Directory $file;if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
# Invalidate prior per-run successes before validating any archive/tool hashes.
foreach($dir in (Get-ChildItem -LiteralPath $Directory -Directory)){
 foreach($file in @('verification.json','intervals.csv','summary.csv')){$path=Join-Path $dir.FullName $file;if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
}
. (Join-Path $Repository 'scripts/phase8-native-evidence.ps1')
. (Join-Path $Repository 'scripts/phase8-parse-latency-identities.ps1')
function Require($test,$message){if(-not $test){throw "Native archive: $message"}}
function Number($text){$value=0L;Require ([string]$text-cmatch '^[0-9]+$'-and [long]::TryParse([string]$text,[ref]$value)) 'invalid unsigned observation';return [decimal]$value}
$v=Get-Content (Join-Path $Directory 'validation.json') -Raw|ConvertFrom-Json -AsHashtable
$tools=@(Get-Phase8NativeToolFiles -Protocol 2)
Require (-not (Compare-Object @($tools|Sort-Object) @($v.tool_sha256.Keys|Sort-Object))) 'tool inventory differs'
foreach($tool in $tools){Assert-Phase8Identity $v.tool_sha256[$tool] ([IO.File]::ReadAllBytes((Join-Path $Repository $tool))) "Native tool identity differs: $tool"}
$envData=Get-Content (Join-Path $Directory 'environment.json') -Raw|ConvertFrom-Json -AsHashtable
Require ($envData.schema-eq 2-and $envData.source_commit-cmatch '^[a-f0-9]{40}$'-and (Get-FileHash -LiteralPath (Join-Path $Directory 'environment.json')).Hash-ceq $v.environment_sha256-and $envData.features-ceq 'native-host-profiling'-and $envData.binary_sha256-cmatch '^[A-F0-9]{64}$') 'producer source/features/binary differs'
$tree=Get-Phase8LatencyGitTree $Repository $envData.source_commit
$bytes=Read-Phase8GitBytes $Repository @('ls-tree','-r','--name-only',$envData.source_commit) 'Native source inventory unavailable'
$names=@(([Text.Encoding]::UTF8.GetString($bytes)-split '\r?\n')|Where-Object {$_-in @('Cargo.toml','rust-toolchain.toml','scripts/build-phase8-native.ps1','scripts/profile-phase8-native.ps1','scripts/extract-phase8-native.ps1')-or $_-match '^(examples/ime-lab|crates|vendor/pulldown-cmark|vendor/winit)/'-or $_-like 'scripts/phase8-native-*'-or $_-like 'scripts/tests/phase8-native*'})
Require (-not (Compare-Object @($names|Sort-Object) @($envData.source_sha256.Keys|Sort-Object))) 'source inventory differs'
foreach($file in $names){$raw=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($tree[$file]));if($raw-cne $envData.source_sha256[$file]){Assert-Phase8Identity $envData.source_sha256[$file] $tree[$file] "Native source identity differs: $file"}}
Assert-Phase8Identity $envData.recipe_sha256 $tree['scripts/build-phase8-native.ps1'] 'Native recipe identity differs'
$lockHash=(Get-FileHash -LiteralPath (Join-Path $Directory 'Cargo.lock.snapshot')).Hash
Require ($lockHash-ceq $envData.lock_sha256-and $lockHash-ceq [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($tree['docs/performance/2026-12-01-parse-latency/Cargo.lock.snapshot']))) 'lock identity differs'
$expected=@(Get-Phase8NativeSchedule -Protocol 2);$cohorts=@(Import-Csv (Join-Path $Directory 'cohorts.csv'))
Require ($cohorts.Count-eq $expected.Count) 'cohort membership differs'
for($i=0;$i-lt $expected.Count;$i++){foreach($field in @('cohort','fixture','role','samples','warmups','block','position')){Require ([string]$cohorts[$i].$field-ceq [string]$expected[$i].$field) "cohort schedule differs: $i/$field"}}
$actualDirs=@(Get-ChildItem -LiteralPath $Directory -Directory|Select-Object -ExpandProperty Name)
Require (-not (Compare-Object @($actualDirs|Sort-Object) @($expected.cohort|Sort-Object))) 'raw directory membership differs'
Require ((Get-FileHash -LiteralPath (Join-Path $Directory 'raw-captures.csv')).Hash-ceq $v.raw_manifest_sha256) 'raw manifest identity differs'
$raw=@(Import-Csv (Join-Path $Directory 'raw-captures.csv'));$rawExpected=@(foreach($row in $expected){foreach($file in (Get-Phase8NativeRawFiles -Protocol 2)){[pscustomobject]@{cohort=$row.cohort;file=$file}}})
Require ($raw.Count-eq $rawExpected.Count) 'raw capture membership differs'
for($i=0;$i-lt $raw.Count;$i++){
 Require ($raw[$i].cohort-ceq $rawExpected[$i].cohort-and $raw[$i].file-ceq $rawExpected[$i].file) 'raw capture order differs'
 Require ((Get-FileHash -LiteralPath (Join-Path $Directory ($raw[$i].cohort+'/'+$raw[$i].file))).Hash-ceq $raw[$i].sha256) 'raw capture identity differs'
}
$runIds=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$processIds=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$comparison=[Collections.Generic.List[object]]::new();$observations=[Collections.Generic.List[object]]::new();$gaps=[Collections.Generic.List[object]]::new();$accepted=0;$censored=0;$samples=0;$warmups=0;$intervalCount=0;$previousStart=$null;$display=@{};$adapter=$null
foreach($row in $cohorts){
 $dir=Join-Path $Directory $row.cohort;$capture=Get-Content (Join-Path $dir 'capture.json') -Raw|ConvertFrom-Json;$meta=Get-Content (Join-Path $dir 'metadata.json') -Raw|ConvertFrom-Json;$process=Get-Content (Join-Path $dir 'process.json') -Raw|ConvertFrom-Json
 Require ($row.run_id-cmatch '^[a-f0-9]{32}$'-and $runIds.Add($row.run_id)) 'duplicate/invalid run identity'
 Require ($capture.run_id-ceq $row.run_id-and $meta.run_id-ceq $row.run_id-and $process.run_id-ceq $row.run_id-and (Get-Content (Join-Path $dir '.native-profile-run') -Raw).Trim()-ceq $row.run_id) 'run binding differs'
 Require ($capture.schema-eq 2-and $capture.formal-eq $true-and $capture.build_manifest_sha256-ceq $v.environment_sha256-and (Get-FileHash -LiteralPath (Join-Path $dir 'build-manifest.json')).Hash-ceq $v.environment_sha256-and $capture.source_dirty-is [bool]-and -not $capture.source_dirty-and $capture.source_commit-ceq $envData.source_commit-and $meta.source_commit-ceq $envData.source_commit-and $capture.binary_sha256-ceq $envData.binary_sha256-and $meta.binary_sha256-ceq $envData.binary_sha256-and $capture.features-ceq 'native-host-profiling') 'capture source/binary provenance differs'
 foreach($field in @('fixture','role','samples','warmups')){Require ([string]$capture.$field-ceq [string]$row.$field-and [string]$meta.$field-ceq [string]$row.$field) "capture protocol differs: $field"}
 Require ($meta.pid-eq $process.pid-and $meta.pid-eq $meta.client_pid-and $meta.pid-eq $meta.window_pid-and (Number $meta.pid)-gt 0-and (Number $meta.thread_id)-gt 0-and (Number $meta.thread_creation_100ns)-ge (Number $meta.process_creation_100ns)) 'owned process/thread identity differs'
 Require ($processIds.Add(([string]$meta.pid+'|'+$meta.process_creation_100ns))) 'replayed process lifetime'
 $start=[DateTimeOffset]::Parse($capture.started_utc,[Globalization.CultureInfo]::InvariantCulture);Require ($null-eq $previousStart-or $start-gt $previousStart) 'capture chronology differs';$previousStart=$start
 $log=[IO.File]::ReadAllText((Join-Path $dir 'stderr.log'))
 $gpu=@($log-split '\r?\n'|Where-Object {$_-like '*wgpu: adapter=*'})
 Require ($gpu.Count-eq 1-and ($null-eq $adapter-or $adapter-ceq $gpu[0])) 'adapter context differs';$adapter=$gpu[0]
 Require ($log-match 'selected=Fifo') 'present-mode context differs'
 Require ($process.status-ceq $row.status-and $row.accepted-cin @('True','False')-and (Number $process.timeout_seconds)-eq 90-and (Number $process.shutdown_grace_seconds)-eq 5-and (Number $process.max_working_set_bytes)-eq 1500000000) 'guard declaration differs'
 $elapsed=0.0;Require ([double]::TryParse([string]$process.elapsed_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$elapsed)-and [double]::IsFinite($elapsed)-and $elapsed-gt 0-and $elapsed-lt 95000) 'elapsed guard observation differs'
 $peak=Number $process.observed_peak_working_set_bytes;Require ($peak-gt 0-and $peak-le 1500000000) 'working-set observation differs'
 $ui=Number $process.ui_cpu_100ns;$cpu=Number $process.process_cpu_100ns
 Require ($cpu-ge $ui-and $ui*100-le [decimal]$elapsed*1000000+1000000000-and $cpu*100-le ([decimal]$elapsed*1000000+1000000000)*$envData.logical_processors) 'cumulative CPU observation differs'
 if($row.accepted-ceq 'True'){
  Require ($process.status-ceq 'completed'-and $process.exit_code-eq 0-and $process.done-eq $true-and $row.reason-ceq '') 'accepted process outcome differs'
  Require ($log-match '\[mdedit-native\] event loop returned'-and $log-notmatch '(render error:|projection error:|insert error:|panicked at)') 'native render/exit failed'
  & (Join-Path $Repository 'scripts/extract-phase8-native.ps1') -Directory $dir|Out-Null
  $verified=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
  if($row.role-ceq 'stages'){
   $trace=@(Import-Csv (Join-Path $dir 'native.csv'));$allIntervals=@(Import-Csv (Join-Path $dir 'intervals.csv'))
   foreach($root in ($trace|Where-Object {$_.record-ceq 'begin'-and $_.parent-ceq '0'-and $_.kind-cne 'control'})){
    $children=@($trace|Where-Object {$_.record-ceq 'begin'-and $_.parent-ceq $root.seq}|Sort-Object {[long]$_.seq})
    $rootEnd=@($trace|Where-Object {$_.record-ceq 'end'-and $_.seq-ceq $root.seq})[0]
    $previous=$root;$before=$root.stage+'.begin';$gapCpu=[decimal]0
    for($index=0;$index-le $children.Count;$index++){
     $point=if($index-lt $children.Count){$children[$index]}else{$rootEnd};$after=$point.stage+$(if($index-lt $children.Count){'.begin'}else{'.end'})
     $gapUi=(([decimal]$point.thread_user_100ns+[decimal]$point.thread_kernel_100ns)-([decimal]$previous.thread_user_100ns+[decimal]$previous.thread_kernel_100ns))*100
     $gapProcess=(([decimal]$point.process_user_100ns+[decimal]$point.process_kernel_100ns)-([decimal]$previous.process_user_100ns+[decimal]$previous.process_kernel_100ns))*100
     $gaps.Add([pscustomobject]@{cohort=$row.cohort;fixture=$row.fixture;root=$root.seq;kind=$root.kind;sample=$root.sample;before=$before;after=$after;ui_cpu_ns=$gapUi;process_cpu_ns=$gapProcess;observer_gap_ns=(([decimal]$point.observer_tick-[decimal]$previous.observer_tick)*1000000000/[decimal]$meta.stopwatch_frequency)})
     $gapCpu+=$gapUi
     if($index-lt $children.Count){$previous=@($trace|Where-Object {$_.record-ceq 'end'-and $_.seq-ceq $point.seq})[0];$before=$point.stage+'.end'}
    }
    $directCpu=[decimal]0;foreach($child in ($allIntervals|Where-Object parent -CEQ $root.seq)){$directCpu+=[decimal]$child.ui_cpu_ns}
    $rootInterval=@($allIntervals|Where-Object seq -CEQ $root.seq)[0]
    Require ($gapCpu+$directCpu-eq [decimal]$rootInterval.ui_cpu_ns) 'direct scopes/gaps do not partition reported UI CPU'
   }
  }
   $displayKey=$row.fixture+'|'+$verified.display_context_digest; if($display.ContainsKey($displayKey)){Require ($display[$displayKey]-ceq $verified.display_digest) 'peer edited display identity differs'}else{$display[$displayKey]=$verified.display_digest}
  foreach($s in (Import-Csv (Join-Path $dir 'summary.csv'))){$comparison.Add([pscustomobject]@{cohort=$row.cohort;fixture=$row.fixture;role=$row.role;block=$row.block;position=$row.position;kind=$s.kind;stage=$s.stage;frames=$s.frames;min_wall_ms=$s.min_wall_ms;median_wall_ms=$s.median_wall_ms;max_wall_ms=$s.max_wall_ms;median_ui_cpu_ms=$s.median_ui_cpu_ms;median_process_cpu_ms=$s.median_process_cpu_ms;median_counter_relative_non_cpu_lower_ms=$s.median_counter_relative_non_cpu_lower_ms})}
  $accepted++;$samples+=[int]$row.samples;$warmups+=[int]$row.warmups;$intervalCount+=[int]$verified.intervals
 }else{
  Require ($row.cohort-clike 'native-*'-and $process.status-ceq 'timeout'-and $process.exit_code-ne 0-and $process.done-eq $false-and $process.error-ceq 'Native deadline'-and $row.reason-ceq $process.error-and $elapsed-ge 90000) 'censored outcome differs'
  foreach($name in @('verification.json','intervals.csv','summary.csv')){Require (-not (Test-Path (Join-Path $dir $name))) 'censored run promoted to complete evidence'}
  $censored++
 }
 $observations.Add([pscustomobject]@{cohort=$row.cohort;fixture=$row.fixture;role=$row.role;accepted=$row.accepted;status=$process.status;elapsed_ms=$elapsed;ui_lifetime_cpu_ms=$ui/10000;process_lifetime_cpu_ms=$cpu/10000;peak_working_set_bytes=$peak;adapter=$gpu[0]})
}
$staged=@{};$published=$false
try{
 foreach($file in $outputs){$staged[$file]=Join-Path $Directory ('.native-audit-'+[guid]::NewGuid().ToString('N')+'-'+$file)}
 $comparison|Export-Csv -LiteralPath $staged['comparison.csv'] -NoTypeInformation;$observations|Export-Csv -LiteralPath $staged['process-observations.csv'] -NoTypeInformation
 $gaps|Export-Csv -LiteralPath $staged['scope-gaps.csv'] -NoTypeInformation
 @{protocol=2;exploratory=$false;cohorts=$cohorts.Count;accepted_cohorts=$accepted;censored_cohorts=$censored;accepted_samples=$samples;accepted_warmups=$warmups;accepted_intervals=$intervalCount;source_pins=$names.Count;tool_pins=$tools.Count;raw_pins=$raw.Count;fixture_identity_groups=$display.Count}|ConvertTo-Json|Set-Content -LiteralPath $staged['verification.json']
 foreach($file in @('comparison.csv','process-observations.csv','scope-gaps.csv','verification.json')){Move-Item -LiteralPath $staged[$file] -Destination (Join-Path $Directory $file) -Force};$published=$true
}finally{foreach($path in $staged.Values){if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}};if(-not $published){foreach($file in $outputs){$path=Join-Path $Directory $file;if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}}}
Get-Content -LiteralPath (Join-Path $Directory 'verification.json')
