#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-build-drop.ps1)
. (Join-Path $PSScriptRoot phase8-secondpass-evidence.ps1)
function Assert-Phase8BuildDropFailedVerification {param([string]$Directory,$Capture,$Process,$Verification,[string]$ErrorText)
 Assert-Phase8SecondpassFailure $Capture $Process $Verification $ErrorText {$null=Read-Phase8BuildDropValidation $Directory $Capture $Process}
}
function Assert-Phase8BuildDropAttemptHistory {param([object[]]$Rows)
 $groups=@('diagnosis','cpu','controls','diagnostics','native');$rank=-1;$lastCatalog=0L;$lastExit=0D;$accepted=@{};$next=@{};$cohorts=@{};$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($r in $Rows){
  $index=[Array]::IndexOf($groups,[string]$r.group)
  if($index-lt 0-or $index-lt $rank){throw 'Build/drop all-attempt phase differs'};$rank=$index
  if(-not $r.cohort){throw 'Build/drop all-attempt cohort missing'}
  if($cohorts[$r.group]-cne $r.cohort){if(-not $seen.Add($r.group+'/'+$r.cohort)){throw 'Build/drop resumed old cohort'};$cohorts[$r.group]=$r.cohort;$next[$r.group]=[int]$accepted[$r.group]+1}
  if($r.sequence-ne $next[$r.group]-or $r.status-cnotin @('completed','failed','rejected')-or $r.included-isnot [bool]-or ($r.included-and $r.status-cne 'completed')){throw 'Build/drop all-attempt pending sequence/outcome differs'}
  if($r.status-ceq 'completed'){$next[$r.group]++}
  if($r.included){if($r.sequence-ne [int]$accepted[$r.group]+1){throw 'Build/drop included sequence differs'};$accepted[$r.group]=[int]$r.sequence}
  $stamp=[DateTimeOffset]::MinValue
  if(-not [DateTimeOffset]::TryParseExact([string]$r.started_utc,'o',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$stamp)-or $stamp.Offset-ne [TimeSpan]::Zero-or $stamp.UtcTicks-le $lastCatalog){throw 'Build/drop all-attempt catalog time differs'};$lastCatalog=$stamp.UtcTicks
  $catalog=[decimal]$stamp.UtcDateTime.ToFileTimeUtc();$start=ConvertTo-Phase8EditCostNumber ([string]$r.start);$end=ConvertTo-Phase8EditCostNumber ([string]$r.end);$pidValue=ConvertTo-Phase8EditCostNumber ([string]$r.pid)
  if($catalog-lt $lastExit){throw 'Build/drop attempt admitted before prior exit'}
  if($pidValue-eq 0){if($r.status-ceq 'completed'-or $start-ne 0-or $end-ne 0){throw 'Build/drop unlaunched lifetime invented'}}else{
   if($r.status-ceq 'rejected'-or $start-le 0-or $end-le $start-or $start-lt $catalog-or $start-lt $lastExit){throw 'Build/drop launched lifetime incomplete/overlapping'};$lastExit=$end
  }
 }
}
function Update-Phase8BuildDropPolicyPin {param([string]$Text,[string]$Hash)
 if($Hash-cnotmatch '\A[A-F0-9]{64}\z'){throw 'Build/drop policy pin hash differs'}
 $pattern='(?m)^[ \t]*if\(\(Get-FileHash -LiteralPath \$policy\)\.Hash-cne ''(?<pin>[A-F0-9]{64})''\)\{throw ''Consumer fixed policy differs''\}\r?$'
 $matches=[regex]::Matches($Text,$pattern);if($matches.Count-ne 1){throw 'Build/drop policy pin coverage differs'}
 $pin=$matches[0].Groups['pin'];$Text.Remove($pin.Index,$pin.Length).Insert($pin.Index,$Hash)
}
function Assert-Phase8BuildDropChronology {param([object[]]$Rows)
 $last=0D;$rank=-1;$groups=@('diagnosis','cpu','controls','diagnostics','native')
 foreach($r in $Rows){$index=[Array]::IndexOf($groups,[string]$r.group);$start=ConvertTo-Phase8EditCostNumber ([string]$r.start);$end=ConvertTo-Phase8EditCostNumber ([string]$r.end)
  if($index-lt $rank-or $index-lt 0-or $end-le $start-or $start-lt $last){throw 'Build/drop frozen-order/all-attempt lifetime differs'};$rank=$index;$last=$end
 }
}
function Get-Phase8BuildDropNativeComparison {param([object[]]$Schedule,[hashtable]$Results)
 $expected=@(Get-Phase8BuildDropSchedule native)
 if($Schedule.Count-ne 8-or $Results.Count-ne 8){throw 'Native comparison coverage differs'}
 for($i=0;$i-lt 8;$i++){
  $s=$Schedule[$i];$e=$expected[$i]
  foreach($key in 'sequence','fixture','route','cycle','variant','kind','iterations','warmups','directory'){if([string]$s.$key-cne [string]$e.$key){throw 'Native comparison schedule differs'}}
  if(-not $Results.ContainsKey($s.directory)){throw 'Native comparison occurrence missing'};$r=$Results[$s.directory]
  if($r.fixture-cne $s.fixture-or $r.route-cne $s.route-or $r.variant-cne $s.variant-or $r.batch_size-ne $s.iterations){throw 'Native comparison work differs'}
  foreach($key in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$key)}
  foreach($key in 'samples','duration_seconds','total_seconds','tagged_seconds','other_seconds','growth_seconds','heap_seconds','copy_seconds','unresolved_seconds'){$null=ConvertTo-Phase8StackWeight ([string]$r.$key)}
  if($r.process_ns-ne $r.user_ns+$r.kernel_ns){throw 'Native CPU sum differs'}
 }
 for($i=0;$i-lt 8;$i+=2){
  $s=$Schedule[$i];$a=$Results[$s.directory];$b=$Results[$Schedule[$i+1].directory]
  foreach($key in 'source_digest','syntax_digest','event_proof'){if([string]$a.$key-cne [string]$b.$key){throw 'Native comparison proof differs'}}
  foreach($metric in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes','samples','duration_seconds','total_seconds','tagged_seconds','other_seconds','growth_seconds','heap_seconds','copy_seconds','unresolved_seconds'){
   New-Phase8SecondpassDelta native $s.fixture $s.route 0 $metric ([decimal]$a.$metric) ([decimal]$b.$metric)
  }
 }
}
function Assert-Phase8BuildDropInventory {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository);$comparison=Get-Phase8DiagnosticScratchComparison
 if(-not $root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Consumer archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Consumer archive linked ancestor'};if([string]::Equals($a.FullName,$repo,$comparison)){$matched=$true;break}}
 if(-not $matched){throw 'Consumer archive ancestor differs'}
 $policy=Join-Path $PSScriptRoot phase8-build-drop-inventory.json
 if((Get-FileHash -LiteralPath $policy).Hash-cne '543C4DF67E8421296F29A637958974E6DD656739E289246B0EEB1FEBC3837DC8'){throw 'Consumer fixed policy differs'}
 $p=Get-Content -LiteralPath $policy -Raw|ConvertFrom-Json -AsHashtable
 $m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $root raw.manifest.json)))
 $queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue($root);$files=@();$hashes=@{}
 $derived=@('README.md','audit-evidence.ps1','raw.manifest.json','observations.csv','diagnosis.csv','native.csv','native-hot.csv','deltas.csv','increases.csv','verdict.json')
 while($queue.Count){foreach($f in Get-ChildItem -LiteralPath $queue.Dequeue() -Force){if($f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Consumer archive linked child'};if($f.PSIsContainer){$queue.Enqueue($f.FullName)}else{$key=[IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/');if($key-cnotin $derived){$files+=@($key);$hashes[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}}}}
 Assert-Phase8SecondpassFileIdentity $files $m $p $hashes
 foreach($key in $p.current_tools.Keys){if($p.current_tools[$key]-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))){throw 'Consumer current tool identity differs'}}
 $p
}
function Resolve-Phase8BuildDropCohort {
 param([string]$Group,[ValidateSet('complete','failed')][string]$State,[object[]]$Catalog,[object[]]$Attempts)
 $schedule=@(Get-Phase8BuildDropSchedule $Group)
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

function Read-Phase8BuildDropArchive {
 param([string]$Directory,[string]$Repository)
 $p=Assert-Phase8BuildDropInventory $Directory $Repository;$sources=@{};$builds=@{};$gitBytes=@{};$ancestry=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($p.runtimes.baseline-cne '428c10583ef3fe01140a3bf063d929d47cde4ff8'-or $p.runtimes.candidate-cne '6eeac4017fd4fd0fb45f14e338633b1c309c905a'-or $p.candidate_accepted-isnot [bool]){throw 'Consumer runtime/decision differs'}
 foreach($path in @((Join-Path $Directory native-tools.json),(Join-Path $Repository docs/performance/2026-12-07-stack-cpu/native-tools.json))){if((Get-FileHash -LiteralPath $path).Hash-cne 'BFA331F7D6A8B4D9795096009CE9EA849318D9F06FCA73CE75571717C59E6954'){throw 'Build/drop native tool authority differs'}}
 foreach($group in 'cpu','controls','diagnostics','native'){Assert-Phase8StackTable @(Get-Phase8BuildDropSchedule $group) (Join-Path $Directory ($group+'-prospective.csv'))}
 $expected=@('diagnosis/baseline/native');foreach($v in 'baseline','candidate'){foreach($k in 'cpu','native','parse-allocation','constructor-growth'){$expected+=@("comparison/$v/$k")}}
 if($p.builds.Count-ne 9-or (Compare-Object -CaseSensitive @($p.builds.id|Sort-Object) @($expected|Sort-Object))){throw 'Consumer build coverage differs'}
 $lock=(Get-FileHash -LiteralPath (Join-Path $Directory Cargo.lock.snapshot)).Hash
 if($lock-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Consumer lock differs'}
 foreach($entry in $p.builds){
  $b=Get-Content -LiteralPath (Join-Path $Directory $entry.manifest) -Raw|ConvertFrom-Json -AsHashtable;Assert-Phase8StackFreshBuild $b
  $commit=Get-Phase8BuildDropRuntime $entry.variant $entry.kind $p.runtimes.baseline $p.runtimes.candidate
  if(-not $sources.ContainsKey($commit)){$sources[$commit]=Get-Phase8StackRuntimePins $Repository $commit};$pins=$sources[$commit]
  if($b.variant-cne $entry.variant-or $b.kind-cne $entry.kind-or $b.runtime_commit-cne $commit-or $b.controller_commit-cne $entry.controller_commit-or $b.lock_sha256-cne $lock-or $b.features-cne (@(Get-Phase8BuildDropFeatures $entry.kind)-join ',')-or $b.debug-ne [int]($entry.kind-ceq 'native')-or $b.overlay_sha256.Count-or $b.binary_sha256-cnotmatch '\A[A-F0-9]{64}\z'){throw 'Consumer build identity differs'}
  Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $b.controller_commit $commit
  if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Consumer source membership differs'};foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Consumer source bytes differ'}}
  $null=Get-Phase8BuildDropArtifact ([IO.File]::ReadAllLines((Join-Path $Directory $entry.artifact))) $entry.kind $b;$builds[$entry.id]=$b
  if($b.debug){$identity=Get-Content (Join-Path $Directory $entry.debug_identity) -Raw|ConvertFrom-Json;if($b.pdb_sha256-cnotmatch '\A[A-F0-9]{64}\z'-or $identity.binary_sha256-cne $b.binary_sha256-or $identity.pdb_sha256-cne $b.pdb_sha256-or $identity.identity-cnotmatch '\A[A-F0-9]{32}-[1-9][0-9]*\z'){throw 'Build/drop PE/PDB certificate differs'}}
 }
 foreach($field in 'compiler_sha256','cargo_sha256'){if(@($builds.Values|ForEach-Object {$_.recipe.$field}|Sort-Object -Unique).Count-ne 1){throw 'Consumer compiler/Cargo changed'}}
 foreach($phase in 'diagnosis','comparison'){foreach($argument in '--manifest-path','--target-dir'){
  $paths=@(foreach($entry in $p.builds|Where-Object {$_.id.StartsWith($phase+'/',[StringComparison]::Ordinal)}){$arguments=@($builds[$entry.id].cargo_arguments);$at=[Array]::IndexOf($arguments,$argument);if($at-lt 0-or $at+1-ge $arguments.Count-or @($arguments|Where-Object {$_-ceq $argument}).Count-ne 1){throw 'Consumer build argument differs'};[string]$arguments[$at+1]})
  if(@($paths|Sort-Object -Unique).Count-ne 1){throw 'Consumer variants used different physical source/cache paths'}
 }}
 $results=@{};$native=@();$observations=@();$timelines=@();$history=@();$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lives=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$cohortIds=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lastSequence=@{};$processed=0
 foreach($cohort in $p.cohorts){
  if(-not $cohortIds.Add($cohort.id)){throw 'Consumer duplicate cohort'}
  $schedule=@(Get-Phase8BuildDropSchedule $cohort.group);Assert-Phase8StackTable $schedule (Join-Path $Directory ($cohort.directory+'/schedule.csv'))
  $catalog=@(Import-Csv (Join-Path $Directory ($cohort.directory+'/catalog.csv')));$attempts=@($p.attempts|Where-Object cohort -CEQ $cohort.id)
  foreach($o in @(Resolve-Phase8BuildDropCohort $cohort.group $cohort.state $catalog $attempts)){
   $processed++;$a=$o.attempt;$s=$o.schedule;$cat=$o.catalog;$included=$o.interpreted
   $leaf=if($a.status-ceq 'rejected'){if($cat.rejection_directory-cnotmatch '\Aprelaunch-[1-9][0-9]*-[a-f0-9]{32}\z'){throw 'Consumer rejection directory differs'};$cat.rejection_directory}else{$s.directory};if($a.group-cne $cohort.group-or $a.directory-cne ($cohort.directory+'/'+$leaf)-or $cat.error-cne $a.error){throw 'Consumer attempt/catalog differs'}
   $d=Join-Path $Directory $a.directory
   $h=[pscustomobject]@{group=$a.group;cohort=$cohort.id;sequence=[int]$s.sequence;status=$a.status;included=[bool]$included;started_utc=$cat.started_utc;pid=0;start=0;end=0};$history+=@($h)
   if($a.status-ceq 'rejected'){
    $rejected=Get-Content (Join-Path $d prelaunch.json) -Raw|ConvertFrom-Json -AsHashtable
    Assert-Phase8ConsumerRejection $rejected $s $a.controller_commit $a.error $d
    if($rejected.source_commit-cne (Get-Phase8BuildDropRuntime $s.variant $s.kind $p.runtimes.baseline $p.runtimes.candidate)){throw 'Consumer rejected source differs'}
    Register-Phase8GrowthCopyAttemptIdentity $rejected.run_id 0 0 $true $ids $lives
    $null=Read-Phase8GitBytes $Repository @('merge-base','--is-ancestor',$rejected.source_commit,$rejected.controller_commit) 'Consumer rejected controller ancestry differs'
    continue
   }
   $c=Get-Content (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$process=Get-Content (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable;$b=$builds[$a.build]
   $h.pid=$c.pid;$h.start=$process.process_creation_100ns;$h.end=if($null-eq $process.process_exit_100ns){0}else{$process.process_exit_100ns}
   Register-Phase8GrowthCopyAttemptIdentity ([string]$c.run_id) ([long]$c.pid) ([long]$process.process_creation_100ns) ($a.status-ceq 'failed') $ids $lives
   if($c.variant-cne $s.variant-or $c.fixture-cne $s.fixture-or $c.route-cne $s.route-or $c.kind-cne $s.kind-or $c.iterations-ne $s.iterations-or $c.source_commit-cne $b.runtime_commit-or $c.binary_sha256-cne $b.binary_sha256-or $c.build_controller_commit-cne $b.controller_commit-or $c.controller_commit-cne $a.controller_commit){throw 'Consumer capture/build/work differs'}
   if($ancestry.Add($b.runtime_commit+'/'+$b.controller_commit+'/'+$c.controller_commit)){Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $c.controller_commit $b.runtime_commit}
   $profile=if($s.kind-ceq 'native'){'scripts/profile-phase8-build-drop-native.ps1'}else{'scripts/profile-phase8-build-drop.ps1'}
   $expectedTools=@($profile,'scripts/phase8-build-drop.ps1','scripts/phase8-consumer.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-growth-copy.ps1')
   if((Compare-Object -CaseSensitive @($c.tool_sha256.Keys|Sort-Object) @($expectedTools|Sort-Object))){throw 'Consumer collector membership differs'}
   foreach($key in $expectedTools){$identity=$c.controller_commit+':'+$key;if(-not $gitBytes.ContainsKey($identity)){$gitBytes[$identity]=Read-Phase8GitBytes $Repository @('show',$identity) 'Consumer collector unavailable'};if($c.tool_sha256[$key]-cnotin @(Get-Phase8IdentityHashes $gitBytes[$identity])){throw 'Consumer original collector differs'}}
   $verification=if(Test-Path (Join-Path $d verification.json)){Get-Content (Join-Path $d verification.json) -Raw|ConvertFrom-Json}else{$null}
   if([decimal]$process.process_creation_100ns-gt 0-and [decimal]$process.process_exit_100ns-gt 0){$timelines+=@([pscustomobject]@{group=$a.group;start=$process.process_creation_100ns;end=$process.process_exit_100ns})}
   if($a.status-ceq 'failed'){
    $errorText=$a.error;if($null-eq $verification){$errorText=$errorText.Replace('Build/drop native failed attempt retained: ','Second-pass failed attempt retained: ').Replace('Build/drop failed attempt retained: ','Second-pass failed attempt retained: ')}
    Assert-Phase8BuildDropFailedVerification $d $c $process $verification $errorText;continue
   }
   if($a.status-cne 'completed'-or $verification.valid-isnot [bool]-or -not $verification.valid-or $verification.run_id-cne $c.run_id){throw 'Consumer verification differs'}
   $validation=Read-Phase8BuildDropValidation $d $c $process;$r=$validation.result;$key=$a.group+'/'+$s.directory
   Assert-Phase8StackVerdict $r (Join-Path $d result.json)
   if($s.kind-ceq 'native'){
    $entry=@($p.builds|Where-Object id -CEQ $a.build)[0];$identity=Get-Content (Join-Path $Directory $entry.debug_identity) -Raw|ConvertFrom-Json
    if($c.pdb_sha256-cne $b.pdb_sha256-or $c.pdb_identity-cne $identity.identity){throw 'Native build/drop PDB differs'}
    $n=$validation.native
    Assert-Phase8StackTable @($n.rows) (Join-Path $d stacks.csv)
    Assert-Phase8StackVerdict ($n|Select-Object * -ExcludeProperty rows,result) (Join-Path $d samples.json)
    $n|Add-Member group $a.group;if($included){$native+=@($n)}
   }
   if($included){if($results.ContainsKey($key)-or [int]$s.sequence-ne [int]$lastSequence[$a.group]+1){throw 'Consumer duplicate/reordered interpreted occurrence'};$lastSequence[$a.group]=[int]$s.sequence;$results[$key]=$r
    $observations+=@([pscustomobject][ordered]@{group=$a.group;sequence=$s.sequence;fixture=$s.fixture;route=$s.route;cycle=$s.cycle;variant=$s.variant;iterations=$s.iterations;user_ns=$r.user_ns;kernel_ns=$r.kernel_ns;process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;collector_elapsed_ns=$r.collector_elapsed_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;syntax_digest=$r.syntax_digest})
   }
  }
 }
 if($processed-ne $p.attempts.Count){throw 'Consumer orphan attempt'}
 Assert-Phase8BuildDropAttemptHistory $history
 Assert-Phase8BuildDropChronology $timelines
 foreach($group in 'diagnosis','cpu','controls','diagnostics','native'){if([int]$lastSequence[$group]-ne @(Get-Phase8BuildDropSchedule $group).Count){throw 'Consumer final group coverage differs'}}
 $cpu=@{};foreach($s in Get-Phase8BuildDropSchedule cpu){$cpu[$s.directory]=$results['cpu/'+$s.directory]}
 $cv=Get-Phase8SecondpassCpuComparison @(Get-Phase8BuildDropSchedule cpu) $cpu
 $nativeResults=@{};foreach($s in Get-Phase8BuildDropSchedule native){$n=@($native|Where-Object {$_.group-ceq 'native'-and $_.fixture-ceq $s.fixture-and $_.route-ceq $s.route-and $_.variant-ceq $s.variant})[0];$r=$results['native/'+$s.directory].PSObject.Copy();foreach($metric in 'samples','duration_seconds','total_seconds','tagged_seconds','other_seconds','growth_seconds','heap_seconds','copy_seconds','unresolved_seconds'){$r|Add-Member $metric $n.$metric};$nativeResults[$s.directory]=$r}
 $nv=@(Get-Phase8BuildDropNativeComparison @(Get-Phase8BuildDropSchedule native) $nativeResults)
 $resources=@(Get-Phase8BuildDropSchedule diagnostics|ForEach-Object {$results['diagnostics/'+$_.directory]});$rv=Get-Phase8GrowthCopyResourceComparison $resources
 $deltas=@($cv.deltas)+@($nv)+@($rv.deltas)
 Assert-Phase8ConsumerEventProofs @($results.Values|Where-Object {$_.event_proof})
 foreach($f in Get-Phase8OwnedPayloadFixtures){
  $proofs=@($observations|Where-Object fixture -CEQ $f|Select-Object -ExpandProperty syntax_digest -Unique);if($proofs.Count-ne 1){throw 'Consumer cross-route/variant syntax proof differs'}
 }
 foreach($f in @(Get-Phase8BuildDropSchedule controls|Select-Object -ExpandProperty fixture -Unique)){
  $pair=@(Get-Phase8BuildDropSchedule controls|Where-Object fixture -CEQ $f);$a=$results['controls/'+$pair[0].directory];$b=$results['controls/'+$pair[1].directory]
  foreach($metric in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$deltas+=@(New-Phase8SecondpassDelta controls $f parse 0 $metric ([decimal]$a.$metric) ([decimal]$b.$metric))}
 }
 $deltas=@(ConvertTo-Phase8GrowthCopyDeltas $deltas)
 $accepted=$cv.accepted-and $rv.accepted
 if($accepted-ne $p.candidate_accepted){throw 'Consumer pinned verdict differs'}
 $nativeRows=@($native|ForEach-Object {$_|Select-Object group,variant,fixture,route,samples,duration_seconds,total_seconds,tagged_seconds,other_seconds,growth_seconds,heap_seconds,copy_seconds,unresolved_seconds})
 $hot=@(foreach($n in $native){foreach($h in @(Get-Phase8StackHotRows @($n))){$h|Add-Member group $n.group -PassThru}})
 [pscustomobject]@{observations=$observations;diagnosis=@($observations|Where-Object group -CEQ diagnosis);native=$nativeRows;hot=$hot;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0);verdict=[pscustomobject][ordered]@{schema=1;attempts=$p.attempts.Count;valid=$observations.Count;native_profiles=$native.Count;candidate_accepted=$accepted;cpu_gates=$cv.gates;resource_accepted=$rv.accepted;resource_reasons=$rv.reasons;native_weights='QPC stack residence; diagnostic only; no subtraction';baseline=$p.runtimes.baseline;candidate=$p.runtimes.candidate}}
}
function Export-Phase8BuildDropEvidence {param($Result,[string]$Directory)
 foreach($name in 'observations','diagnosis','deltas','increases'){@($Result.$name)|Export-Csv (Join-Path $Directory ($name+'.csv')) -NoTypeInformation}
 @($Result.native)|Export-Csv (Join-Path $Directory native.csv) -NoTypeInformation;@($Result.hot)|Export-Csv (Join-Path $Directory native-hot.csv) -NoTypeInformation
 $Result.verdict|ConvertTo-Json -Depth 8|Set-Content (Join-Path $Directory verdict.json)
}
function Test-Phase8BuildDropPublication {param([string]$Directory,[string]$Repository)
 $r=Read-Phase8BuildDropArchive $Directory $Repository
 Invoke-Phase8DiagnosticScratch $Repository (Join-Path $Repository target/phase-08-build-drop-native/replay) {param($scratch)
  Export-Phase8BuildDropEvidence $r $scratch
  foreach($name in 'observations','diagnosis','deltas','increases'){Assert-Phase8StackTable @($r.$name) (Join-Path $Directory ($name+'.csv'))}
  Assert-Phase8StackTable @($r.native) (Join-Path $Directory native.csv);Assert-Phase8StackTable @($r.hot) (Join-Path $Directory native-hot.csv)
  Assert-Phase8StackVerdict $r.verdict (Join-Path $Directory verdict.json)
 }
 "Build/drop audit:$($r.verdict.attempts) attempts/$($r.verdict.valid) valid/$($r.verdict.native_profiles) native profiles; accepted=$($r.verdict.candidate_accepted); all $($r.increases.Count) positive deltas retained"
}
