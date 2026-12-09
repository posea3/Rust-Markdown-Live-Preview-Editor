#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-consumer-comparison.ps1)
. (Join-Path $PSScriptRoot phase8-secondpass-evidence.ps1)
function Assert-Phase8ConsumerInventory {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository);$comparison=Get-Phase8DiagnosticScratchComparison
 if(-not $root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Consumer archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Consumer archive linked ancestor'};if([string]::Equals($a.FullName,$repo,$comparison)){$matched=$true;break}}
 if(-not $matched){throw 'Consumer archive ancestor differs'}
 $policy=Join-Path $PSScriptRoot phase8-consumer-inventory.json
 if((Get-FileHash -LiteralPath $policy).Hash-cne '16A6522B80A58C594468160C2A316B1866AEF1D245E4E458E0D23D4D07208031'){throw 'Consumer fixed policy differs'}
 $p=Get-Content -LiteralPath $policy -Raw|ConvertFrom-Json -AsHashtable
 $m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $root raw.manifest.json)))
 $queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue($root);$files=@();$hashes=@{}
 $derived=@('README.md','audit-evidence.ps1','raw.manifest.json','observations.csv','diagnosis.csv','deltas.csv','increases.csv','verdict.json')
 while($queue.Count){foreach($f in Get-ChildItem -LiteralPath $queue.Dequeue() -Force){if($f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Consumer archive linked child'};if($f.PSIsContainer){$queue.Enqueue($f.FullName)}else{$key=[IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/');if($key-cnotin $derived){$files+=@($key);$hashes[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}}}}
 Assert-Phase8SecondpassFileIdentity $files $m $p $hashes
 foreach($key in $p.current_tools.Keys){if($p.current_tools[$key]-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))){throw 'Consumer current tool identity differs'}}
 $p
}
function Resolve-Phase8ConsumerCohort {
 param([string]$Group,[ValidateSet('complete','failed')][string]$State,[object[]]$Catalog,[object[]]$Attempts)
 $schedule=@(Get-Phase8ConsumerSchedule $Group)
 if(-not $Catalog.Count-or $Catalog.Count-ne $Attempts.Count){throw 'Consumer catalog/cohort coverage differs'}
 $first=[int]$Catalog[0].sequence
 if($first-lt 1-or $first-gt $schedule.Count){throw 'Consumer resumed sequence differs'}
 for($i=0;$i-lt $Catalog.Count;$i++){
  $cat=$Catalog[$i];$a=$Attempts[$i];$sequence=$first+$i
  if($sequence-gt $schedule.Count-or [int]$cat.sequence-ne $sequence){throw 'Consumer catalog sequence/gap differs'}
  $s=$schedule[$sequence-1]
  foreach($key in 'sequence','fixture','route','cycle','variant','kind','directory'){if([string]$cat.$key-cne [string]$s.$key){throw 'Consumer catalog schedule/order differs'}}
  $expected=if($State-ceq 'failed'-and $i-eq $Catalog.Count-1){if($cat.status-cnotin @('failed','rejected')){throw 'Consumer failed cohort terminal outcome differs'};$cat.status}else{'completed'}
  if($cat.status-cne $expected-or $a.status-cne $expected-or $a.scheduled_directory-cne $s.directory-or $a.error-cne $cat.error){throw 'Consumer actual cohort outcome differs'}
  $included=$a.status-ceq 'completed'
  if($a.Contains('interpreted')){if($a.interpreted-isnot [bool]){throw 'Consumer interpretation flag differs'};$included=$a.interpreted}
  if(($included-and $a.status-cne 'completed')-or (-not $included-and $a.status-ceq 'completed'-and -not [string]$a.exclusion_reason)){throw 'Consumer interpretation/exclusion provenance differs'}
  [pscustomobject]@{schedule=$s;catalog=$cat;attempt=$a;interpreted=$included}
 }
 if($State-ceq 'complete'-and $first+$Catalog.Count-1-ne $schedule.Count){throw 'Consumer completed suffix is unfinished'}
}

function Read-Phase8ConsumerArchive {
 param([string]$Directory,[string]$Repository)
 $p=Assert-Phase8ConsumerInventory $Directory $Repository;$sources=@{};$builds=@{};$gitBytes=@{};$ancestry=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($p.runtimes.baseline-cne '5633f097317d0b7155ffd88d0ad8a96b1c49f1d6'-or $p.runtimes.candidate-cne 'a0410a31c4a66db6b51a0c90c640239965c6a5ed'-or $p.candidate_accepted-isnot [bool]){throw 'Consumer runtime/decision differs'}
 foreach($group in 'cpu','stages','controls','diagnostics'){Assert-Phase8StackTable @(Get-Phase8ConsumerSchedule $group) (Join-Path $Directory ($group+'-prospective.csv'))}
 $expected=@('diagnosis/baseline/consumer','diagnosis/baseline/cpu');foreach($v in 'baseline','candidate'){foreach($k in 'cpu','consumer','parse-allocation','constructor-growth'){$expected+=@("comparison/$v/$k")}}
 if($p.builds.Count-ne 10-or (Compare-Object -CaseSensitive @($p.builds.id|Sort-Object) @($expected|Sort-Object))){throw 'Consumer build coverage differs'}
 $lock=(Get-FileHash -LiteralPath (Join-Path $Directory Cargo.lock.snapshot)).Hash
 if($lock-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Consumer lock differs'}
 foreach($entry in $p.builds){
  $b=Get-Content -LiteralPath (Join-Path $Directory $entry.manifest) -Raw|ConvertFrom-Json -AsHashtable;Assert-Phase8StackFreshBuild $b
  $commit=Get-Phase8ConsumerRuntime $entry.variant $entry.kind $p.runtimes.baseline $p.runtimes.candidate
  if(-not $sources.ContainsKey($commit)){$sources[$commit]=Get-Phase8StackRuntimePins $Repository $commit};$pins=$sources[$commit]
  if($b.variant-cne $entry.variant-or $b.kind-cne $entry.kind-or $b.runtime_commit-cne $commit-or $b.controller_commit-cne $entry.controller_commit-or $b.lock_sha256-cne $lock-or $b.features-cne (@(Get-Phase8ConsumerFeatures $entry.kind)-join ',')-or $b.debug-ne 0-or $b.overlay_sha256.Count-or $b.binary_sha256-cnotmatch '\A[A-F0-9]{64}\z'){throw 'Consumer build identity differs'}
  Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $b.controller_commit $commit
  if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Consumer source membership differs'};foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Consumer source bytes differ'}}
  $null=Get-Phase8ConsumerArtifact ([IO.File]::ReadAllLines((Join-Path $Directory $entry.artifact))) $entry.kind $b;$builds[$entry.id]=$b
 }
 foreach($field in 'compiler_sha256','cargo_sha256'){if(@($builds.Values|ForEach-Object {$_.recipe.$field}|Sort-Object -Unique).Count-ne 1){throw 'Consumer compiler/Cargo changed'}}
 foreach($phase in 'diagnosis','comparison'){foreach($argument in '--manifest-path','--target-dir'){
  $paths=@(foreach($entry in $p.builds|Where-Object {$_.id.StartsWith($phase+'/',[StringComparison]::Ordinal)}){$arguments=@($builds[$entry.id].cargo_arguments);$at=[Array]::IndexOf($arguments,$argument);if($at-lt 0-or $at+1-ge $arguments.Count-or @($arguments|Where-Object {$_-ceq $argument}).Count-ne 1){throw 'Consumer build argument differs'};[string]$arguments[$at+1]})
  if(@($paths|Sort-Object -Unique).Count-ne 1){throw 'Consumer variants used different physical source/cache paths'}
 }}
 $results=@{};$observations=@();$timelines=@();$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lives=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$cohortIds=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lastSequence=@{};$processed=0
 foreach($cohort in $p.cohorts){
  if(-not $cohortIds.Add($cohort.id)){throw 'Consumer duplicate cohort'}
  $schedule=@(Get-Phase8ConsumerSchedule $cohort.group);Assert-Phase8StackTable $schedule (Join-Path $Directory ($cohort.directory+'/schedule.csv'))
  $catalog=@(Import-Csv (Join-Path $Directory ($cohort.directory+'/catalog.csv')));$attempts=@($p.attempts|Where-Object cohort -CEQ $cohort.id)
  foreach($o in @(Resolve-Phase8ConsumerCohort $cohort.group $cohort.state $catalog $attempts)){
   $processed++;$a=$o.attempt;$s=$o.schedule;$cat=$o.catalog;$included=$o.interpreted
   $leaf=if($a.status-ceq 'rejected'){if($cat.rejection_directory-cnotmatch '\Aprelaunch-[1-9][0-9]*-[a-f0-9]{32}\z'){throw 'Consumer rejection directory differs'};$cat.rejection_directory}else{$s.directory};if($a.group-cne $cohort.group-or $a.directory-cne ($cohort.directory+'/'+$leaf)-or $cat.error-cne $a.error){throw 'Consumer attempt/catalog differs'}
   $d=Join-Path $Directory $a.directory
   if($a.status-ceq 'rejected'){
    $rejected=Get-Content (Join-Path $d prelaunch.json) -Raw|ConvertFrom-Json -AsHashtable
    Assert-Phase8ConsumerRejection $rejected $s $a.controller_commit $a.error $d
    if($rejected.source_commit-cne (Get-Phase8ConsumerRuntime $s.variant $s.kind $p.runtimes.baseline $p.runtimes.candidate)){throw 'Consumer rejected source differs'}
    Register-Phase8GrowthCopyAttemptIdentity $rejected.run_id 0 0 $true $ids $lives
    $null=Read-Phase8GitBytes $Repository @('merge-base','--is-ancestor',$rejected.source_commit,$rejected.controller_commit) 'Consumer rejected controller ancestry differs'
    continue
   }
   $c=Get-Content (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$process=Get-Content (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable;$b=$builds[$a.build]
   Register-Phase8GrowthCopyAttemptIdentity ([string]$c.run_id) ([long]$c.pid) ([long]$process.process_creation_100ns) ($a.status-ceq 'failed') $ids $lives
   if($c.variant-cne $s.variant-or $c.fixture-cne $s.fixture-or $c.route-cne $s.route-or $c.kind-cne $s.kind-or $c.iterations-ne $s.iterations-or $c.source_commit-cne $b.runtime_commit-or $c.binary_sha256-cne $b.binary_sha256-or $c.build_controller_commit-cne $b.controller_commit-or $c.controller_commit-cne $a.controller_commit){throw 'Consumer capture/build/work differs'}
   if($ancestry.Add($b.runtime_commit+'/'+$b.controller_commit+'/'+$c.controller_commit)){Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $c.controller_commit $b.runtime_commit}
   $expectedTools=@('scripts/profile-phase8-consumer.ps1','scripts/phase8-consumer.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-growth-copy.ps1')
   if((Compare-Object -CaseSensitive @($c.tool_sha256.Keys|Sort-Object) @($expectedTools|Sort-Object))){throw 'Consumer collector membership differs'}
   foreach($key in $expectedTools){$identity=$c.controller_commit+':'+$key;if(-not $gitBytes.ContainsKey($identity)){$gitBytes[$identity]=Read-Phase8GitBytes $Repository @('show',$identity) 'Consumer collector unavailable'};if($c.tool_sha256[$key]-cnotin @(Get-Phase8IdentityHashes $gitBytes[$identity])){throw 'Consumer original collector differs'}}
   $verification=if(Test-Path (Join-Path $d verification.json)){Get-Content (Join-Path $d verification.json) -Raw|ConvertFrom-Json}else{$null}
   if([decimal]$process.process_creation_100ns-gt 0-and [decimal]$process.process_exit_100ns-gt 0){$timelines+=@([pscustomobject]@{group=$a.group;start=$process.process_creation_100ns;end=$process.process_exit_100ns})}
   if($a.status-ceq 'failed'){
    $errorText=$a.error;if($null-eq $verification){$errorText=$errorText.Replace('Consumer failed attempt retained: ','Second-pass failed attempt retained: ')}
    Assert-Phase8SecondpassFailure $c $process $verification $errorText {$null=Read-Phase8ConsumerWorkload $d};continue
   }
   if($a.status-cne 'completed'-or $verification.valid-isnot [bool]-or -not $verification.valid-or $verification.run_id-cne $c.run_id){throw 'Consumer verification differs'}
   $r=Read-Phase8ConsumerWorkload $d;$key=$a.group+'/'+$s.directory
   if($included){if($results.ContainsKey($key)-or [int]$s.sequence-ne [int]$lastSequence[$a.group]+1){throw 'Consumer duplicate/reordered interpreted occurrence'};$lastSequence[$a.group]=[int]$s.sequence;$results[$key]=$r
    $observations+=@([pscustomobject][ordered]@{group=$a.group;sequence=$s.sequence;fixture=$s.fixture;route=$s.route;cycle=$s.cycle;variant=$s.variant;iterations=$s.iterations;user_ns=$r.user_ns;kernel_ns=$r.kernel_ns;process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;collector_elapsed_ns=$r.collector_elapsed_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;syntax_digest=$r.syntax_digest})
   }
  }
 }
 if($processed-ne $p.attempts.Count){throw 'Consumer orphan attempt'}
 Assert-Phase8ConsumerChronology $timelines
 foreach($group in 'diagnosis','cpu','stages','controls','diagnostics'){if([int]$lastSequence[$group]-ne @(Get-Phase8ConsumerSchedule $group).Count){throw 'Consumer final group coverage differs'}}
 $cpu=@{};foreach($s in Get-Phase8ConsumerSchedule cpu){$cpu[$s.directory]=$results['cpu/'+$s.directory]}
 $cv=Get-Phase8SecondpassCpuComparison @(Get-Phase8ConsumerSchedule cpu) $cpu
 $stages=@{};foreach($s in Get-Phase8ConsumerSchedule stages){$stages[$s.directory]=$results['stages/'+$s.directory]}
 $sv=Get-Phase8ConsumerStageComparison @(Get-Phase8ConsumerSchedule stages) $stages
 $resources=@(Get-Phase8ConsumerSchedule diagnostics|ForEach-Object {$results['diagnostics/'+$_.directory]});$rv=Get-Phase8GrowthCopyResourceComparison $resources
 $deltas=@($cv.deltas)+@($sv.deltas)+@($rv.deltas)
 Assert-Phase8ConsumerEventProofs @($results.Values|Where-Object {$_.event_proof})
 foreach($f in Get-Phase8OwnedPayloadFixtures){
  $proofs=@($observations|Where-Object fixture -CEQ $f|Select-Object -ExpandProperty syntax_digest -Unique);if($proofs.Count-ne 1){throw 'Consumer cross-route/variant syntax proof differs'}
 }
 foreach($f in @(Get-Phase8ConsumerSchedule controls|Select-Object -ExpandProperty fixture -Unique)){
  $pair=@(Get-Phase8ConsumerSchedule controls|Where-Object fixture -CEQ $f);$a=$results['controls/'+$pair[0].directory];$b=$results['controls/'+$pair[1].directory]
  foreach($metric in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$deltas+=@(New-Phase8SecondpassDelta controls $f parse 0 $metric ([decimal]$a.$metric) ([decimal]$b.$metric))}
 }
 $deltas=@(ConvertTo-Phase8GrowthCopyDeltas $deltas)
 $accepted=$cv.accepted-and $rv.accepted
 if($accepted-ne $p.candidate_accepted){throw 'Consumer pinned verdict differs'}
 [pscustomobject]@{observations=$observations;diagnosis=@($observations|Where-Object group -CEQ diagnosis);deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0);verdict=[pscustomobject][ordered]@{schema=1;attempts=$p.attempts.Count;valid=$observations.Count;direct_windows=16*@($observations|Where-Object route -CIn @('build','drop')).Count;native_profiles=0;candidate_accepted=$accepted;cpu_gates=$cv.gates;resource_accepted=$rv.accepted;resource_reasons=$rv.reasons;stage_cpu='direct per-iteration user/kernel windows; diagnostic only; no subtraction';baseline=$p.runtimes.baseline;candidate=$p.runtimes.candidate}}
}
function Export-Phase8ConsumerEvidence {param($Result,[string]$Directory)
 foreach($name in 'observations','diagnosis','deltas','increases'){@($Result.$name)|Export-Csv (Join-Path $Directory ($name+'.csv')) -NoTypeInformation}
 $Result.verdict|ConvertTo-Json -Depth 8|Set-Content (Join-Path $Directory verdict.json)
}
function Test-Phase8ConsumerPublication {param([string]$Directory,[string]$Repository)
 $r=Read-Phase8ConsumerArchive $Directory $Repository
 Invoke-Phase8DiagnosticScratch $Repository (Join-Path $Repository target/phase-08-consumer-build-drop/replay) {param($scratch)
  Export-Phase8ConsumerEvidence $r $scratch
  foreach($name in 'observations','diagnosis','deltas','increases'){Assert-Phase8StackTable @($r.$name) (Join-Path $Directory ($name+'.csv'))}
  Assert-Phase8StackVerdict $r.verdict (Join-Path $Directory verdict.json)
 }
 "Consumer audit:$($r.verdict.attempts) attempts/$($r.verdict.valid) valid/$($r.verdict.direct_windows) direct windows; accepted=$($r.verdict.candidate_accepted); all $($r.increases.Count) positive deltas retained"
}
