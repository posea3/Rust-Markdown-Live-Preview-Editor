#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-secondpass.ps1)
. (Join-Path $PSScriptRoot phase8-growth-copy-evidence.ps1)
function ConvertFrom-Phase8SecondpassRawManifest {
 param([string]$Text)
 $doc=[Text.Json.JsonDocument]::Parse($Text)
 try{
  $root=$doc.RootElement
  if($root.ValueKind-ne [Text.Json.JsonValueKind]::Object){throw 'Second-pass raw manifest root differs'}
  $names=@($root.EnumerateObject()|ForEach-Object Name)
  if($names.Count-ne 2-or (Compare-Object -CaseSensitive @($names|Sort-Object) @('files','schema'))){throw 'Second-pass raw manifest duplicate/member differs'}
  $schema=$root.GetProperty('schema');$files=$root.GetProperty('files')
  if($schema.ValueKind-ne [Text.Json.JsonValueKind]::Number-or $schema.GetInt32()-ne 1-or $files.ValueKind-ne [Text.Json.JsonValueKind]::Object){throw 'Second-pass raw manifest typed schema differs'}
  $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  foreach($file in $files.EnumerateObject()){
   if(-not $seen.Add($file.Name)-or -not $file.Name-or $file.Name-cmatch '(^/|\\|(^|/)\.\.?(/|$)|^[A-Za-z]:)'-or $file.Value.ValueKind-ne [Text.Json.JsonValueKind]::String-or $file.Value.GetString()-cnotmatch '^[A-F0-9]{64}$'){throw 'Second-pass raw manifest duplicate/path/hash differs'}
  }
 }finally{$doc.Dispose()}
 $Text|ConvertFrom-Json -AsHashtable
}
function Assert-Phase8SecondpassFileIdentity {
 param([string[]]$Files,$Manifest,$Policy,[System.Collections.IDictionary]$Hashes)
 if($Manifest.schema-ne 1-or $Policy.schema-ne 1-or @($Files|Sort-Object -Unique).Count-ne $Files.Count-or (Compare-Object -CaseSensitive @($Files|Sort-Object) @($Policy.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($Manifest.files.Keys|Sort-Object) @($Policy.files.Keys|Sort-Object))){throw 'Second-pass raw membership differs'}
 foreach($key in $Policy.files.Keys){if($Policy.files[$key]-cnotmatch '^[A-F0-9]{64}$'-or $Manifest.files[$key]-cne $Policy.files[$key]-or $Hashes[$key]-cne $Policy.files[$key]){throw 'Second-pass raw byte identity differs'}}
}
function Assert-Phase8SecondpassInventory {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository);$comparison=Get-Phase8DiagnosticScratchComparison
 if(-not $root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Second-pass archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Second-pass archive linked ancestor'};if([string]::Equals($a.FullName,$repo,$comparison)){$matched=$true;break}}
 if(-not $matched){throw 'Second-pass archive ancestor differs'}
 $policy=Join-Path $PSScriptRoot phase8-secondpass-inventory.json
 if((Get-FileHash -LiteralPath $policy).Hash-cne '28E0CD414062E365E8CF9563F6318A372C293FEB28A2EE1D05A65406286F8270'){throw 'Second-pass fixed policy differs'}
 $p=Get-Content -LiteralPath $policy -Raw|ConvertFrom-Json -AsHashtable;$m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $root raw.manifest.json)))
 $queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue($root);$files=@();$hashes=@{}
 $derived=@('README.md','audit-evidence.ps1','raw.manifest.json','observations.csv','access.csv','native.csv','native-hot.csv','deltas.csv','increases.csv','verdict.json')
 while($queue.Count){foreach($f in Get-ChildItem -LiteralPath $queue.Dequeue() -Force){if($f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Second-pass archive linked child'};if($f.PSIsContainer){$queue.Enqueue($f.FullName)}else{$key=[IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/');if($key-cnotin $derived){$files+=@($key);$hashes[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}}}}
 Assert-Phase8SecondpassFileIdentity $files $m $p $hashes
 foreach($key in $p.current_tools.Keys){if($p.current_tools[$key]-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))){throw 'Second-pass current tool identity differs'}}
 $p
}
function New-Phase8SecondpassDelta {
 param([string]$Group,[string]$Fixture,[string]$Route,[int]$Cycle,[string]$Metric,[decimal]$Baseline,[decimal]$Candidate)
 [pscustomobject][ordered]@{group=$Group;fixture=$Fixture;route=$Route;cycle=$Cycle;metric=$Metric;baseline=$Baseline;candidate=$Candidate;delta=$Candidate-$Baseline;percent=$(if($Baseline){100D*($Candidate/$Baseline-1D)}else{$null})}
}
function Assert-Phase8SecondpassSamplerTools {
 param($Sampler,$Authority)
 $pins=@{};foreach($key in $Authority.files.Keys){if($key-cmatch '^sleepy/app/([^/]+\.(exe|dll))$'){$pins[$Matches[1]]=$Authority.files[$key]}}
 if(-not $pins.Count-or $Sampler.exit_available-isnot [bool]-or -not $Sampler.exit_available-or [string]$Sampler.cleanup_error-or (Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($Sampler.tool_files.Keys|Sort-Object))){throw 'Second-pass sampler DLL membership/exit differs'}
 foreach($key in $pins.Keys){if($Sampler.tool_files[$key]-cne $pins[$key]){throw 'Second-pass sampler DLL byte certificate differs'}}
}
function Assert-Phase8SecondpassFailure {
 param($Capture,$Process,$Verification,[string]$ErrorText,[scriptblock]$Revalidate)
 if($Capture.schema-ne 1-or $Capture.protocol-ne 1-or $Capture.formal-isnot [bool]-or -not $Capture.formal-or $Capture.run_id-cnotmatch '^[a-f0-9]{32}$'-or $Process.schema-ne 1-or $Process.run_id-cne $Capture.run_id-or $Process.pid-ne $Capture.pid-or [long]$Process.pid-lt 0-or [long]$Process.process_creation_100ns-lt 0-or $Process.done-isnot [bool]-or $Process.exit_available-isnot [bool]-or $Process.stderr_complete-isnot [bool]){throw 'Second-pass failed capture/process identity differs'}
 if($null-eq $Verification){
  if($Process.status-cne 'failed'-or -not [string]$Process.error-or $ErrorText-cne ('Second-pass failed attempt retained: '+$Process.error)){throw 'Second-pass collector failure outcome differs'}
  if([long]$Process.pid-eq 0-and ($Process.done-or $Process.exit_available-or $null-ne $Process.exit_code-or [long]$Process.process_creation_100ns-ne 0-or $null-ne $Process.process_exit_100ns)){throw 'Second-pass uncreated child has invented exit/lifetime'}
  return
 }
 if($Process.status-cne 'completed'-or $Verification.valid-isnot [bool]-or $Verification.valid-or $Verification.run_id-cne $Capture.run_id-or $Verification.error-cne $ErrorText){throw 'Second-pass post-completion verification identity differs'}
 $failed=$false;try{& $Revalidate|Out-Null}catch{$failed=$_.Exception.Message-ceq $ErrorText}
 if(-not $failed){throw 'Second-pass failed verification is no longer reproducible'}
}
function Resolve-Phase8SecondpassCohort {
 param([string]$Group,[ValidateSet('complete','failed')][string]$State,[object[]]$Catalog,[object[]]$Attempts)
 $schedule=@(Get-Phase8SecondpassSchedule $Group)
 if(-not $Catalog.Count-or $Catalog.Count-ne $Attempts.Count){throw 'Second-pass catalog/cohort coverage differs'}
 $first=[int]$Catalog[0].sequence
 if($first-lt 1-or $first-gt $schedule.Count){throw 'Second-pass resumed sequence differs'}
 for($i=0;$i-lt $Catalog.Count;$i++){
  $cat=$Catalog[$i];$a=$Attempts[$i];$sequence=$first+$i
  if($sequence-gt $schedule.Count-or [int]$cat.sequence-ne $sequence){throw 'Second-pass catalog sequence/gap differs'}
  $s=$schedule[$sequence-1]
  foreach($key in 'sequence','fixture','route','cycle','variant','kind','directory'){if([string]$cat.$key-cne [string]$s.$key){throw 'Second-pass catalog schedule/order differs'}}
  $expected=if($State-ceq 'failed'-and $i-eq $Catalog.Count-1){'failed'}else{'completed'}
  if($cat.status-cne $expected-or $a.status-cne $expected-or $a.scheduled_directory-cne $s.directory-or $a.error-cne $cat.error){throw 'Second-pass actual cohort outcome differs'}
  $included=$a.status-ceq 'completed'
  if($a.Contains('interpreted')){if($a.interpreted-isnot [bool]){throw 'Second-pass interpretation flag differs'};$included=$a.interpreted}
  if(($included-and $a.status-cne 'completed')-or (-not $included-and $a.status-ceq 'completed'-and -not [string]$a.exclusion_reason)){throw 'Second-pass interpretation/exclusion provenance differs'}
  [pscustomobject]@{schedule=$s;catalog=$cat;attempt=$a;interpreted=$included}
 }
 if($State-ceq 'complete'-and $first+$Catalog.Count-1-ne $schedule.Count){throw 'Second-pass completed suffix is unfinished'}
}
function Read-Phase8SecondpassArchive {
 param([string]$Directory,[string]$Repository)
 $p=Assert-Phase8SecondpassInventory $Directory $Repository;$sources=@{};$builds=@{};$gitBytes=@{};$ancestry=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($p.runtimes.baseline-cne '51437a285c77dbcb9a8f33f7a57cbb1684417b51'-or $p.runtimes.diagnostic-cnotmatch '^[a-f0-9]{40}$'-or $p.runtimes.candidate-cnotmatch '^[a-f0-9]{40}$'-or $p.candidate_accepted-isnot [bool]){throw 'Second-pass frozen runtime/decision differs'}
 $expected=@('diagnosis/baseline/access','diagnosis/baseline/symbol');foreach($v in 'baseline','candidate'){foreach($k in 'cpu','symbol','access','parse-allocation','constructor-growth'){$expected+=@("comparison/$v/$k")}}
 if($p.builds.Count-ne 12-or (Compare-Object -CaseSensitive @($p.builds.id|Sort-Object) @($expected|Sort-Object))){throw 'Second-pass complete build coverage differs'}
 $lock=(Get-FileHash -LiteralPath (Join-Path $Directory Cargo.lock.snapshot)).Hash
 if($lock-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Second-pass lock authority differs'}
 foreach($entry in $p.builds){
  $b=Get-Content -LiteralPath (Join-Path $Directory $entry.manifest) -Raw|ConvertFrom-Json -AsHashtable;Assert-Phase8StackFreshBuild $b
  $commit=Get-Phase8SecondpassRuntime $entry.variant $entry.kind $p.runtimes.diagnostic $p.runtimes.candidate
  if(-not $sources.ContainsKey($commit)){$sources[$commit]=Get-Phase8StackRuntimePins $Repository $commit};$pins=$sources[$commit]
  if($b.variant-cne $entry.variant-or $b.kind-cne $entry.kind-or $b.runtime_commit-cne $commit-or $b.controller_commit-cne $entry.controller_commit-or $b.lock_sha256-cne $lock-or $b.features-cne (@(Get-Phase8SecondpassFeatures $entry.kind)-join ',')-or $b.debug-ne [int]($entry.kind-ceq 'symbol')-or $b.binary_sha256-cnotmatch '^[A-F0-9]{64}$'){throw 'Second-pass build identity/features differ'}
  if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Second-pass Git source membership differs'};foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Second-pass Git source byte identity differs'}}
  $overlays=@(Get-Phase8SecondpassOverlays $entry.kind)
  if((Compare-Object -CaseSensitive @($overlays|Sort-Object) @($b.overlay_sha256.Keys|Sort-Object))){throw 'Second-pass tagged overlay membership differs'}
  foreach($key in $overlays){$identity=$b.controller_commit+':'+$key;if(-not $gitBytes.ContainsKey($identity)){$gitBytes[$identity]=Read-Phase8GitBytes $Repository @('show',$identity) 'Second-pass frozen overlay missing'};if($b.overlay_sha256[$key]-cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($gitBytes[$identity]))){throw 'Second-pass frozen overlay differs'}}
  $null=Get-Phase8SecondpassArtifact ([IO.File]::ReadAllLines((Join-Path $Directory $entry.artifact))) $entry.kind
  if($b.debug){$identity=Get-Content -LiteralPath (Join-Path $Directory $entry.debug_identity) -Raw|ConvertFrom-Json;if($b.pdb_sha256-cnotmatch '^[A-F0-9]{64}$'-or $identity.binary_sha256-cne $b.binary_sha256-or $identity.pdb_sha256-cne $b.pdb_sha256-or $identity.identity-cnotmatch '^[A-F0-9]{32}-[1-9][0-9]*$'){throw 'Second-pass PE/PDB certificate differs'}}
  $builds[$entry.id]=$b
 }
 foreach($field in 'compiler_sha256','cargo_sha256'){
  if(@($builds.Values|ForEach-Object {$_.recipe.$field}|Sort-Object -Unique).Count-ne 1){throw 'Second-pass compiler/Cargo changed between builds'}
 }
 foreach($phase in 'diagnosis','comparison'){
  foreach($argument in '--manifest-path','--target-dir'){
   $paths=@(foreach($entry in $p.builds|Where-Object {$_.id.StartsWith($phase+'/',[StringComparison]::Ordinal)}){
    $arguments=@($builds[$entry.id].cargo_arguments);$at=[Array]::IndexOf($arguments,$argument)
    if($at-lt 0-or $at+1-ge $arguments.Count-or @($arguments|Where-Object {$_-ceq $argument}).Count-ne 1){throw 'Second-pass build path argument differs'}
    [string]$arguments[$at+1]
   })
   if(@($paths|Sort-Object -Unique).Count-ne 1){throw 'Second-pass variants did not share physical source/cache paths'}
  }
 }
 $results=@{};$observations=@();$access=@();$native=@();$timelines=@();$runIds=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lives=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 $tools=Get-Content -LiteralPath (Join-Path $Directory native-tools.json) -Raw|ConvertFrom-Json -AsHashtable
 if((Get-FileHash -LiteralPath (Join-Path $Directory native-tools.json)).Hash-cne 'BFA331F7D6A8B4D9795096009CE9EA849318D9F06FCA73CE75571717C59E6954'){throw 'Second-pass native tool authority differs'}
 $processed=0;$cohortIds=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lastSequence=@{}
 foreach($cohort in $p.cohorts){
  if(-not $cohortIds.Add([string]$cohort.id)){throw 'Second-pass duplicate cohort identity'}
  $schedule=@(Get-Phase8SecondpassSchedule $cohort.group);Assert-Phase8StackTable $schedule (Join-Path $Directory ($cohort.directory+'/schedule.csv'))
  $catalog=@(Import-Csv -LiteralPath (Join-Path $Directory ($cohort.directory+'/catalog.csv')));$attempts=@($p.attempts|Where-Object cohort -CEQ $cohort.id)
  foreach($occurrence in @(Resolve-Phase8SecondpassCohort $cohort.group $cohort.state $catalog $attempts)){
   $processed++;$a=$occurrence.attempt;$s=$occurrence.schedule;$cat=$occurrence.catalog;$included=$occurrence.interpreted
   if($a.group-cne $cohort.group-or $a.scheduled_directory-cne $s.directory-or $a.directory-cne ($cohort.directory+'/'+$s.directory)-or $cat.status-cne $a.status-or $cat.error-cne $a.error){throw 'Second-pass attempt/catalog identity differs'}
   $d=Join-Path $Directory $a.directory;$c=Get-Content -LiteralPath (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$process=Get-Content -LiteralPath (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable;$b=$builds[$a.build]
   Register-Phase8GrowthCopyAttemptIdentity ([string]$c.run_id) ([long]$c.pid) ([long]$process.process_creation_100ns) ($a.status-ceq 'failed') $runIds $lives
   if($c.variant-cne $s.variant-or $c.fixture-cne $s.fixture-or $c.route-cne $s.route-or $c.kind-cne $s.kind-or $c.iterations-ne $s.iterations-or $c.source_commit-cne $b.runtime_commit-or $c.binary_sha256-cne $b.binary_sha256-or $c.build_controller_commit-cne $b.controller_commit-or $c.controller_commit-cne $a.controller_commit){throw 'Second-pass capture/build/work identity differs'}
   if($ancestry.Add($b.runtime_commit+'/'+$b.controller_commit+'/'+$c.controller_commit)){Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $c.controller_commit $b.runtime_commit}
   $expectedTools=@('scripts/profile-phase8-secondpass.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-growth-copy.ps1')
   if((Compare-Object -CaseSensitive @($c.tool_sha256.Keys|Sort-Object) @($expectedTools|Sort-Object))){throw 'Second-pass original collector membership differs'}
   foreach($key in $expectedTools){$identity=$c.controller_commit+':'+$key;if(-not $gitBytes.ContainsKey($identity)){$gitBytes[$identity]=Read-Phase8GitBytes $Repository @('show',$identity) 'Second-pass original collector missing'};if($c.tool_sha256[$key]-cnotin @(Get-Phase8IdentityHashes $gitBytes[$identity])){throw 'Second-pass original collector source differs'}}
   if($a.status-ceq 'failed'){
    $verification=if(Test-Path -LiteralPath (Join-Path $d verification.json)){Get-Content -LiteralPath (Join-Path $d verification.json) -Raw|ConvertFrom-Json}else{$null}
    Assert-Phase8SecondpassFailure $c $process $verification $a.error { $probe=Read-Phase8SecondpassWorkload $d;if($s.kind-ceq 'symbol'){Read-Phase8StackNative $d $c $process $probe $tools.files['sleepy/app/sleepy.exe'] secondpass_cpu|Out-Null} };continue
   }
   if($a.status-cne 'completed'){throw 'Second-pass attempt outcome differs'}
   $verification=Get-Content -LiteralPath (Join-Path $d verification.json) -Raw|ConvertFrom-Json
   if($verification.valid-isnot [bool]-or -not $verification.valid-or $verification.run_id-cne $c.run_id){throw 'Second-pass successful verification identity differs'}
   $r=Read-Phase8SecondpassWorkload $d;$key=$a.group+'/'+$s.directory
   if($included){if($results.ContainsKey($key)-or [int]$s.sequence-ne [int]$lastSequence[$a.group]+1){throw 'Second-pass duplicate or reordered interpreted occurrence'};$lastSequence[$a.group]=[int]$s.sequence;$results[$key]=$r;$timelines+=@([pscustomobject]@{start=$process.process_creation_100ns;end=$process.process_exit_100ns})}
   if($included-and $r.event_proof.access){$counts=$r.event_proof.access;$access+=@([pscustomobject][ordered]@{group=$a.group;fixture=$s.fixture;variant=$s.variant;events=$r.event_proof.events;ends=$r.event_proof.ends;constructor_shared=$counts.constructor_shared;constructor_mutable=$counts.constructor_mutable;events_shared=$counts.events_shared;events_mutable=$counts.events_mutable;total_shared=$counts.total_shared;total_mutable=$counts.total_mutable})}
   if($s.kind-ceq 'symbol'){
    Assert-Phase8SecondpassSamplerTools (Get-Content -LiteralPath (Join-Path $d sampler.json) -Raw|ConvertFrom-Json -AsHashtable) $tools
    $entry=@($p.builds|Where-Object id -CEQ $a.build)[0];$identity=Get-Content -LiteralPath (Join-Path $Directory $entry.debug_identity) -Raw|ConvertFrom-Json
    if($c.pdb_sha256-cne $b.pdb_sha256-or $c.pdb_identity-cne $identity.identity){throw 'Second-pass native PDB identity differs'}
    $n=Read-Phase8StackNative $d $c $process $r $tools.files['sleepy/app/sleepy.exe'] secondpass_cpu;$n|Add-Member group $a.group;if($included){$native+=@($n)}
   }
   $observations+=@([pscustomobject][ordered]@{group=$a.group;directory=$a.directory;included_in_comparison=$included;variant=$s.variant;kind=$s.kind;fixture=$s.fixture;route=$s.route;mode=$r.mode;iterations=$r.iterations;warmups=$r.warmups;user_ns=$r.user_ns;kernel_ns=$r.kernel_ns;process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;collector_elapsed_ns=$r.collector_elapsed_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;requests=$r.requests;bytes_allocated=$r.bytes_allocated;syntax_digest=$r.syntax_digest;event_digest=$(if($r.event_proof){$r.event_proof.digest}else{$null})})
  }
 }
 if($processed-ne $p.attempts.Count-or $results.Count-ne 167-or $native.Count-ne 18-or $access.Count-ne 27){throw 'Second-pass complete interpreted coverage differs'}
 Assert-Phase8GrowthCopySerialLifetimes $timelines
 foreach($group in 'diagnosis-access','diagnosis-native','cpu','events','controls','diagnostics','access','native'){
  $part=@{};foreach($s in Get-Phase8SecondpassSchedule $group){$key=$group+'/'+$s.directory;if(-not $results.ContainsKey($key)){throw 'Second-pass valid group occurrence missing'};$part[$s.directory]=$results[$key]};Assert-Phase8SecondpassSchedule $group @(Get-Phase8SecondpassSchedule $group) $part
 }
 foreach($fixture in Get-Phase8OwnedPayloadFixtures){
  $all=@($results.Values|Where-Object fixture -CEQ $fixture)
  if(@($all.syntax_digest|Sort-Object -Unique).Count-ne 1){throw 'Second-pass cross-kind syntax proof differs'}
  $proofs=@($all|Where-Object event_proof|ForEach-Object {"$($_.event_proof.options)/$($_.event_proof.events)/$($_.event_proof.ends)/$($_.event_proof.digest)"}|Sort-Object -Unique)
  if($proofs.Count-ne 1){throw 'Second-pass cross-kind raw event proof differs'}
 }
 $cpu=@{};foreach($s in Get-Phase8SecondpassSchedule cpu){$cpu[$s.directory]=$results['cpu/'+$s.directory]}
 $comparison=Get-Phase8SecondpassCpuComparison @(Get-Phase8SecondpassSchedule cpu) $cpu
 $resources=Get-Phase8GrowthCopyResourceComparison @(Get-Phase8SecondpassSchedule diagnostics|ForEach-Object {$results['diagnostics/'+$_.directory]})
 $deltas=@($comparison.deltas)+@($resources.deltas);$eventResults=@{}
 foreach($s in Get-Phase8SecondpassSchedule events){$r=$results['events/'+$s.directory].PSObject.Copy();$r.route='parse';$eventResults[$s.directory]=$r}
 $events=Get-Phase8StackCpuComparison @(Get-Phase8SecondpassSchedule events) $eventResults baseline candidate
 foreach($row in $events.deltas){$deltas+=@(New-Phase8SecondpassDelta events $row.fixture events $row.cycle $row.metric $row.baseline $row.candidate)}
 foreach($s in Get-Phase8SecondpassSchedule controls|Where-Object variant -CEQ baseline){
  $right=@(Get-Phase8SecondpassSchedule controls|Where-Object {$_.fixture-ceq $s.fixture-and $_.variant-ceq 'candidate'})[0];$a=$results['controls/'+$s.directory];$b=$results['controls/'+$right.directory]
  foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$deltas+=@(New-Phase8SecondpassDelta controls $s.fixture parse 0 $m $a.$m $b.$m)}
 }
 $accessAccepted=$true
 foreach($fixture in Get-Phase8OwnedPayloadFixtures){
  $a=@($access|Where-Object {$_.group-ceq 'access'-and $_.fixture-ceq $fixture-and $_.variant-ceq 'baseline'})[0];$b=@($access|Where-Object {$_.group-ceq 'access'-and $_.fixture-ceq $fixture-and $_.variant-ceq 'candidate'})[0]
  if($a.constructor_shared-ne $b.constructor_shared-or $a.constructor_mutable-ne $b.constructor_mutable-or $a.events_mutable-ne $b.events_mutable-or $a.events_shared-$b.events_shared-ne 3*$a.ends){$accessAccepted=$false}
  foreach($m in 'constructor_shared','constructor_mutable','events_shared','events_mutable','total_shared','total_mutable'){$deltas+=@(New-Phase8SecondpassDelta access $fixture events 0 $m $a.$m $b.$m)}
  $sides=@(Get-Phase8SecondpassSchedule access|Where-Object fixture -CEQ $fixture);$left=$results['access/'+$sides[0].directory];$right=$results['access/'+$sides[1].directory]
  foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$deltas+=@(New-Phase8SecondpassDelta access $fixture events 0 $m $left.$m $right.$m)}
 }
 foreach($fixture in 'mixed-1mb','mixed-10mb'){foreach($route in 'parse','constructor','events'){
  $a=@($native|Where-Object {$_.group-ceq 'native'-and $_.fixture-ceq $fixture-and $_.route-ceq $route-and $_.variant-ceq 'baseline'})[0];$b=@($native|Where-Object {$_.group-ceq 'native'-and $_.fixture-ceq $fixture-and $_.route-ceq $route-and $_.variant-ceq 'candidate'})[0]
  foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes','total_seconds','tagged_seconds','other_seconds','growth_seconds','heap_seconds','copy_seconds','unresolved_seconds'){
   $av=[decimal]$(if($m.EndsWith('_seconds')){$a.$m}else{$a.result.$m});$bv=[decimal]$(if($m.EndsWith('_seconds')){$b.$m}else{$b.result.$m})
   $deltas+=@(New-Phase8SecondpassDelta native $fixture $route 0 $m $av $bv)
  }
 }}
 $accepted=$comparison.accepted-and $resources.accepted-and $accessAccepted
 if($accepted-ne $p.candidate_accepted){throw 'Second-pass recorded decision differs'}
 $hot=@(foreach($n in $native){foreach($h in Get-Phase8StackHotRows @($n)){$h|Add-Member group $n.group;$h}})
 $deltas=@(ConvertTo-Phase8GrowthCopyDeltas $deltas)
 [pscustomobject]@{observations=$observations;access=$access;native=@($native|Select-Object * -ExcludeProperty rows,result);hot=$hot;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0);verdict=[pscustomobject]@{schema=1;attempts=$p.attempts.Count;valid_workloads=$results.Count;retained_failures=@($p.attempts|Where-Object status -CEQ failed).Count;diagnosis_workloads=15;comparison_workloads=152;native_profiles=$native.Count;logical_access_profiles=$access.Count;candidate_accepted=$accepted;cpu_accepted=$comparison.accepted;resources_accepted=$resources.accepted;access_model_accepted=$accessAccepted;resource_reasons=$resources.reasons;cpu_gates=$comparison.gates;events_cpu_is_gate=$false;whole_editor_speedup_claim=$false}}
}
function Test-Phase8SecondpassPublication {
 param([string]$Directory,[string]$Repository)
 $r=Read-Phase8SecondpassArchive $Directory $Repository
 foreach($pair in @(@('observations.csv',$r.observations),@('access.csv',$r.access),@('native.csv',$r.native),@('native-hot.csv',$r.hot),@('deltas.csv',$r.deltas),@('increases.csv',$r.increases))){Assert-Phase8StackTable $pair[1] (Join-Path $Directory $pair[0])}
 Assert-Phase8StackVerdict $r.verdict (Join-Path $Directory verdict.json)
 "Second-pass audit:$($r.verdict.attempts) attempts/$($r.verdict.valid_workloads) valid/$($r.verdict.native_profiles) native; accepted=$($r.verdict.candidate_accepted); all $($r.increases.Count) positive deltas retained"
}
