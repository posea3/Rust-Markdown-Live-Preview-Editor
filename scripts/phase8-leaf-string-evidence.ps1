#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-leaf-string-comparison.ps1)
. (Join-Path $PSScriptRoot phase8-secondpass-evidence.ps1)
function Assert-Phase8LeafStringCaptureMode {param($Capture)
 if($Capture.kind-isnot [string]){throw 'Leaf String capture kind type differs'}
 $mode=switch -CaseSensitive($Capture.kind){
  {$_-cin @('cpu','leaf-cpu','native','native-control')}{'cpu'}
  {$_-cin @('child-requests','parse-allocation')}{'allocation'}
  'constructor-growth'{'growth'}
  default{throw 'Leaf String capture kind differs'}
 }
 if($Capture.mode-isnot [string]-or $Capture.mode-cne $mode-or $Capture.policy-isnot [string]-or $Capture.policy-cne 'optimized'){throw 'Leaf String capture mode/policy differs'}
}
function Assert-Phase8LeafStringFailedVerification {param([string]$Directory,$Capture,$Process,$Verification,[string]$ErrorText)
 Assert-Phase8LeafStringCaptureMode $Capture
 if($null-ne $Verification-and ($Process.exit_available-isnot [bool]-or -not $Process.exit_available)){throw 'Assembly completed verification has no known target exit'}
 if($null-ne $Verification){$hasIdentity=if($Verification-is [Collections.IDictionary]){$Verification.Contains('failure_identity')}else{$Verification.PSObject.Properties.Name-ccontains 'failure_identity'};if($hasIdentity-and ($Verification.failure_identity-isnot [string]-or -not $Verification.failure_identity.StartsWith('assembly-validation-v1|',[StringComparison]::Ordinal))){throw 'Assembly verification identity type differs'}}
 Assert-Phase8SecondpassFailure $Capture $Process $Verification $ErrorText {
  try{$null=Read-Phase8LeafStringValidation $Directory $Capture $Process}catch{
   $originalDirectory=if($Capture.validation_directory){[string]$Capture.validation_directory}else{$Directory}
   $original=Get-Phase8LeafStringFailureIdentity $ErrorText $originalDirectory
   $actual=Get-Phase8LeafStringFailureIdentity $_.Exception.Message $Directory
   if(($Verification.failure_identity-and $Verification.failure_identity-cne $original)-or $actual-cne $original){throw 'Assembly verification failure identity differs'}
   # The parent still verifies the original catalog and sidecar text verbatim.
   throw $ErrorText
  }
 }
}
function Get-Phase8LeafStringSamplerLifetime {param($Sampler,$Process)
 if($Sampler.started-isnot [bool]-or $Sampler.exit_available-isnot [bool]){throw 'Assembly sampler started/exit type differs'}
 $h=[ordered]@{sampler_pid=0D;sampler_start=0D;sampler_end=0D;sampler_exit_available=$false}
 if(-not $Sampler.started){
  foreach($field in 'pid','creation_100ns'){if($null-ne $Sampler[$field]-and (ConvertTo-Phase8EditCostNumber ([string]$Sampler[$field]))-ne 0){throw 'Assembly unstarted sampler invented identity'}}
  if($Sampler.exit_available-or $null-ne $Sampler.exit_code-or $null-ne $Sampler.exit_100ns){throw 'Assembly unstarted sampler invented exit'}
 }else{
  $h.sampler_pid=ConvertTo-Phase8EditCostNumber ([string]$Sampler.pid);$h.sampler_start=ConvertTo-Phase8EditCostNumber ([string]$Sampler.creation_100ns);$h.sampler_end=ConvertTo-Phase8EditCostNumber ([string]$Sampler.exit_100ns)
  if($h.sampler_pid-le 0-or $h.sampler_start-le 0-or $h.sampler_end-le $h.sampler_start-or -not $Sampler.exit_available-or $null-eq $Sampler.exit_code-or $Sampler.exit_code-is [bool]-or [string]$Sampler.exit_code-cnotmatch '\A(?:0|[1-9][0-9]*|-[1-9][0-9]*)\z'-or [decimal]$Sampler.exit_code-lt [int]::MinValue-or [decimal]$Sampler.exit_code-gt [int]::MaxValue-or [long]$Process.pid-le 0-or $h.sampler_start-lt [decimal]$Process.process_creation_100ns){throw 'Assembly known sampler lifetime incomplete'}
  $h.sampler_exit_available=$true
 };[pscustomobject]$h
}
function Get-Phase8LeafStringArchiveDecision {param([string]$Cohort,$Catalog,[object[]]$Exclusions)
 $matches=@($Exclusions|Where-Object {$_.cohort-ceq $Cohort-and $_.scheduled_directory-ceq $Catalog.directory})
 if($matches.Count-gt 1){throw 'Assembly duplicate exclusion'}
 if($matches.Count){if($Catalog.status-cne 'completed'-or $matches[0].reason-isnot [string]-or [string]::IsNullOrWhiteSpace($matches[0].reason)){throw 'Assembly exclusion outcome/reason differs'};return @{interpreted=$false;exclusion_reason=[string]$matches[0].reason}}
 @{interpreted=($Catalog.status-ceq 'completed');exclusion_reason=''}
}
function Add-Phase8LeafStringGateResult {param([string]$Group,$Catalog,$Decision,$Result,[hashtable]$Cpu,[Collections.Generic.List[object]]$Resources)
 if(-not $Decision.interpreted){return}
 if($Group-ceq 'cpu'){if($Cpu.ContainsKey($Catalog.directory)){throw 'Assembly duplicate interpreted CPU occurrence'};$Cpu[$Catalog.directory]=$Result}
 if($Group-ceq 'diagnostics'){$Resources.Add($Result)}
}
function Assert-Phase8LeafStringAttemptHistory {param([object[]]$Rows)
 $groups=@('diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu','cpu','controls','diagnostics','requests','leaf-cpu','native');$rank=-1;$lastCatalog=0L;$lastExit=0D;$accepted=@{};$next=@{};$cohorts=@{};$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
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
  if($r.PSObject.Properties.Name-ccontains 'sampler_pid'){
   $samplerPid=ConvertTo-Phase8EditCostNumber ([string]$r.sampler_pid);$samplerStart=ConvertTo-Phase8EditCostNumber ([string]$r.sampler_start);$samplerEnd=ConvertTo-Phase8EditCostNumber ([string]$r.sampler_end)
   if($samplerPid-eq 0){if($samplerStart-ne 0-or $samplerEnd-ne 0-or $r.sampler_exit_available){throw 'Assembly unlaunched sampler lifetime invented'}}else{
    if($pidValue-eq 0-or $r.sampler_exit_available-isnot [bool]-or -not $r.sampler_exit_available-or $samplerStart-lt $start-or $samplerEnd-le $samplerStart){throw 'Assembly sampler lifetime incomplete'}
    $lastExit=[Math]::Max($lastExit,$samplerEnd)
   }
  }
 }
}
function Update-Phase8LeafStringPolicyPin {param([string]$Text,[string]$Hash)
 if($Hash-cnotmatch '\A[A-F0-9]{64}\z'){throw 'Build/drop policy pin hash differs'}
 $pattern='(?m)^[ \t]*if\(\(Get-FileHash -LiteralPath \$policy\)\.Hash-cne ''(?<pin>[A-F0-9]{64})''\)\{throw ''Consumer fixed policy differs''\}\r?$'
 $matches=[regex]::Matches($Text,$pattern);if($matches.Count-ne 1){throw 'Build/drop policy pin coverage differs'}
 $pin=$matches[0].Groups['pin'];$Text.Remove($pin.Index,$pin.Length).Insert($pin.Index,$Hash)
}
function Assert-Phase8LeafStringChronology {param([object[]]$Rows)
 $last=0D;$rank=-1;$groups=@('diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu','cpu','controls','diagnostics','requests','leaf-cpu','native')
 foreach($r in $Rows){$index=[Array]::IndexOf($groups,[string]$r.group);$start=ConvertTo-Phase8EditCostNumber ([string]$r.start);$end=ConvertTo-Phase8EditCostNumber ([string]$r.end)
  if($index-lt $rank-or $index-lt 0-or $end-le $start-or $start-lt $last){throw 'Build/drop frozen-order/all-attempt lifetime differs'};$rank=$index;$last=$end
 }
}
function Assert-Phase8LeafStringInventory {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository);$comparison=Get-Phase8DiagnosticScratchComparison
 if(-not $root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Consumer archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Consumer archive linked ancestor'};if([string]::Equals($a.FullName,$repo,$comparison)){$matched=$true;break}}
 if(-not $matched){throw 'Consumer archive ancestor differs'}
 $policy=Join-Path $PSScriptRoot phase8-leaf-string-inventory.json
 if((Get-FileHash -LiteralPath $policy).Hash-cne 'AC9A78CEDF12F1245294CF110F10AA079C4F1CF594543FFF609A67C31DCAE5D0'){throw 'Consumer fixed policy differs'}
 $p=Get-Content -LiteralPath $policy -Raw|ConvertFrom-Json -AsHashtable
 $m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $root raw.manifest.json)))
 $queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue($root);$files=@();$hashes=@{}
 $derived=@('README.md','audit-evidence.ps1','raw.manifest.json','observations.csv','diagnosis.csv','requests.csv','native.csv','native-hot.csv','native-buckets.csv','leaf-cpu.csv','leaf-summary.csv','deltas.csv','increases.csv','verdict.json')
 while($queue.Count){foreach($f in Get-ChildItem -LiteralPath $queue.Dequeue() -Force){if($f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Consumer archive linked child'};if($f.PSIsContainer){$queue.Enqueue($f.FullName)}else{$key=[IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/');if($key-cnotin $derived){$files+=@($key);$hashes[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}}}}
 Assert-Phase8SecondpassFileIdentity $files $m $p $hashes
 foreach($key in $p.current_tools.Keys){if($p.current_tools[$key]-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))){throw 'Consumer current tool identity differs'}}
 $p
}
function Resolve-Phase8LeafStringCohort {
 param([string]$Group,[ValidateSet('complete','failed')][string]$State,[object[]]$Catalog,[object[]]$Attempts)
 $schedule=@(Get-Phase8LeafStringSchedule $Group)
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

function Read-Phase8LeafStringArchive {
 param([string]$Directory,[string]$Repository)
 $p=Assert-Phase8LeafStringInventory $Directory $Repository;$sources=@{};$builds=@{};$gitBytes=@{};$ancestry=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($p.runtimes.baseline-cne 'ca87b2e13c956f327f7ac1007f2785cba0e013e1'-or $p.runtimes.candidate-cne 'ae0dec41af563d0ff3741df01c3b10d44f17100b'-or $p.candidate_accepted-isnot [bool]){throw 'Consumer runtime/decision differs'}
 foreach($path in @((Join-Path $Directory native-tools.json),(Join-Path $Repository docs/performance/2026-12-07-stack-cpu/native-tools.json))){if((Get-FileHash -LiteralPath $path).Hash-cne 'BFA331F7D6A8B4D9795096009CE9EA849318D9F06FCA73CE75571717C59E6954'){throw 'Build/drop native tool authority differs'}}
 $modelBytes=Read-Phase8GitBytes $Repository @('show',($p.runtimes.baseline+':docs/phase-08-owned-storage-design.csv')) 'Owned storage model source unavailable'
 if((Get-FileHash -LiteralPath (Join-Path $Directory storage-model.csv)).Hash-cnotin @(Get-Phase8IdentityHashes $modelBytes)){throw 'Owned storage model source bytes differ'}
 $model=@(Import-Csv -LiteralPath (Join-Path $Directory storage-model.csv))
 if($model.Count-ne 9-or (Compare-Object -CaseSensitive @($model.fixture|Sort-Object) @(Get-Phase8OwnedPayloadFixtures|Sort-Object))){throw 'Owned storage model fixture coverage differs'}
 foreach($row in $model){foreach($field in 'nodes','current_node_bytes','boxed_node_bytes','backing_slots','used_slots','added_shrink_requests','projected_backing_bytes_saved'){$null=ConvertTo-Phase8EditCostNumber ([string]$row.$field)};if([decimal]$row.used_slots-ne [decimal]$row.nodes-1-or [decimal]$row.backing_slots-lt [decimal]$row.used_slots-or [decimal]$row.projected_backing_bytes_saved-ne [decimal]$row.backing_slots*[decimal]$row.current_node_bytes-[decimal]$row.used_slots*[decimal]$row.boxed_node_bytes){throw 'Owned storage model backing arithmetic differs'}}
 foreach($group in 'cpu','controls','diagnostics','requests','leaf-cpu','native'){Assert-Phase8StackTable @(Get-Phase8LeafStringSchedule $group) (Join-Path $Directory ($group+'-prospective.csv'))}
 $expected=@('diagnosis/baseline/native-control','diagnosis/baseline/native','diagnosis/baseline/child-requests','diagnosis/baseline/leaf-cpu');foreach($v in 'baseline','candidate'){foreach($k in 'cpu','native','child-requests','leaf-cpu','parse-allocation','constructor-growth'){$expected+=@("comparison/$v/$k")}}
 if($p.builds.Count-ne 16-or (Compare-Object -CaseSensitive @($p.builds.id|Sort-Object) @($expected|Sort-Object))){throw 'Assembly build coverage differs'}
 $lock=(Get-FileHash -LiteralPath (Join-Path $Directory Cargo.lock.snapshot)).Hash
 if($lock-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Consumer lock differs'}
 foreach($entry in $p.builds){
  $b=Get-Content -LiteralPath (Join-Path $Directory $entry.manifest) -Raw|ConvertFrom-Json -AsHashtable;Assert-Phase8StackFreshBuild $b
  $commit=Get-Phase8LeafStringRuntime $entry.variant $entry.kind $p.runtimes.baseline $p.runtimes.candidate
  if(-not $sources.ContainsKey($commit)){$sources[$commit]=Get-Phase8StackRuntimePins $Repository $commit};$pins=$sources[$commit]
  if($b.variant-cne $entry.variant-or $b.kind-cne $entry.kind-or $b.runtime_commit-cne $commit-or $b.controller_commit-cne $entry.controller_commit-or $b.lock_sha256-cne $lock-or $b.features-cne (@(Get-Phase8LeafStringFeatures $entry.kind)-join ',')-or $b.debug-ne [int]($entry.kind-cin @('native','native-control'))-or $b.overlay_sha256.Count-or $b.binary_sha256-cnotmatch '\A[A-F0-9]{64}\z'){throw 'Assembly build identity differs'}
  Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $b.controller_commit $commit
  if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Consumer source membership differs'};foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Consumer source bytes differ'}}
  $null=Get-Phase8LeafStringArtifact ([IO.File]::ReadAllLines((Join-Path $Directory $entry.artifact))) $entry.kind $b;$builds[$entry.id]=$b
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
  $schedule=@(Get-Phase8LeafStringSchedule $cohort.group);Assert-Phase8StackTable $schedule (Join-Path $Directory ($cohort.directory+'/schedule.csv'))
  $catalog=@(Import-Csv (Join-Path $Directory ($cohort.directory+'/catalog.csv')));$attempts=@($p.attempts|Where-Object cohort -CEQ $cohort.id)
  foreach($o in @(Resolve-Phase8LeafStringCohort $cohort.group $cohort.state $catalog $attempts)){
   $processed++;$a=$o.attempt;$s=$o.schedule;$cat=$o.catalog;$included=$o.interpreted
   $leaf=if($a.status-ceq 'rejected'){if($cat.rejection_directory-cnotmatch '\Aprelaunch-[1-9][0-9]*-[a-f0-9]{32}\z'){throw 'Consumer rejection directory differs'};$cat.rejection_directory}else{$s.directory};if($a.group-cne $cohort.group-or $a.directory-cne ($cohort.directory+'/'+$leaf)-or $cat.error-cne $a.error){throw 'Consumer attempt/catalog differs'}
   $d=Join-Path $Directory $a.directory
   $h=[pscustomobject]@{group=$a.group;cohort=$cohort.id;sequence=[int]$s.sequence;status=$a.status;included=[bool]$included;started_utc=$cat.started_utc;pid=0;start=0;end=0;sampler_pid=0;sampler_start=0;sampler_end=0;sampler_exit_available=$false};$history+=@($h)
   if($a.status-ceq 'rejected'){
    $rejected=Get-Content (Join-Path $d prelaunch.json) -Raw|ConvertFrom-Json -AsHashtable
    Assert-Phase8ConsumerRejection $rejected $s $a.controller_commit $a.error $d
    if($rejected.source_commit-cne (Get-Phase8LeafStringRuntime $s.variant $s.kind $p.runtimes.baseline $p.runtimes.candidate)){throw 'Consumer rejected source differs'}
    Register-Phase8GrowthCopyAttemptIdentity $rejected.run_id 0 0 $true $ids $lives
    $null=Read-Phase8GitBytes $Repository @('merge-base','--is-ancestor',$rejected.source_commit,$rejected.controller_commit) 'Consumer rejected controller ancestry differs'
    continue
   }
   $c=Get-Content (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$process=Get-Content (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable;$b=$builds[$a.build]
   $h.pid=$c.pid;$h.start=$process.process_creation_100ns;$h.end=if($null-eq $process.process_exit_100ns){0}else{$process.process_exit_100ns}
   if($s.kind-cin @('native','native-control')){$sampler=Get-Content (Join-Path $d sampler.json) -Raw|ConvertFrom-Json -AsHashtable;$lifetime=Get-Phase8LeafStringSamplerLifetime $sampler $process;foreach($field in $lifetime.PSObject.Properties.Name){$h.$field=$lifetime.$field}}
   Register-Phase8GrowthCopyAttemptIdentity ([string]$c.run_id) ([long]$c.pid) ([long]$process.process_creation_100ns) ($a.status-ceq 'failed') $ids $lives
   if($c.variant-cne $s.variant-or $c.fixture-cne $s.fixture-or $c.route-cne $s.route-or $c.kind-cne $s.kind-or $c.iterations-ne $s.iterations-or $c.source_commit-cne $b.runtime_commit-or $c.binary_sha256-cne $b.binary_sha256-or $c.build_controller_commit-cne $b.controller_commit-or $c.controller_commit-cne $a.controller_commit){throw 'Consumer capture/build/work differs'}
   Assert-Phase8LeafStringCaptureMode $c
   if($ancestry.Add($b.runtime_commit+'/'+$b.controller_commit+'/'+$c.controller_commit)){Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $c.controller_commit $b.runtime_commit}
   $profile=if($s.kind-cin @('native','native-control')){'scripts/profile-phase8-leaf-string-native.ps1'}else{'scripts/profile-phase8-leaf-string.ps1'}
   $expectedTools=@($profile,'scripts/phase8-leaf-string.ps1','scripts/phase8-build-drop.ps1','scripts/phase8-consumer.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-growth-copy.ps1')
   $operationKey='scripts/phase8-child-payload-operations.csv'
   $listing=Read-Phase8GitBytes $Repository @('ls-tree','--name-only',$c.controller_commit,'--',$operationKey) 'Assembly original operation authority availability differs'
   if([Text.Encoding]::UTF8.GetString($listing).Trim()-ceq $operationKey){$expectedTools+=@($operationKey)};$expectedTools+=@('scripts/phase8-leaf-string-shapes.csv')
   if((Compare-Object -CaseSensitive @($c.tool_sha256.Keys|Sort-Object) @($expectedTools|Sort-Object))){throw 'Consumer collector membership differs'}
   foreach($key in $expectedTools){$identity=$c.controller_commit+':'+$key;if(-not $gitBytes.ContainsKey($identity)){$gitBytes[$identity]=Read-Phase8GitBytes $Repository @('show',$identity) 'Consumer collector unavailable'};if($c.tool_sha256[$key]-cnotin @(Get-Phase8IdentityHashes $gitBytes[$identity])){throw 'Consumer original collector differs'}}
   $verification=if(Test-Path (Join-Path $d verification.json)){Get-Content (Join-Path $d verification.json) -Raw|ConvertFrom-Json}else{$null}
   if([decimal]$process.process_creation_100ns-gt 0-and [decimal]$process.process_exit_100ns-gt 0){$timelines+=@([pscustomobject]@{group=$a.group;start=$process.process_creation_100ns;end=$process.process_exit_100ns})}
   if($a.status-ceq 'failed'){
    $errorText=$a.error;if($null-eq $verification){$errorText=$errorText.Replace('Assembly native failed attempt retained: ','Second-pass failed attempt retained: ').Replace('Assembly failed attempt retained: ','Second-pass failed attempt retained: ')}
    Assert-Phase8LeafStringFailedVerification $d $c $process $verification $errorText;continue
   }
   if($a.status-cne 'completed'-or $verification.valid-isnot [bool]-or -not $verification.valid-or $verification.run_id-cne $c.run_id){throw 'Consumer verification differs'}
   $validation=Read-Phase8LeafStringValidation $d $c $process;$r=$validation.result;$key=$a.group+'/'+$s.directory
   Assert-Phase8StackVerdict $r (Join-Path $d result.json)
   if($s.kind-cin @('native','native-control')){
    $entry=@($p.builds|Where-Object id -CEQ $a.build)[0];$identity=Get-Content (Join-Path $Directory $entry.debug_identity) -Raw|ConvertFrom-Json
    if($c.pdb_sha256-cne $b.pdb_sha256-or $c.pdb_identity-cne $identity.identity){throw 'Native build/drop PDB differs'}
    $n=$validation.native
    Assert-Phase8StackTable @($n.rows) (Join-Path $d stacks.csv)
    Assert-Phase8StackVerdict ($n|Select-Object * -ExcludeProperty rows,result) (Join-Path $d samples.json)
    $n|Add-Member group $a.group;$n|Add-Member kind $s.kind;$n|Add-Member sequence $s.sequence;if($included){$native+=@($n)}
   }
   if($included){if($results.ContainsKey($key)-or [int]$s.sequence-ne [int]$lastSequence[$a.group]+1){throw 'Consumer duplicate/reordered interpreted occurrence'};$lastSequence[$a.group]=[int]$s.sequence;$results[$key]=$r
    $observations+=@([pscustomobject][ordered]@{group=$a.group;sequence=$s.sequence;fixture=$s.fixture;route=$s.route;cycle=$s.cycle;variant=$s.variant;iterations=$s.iterations;user_ns=$r.user_ns;kernel_ns=$r.kernel_ns;process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;collector_elapsed_ns=$r.collector_elapsed_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;syntax_digest=$r.syntax_digest})
   }
  }
 }
 if($processed-ne $p.attempts.Count){throw 'Consumer orphan attempt'}
 Assert-Phase8LeafStringAttemptHistory $history
 Assert-Phase8LeafStringChronology $timelines
 foreach($group in 'diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu','cpu','controls','diagnostics','requests','leaf-cpu','native'){if([int]$lastSequence[$group]-ne @(Get-Phase8LeafStringSchedule $group).Count){throw 'Consumer final group coverage differs'}}
 $cpu=@{};foreach($s in Get-Phase8LeafStringSchedule cpu){$cpu[$s.directory]=$results['cpu/'+$s.directory]}
 $cv=Get-Phase8SecondpassCpuComparison @(Get-Phase8LeafStringSchedule cpu) $cpu
 $nativeResults=@{};foreach($s in Get-Phase8LeafStringSchedule native){$n=@($native|Where-Object {$_.group-ceq 'native'-and $_.fixture-ceq $s.fixture-and $_.route-ceq $s.route-and $_.variant-ceq $s.variant})[0];$nativeResults[$s.directory]=Merge-Phase8LeafStringNative $n}
 $nv=@(Get-Phase8LeafStringNativeComparison @(Get-Phase8LeafStringSchedule native) $nativeResults)
 $calibration=@();foreach($f in 'mixed-1mb','mixed-10mb','metadata-dense'){$a=@($native|Where-Object {$_.group-ceq 'diagnosis-native'-and $_.fixture-ceq $f-and $_.kind-ceq 'native-control'})[0];$b=@($native|Where-Object {$_.group-ceq 'diagnosis-native'-and $_.fixture-ceq $f-and $_.kind-ceq 'native'})[0];$calibration+=@(New-Phase8LeafStringNativeDeltas label_calibration (Merge-Phase8LeafStringNative $a) (Merge-Phase8LeafStringNative $b))}
 $requestResults=@{};foreach($s in Get-Phase8LeafStringSchedule requests){$requestResults[$s.directory]=$results['requests/'+$s.directory]};$rq=@(Get-Phase8LeafStringRequestComparison @(Get-Phase8LeafStringSchedule requests) $requestResults)
 $resources=@(Get-Phase8LeafStringSchedule diagnostics|ForEach-Object {$results['diagnostics/'+$_.directory]});$rv=Get-Phase8GrowthCopyResourceComparison $resources
 $directResults=@{};foreach($s in Get-Phase8LeafStringSchedule leaf-cpu){$directResults[$s.directory]=$results['leaf-cpu/'+$s.directory]}
 $dv=@(Get-Phase8LeafStringCpuComparison @(Get-Phase8LeafStringSchedule leaf-cpu) $directResults)
 $deltas=@($cv.deltas)+@($nv)+@($calibration)+@($rq)+@($rv.deltas)+@($dv)
 Assert-Phase8ConsumerEventProofs @($results.Values|Where-Object {$_.event_proof})
 foreach($f in Get-Phase8OwnedPayloadFixtures){
  $proofs=@($observations|Where-Object fixture -CEQ $f|Select-Object -ExpandProperty syntax_digest -Unique);if($proofs.Count-ne 1){throw 'Consumer cross-route/variant syntax proof differs'}
 }
 foreach($f in @(Get-Phase8LeafStringSchedule controls|Select-Object -ExpandProperty fixture -Unique)){
  $pair=@(Get-Phase8LeafStringSchedule controls|Where-Object fixture -CEQ $f);$a=$results['controls/'+$pair[0].directory];$b=$results['controls/'+$pair[1].directory]
  foreach($metric in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$deltas+=@(New-Phase8SecondpassDelta controls $f parse 0 $metric ([decimal]$a.$metric) ([decimal]$b.$metric))}
 }
 $deltas=@(ConvertTo-Phase8GrowthCopyDeltas $deltas)
 $accepted=$cv.accepted-and $rv.accepted
 if($accepted-ne $p.candidate_accepted){throw 'Consumer pinned verdict differs'}
 $nativeRows=@($native|ForEach-Object {$_|Select-Object group,sequence,variant,kind,fixture,route,samples,duration_seconds,total_seconds,tagged_seconds,other_seconds,growth_seconds,heap_seconds,copy_seconds,unresolved_seconds})
 $buckets=@(foreach($n in $native){[pscustomobject][ordered]@{group=$n.group;sequence=$n.sequence;variant=$n.variant;kind=$n.kind;fixture=$n.fixture;route=$n.route;child_vec_allocate=$n.buckets.child_vec_allocate;child_vec_transfer=$n.buckets.child_vec_transfer;child_finish_other=$n.buckets.child_finish_other;child_push=$n.buckets.child_push;leaf_string_borrowed=$n.buckets.leaf_string_borrowed;leaf_string_inlined=$n.buckets.leaf_string_inlined;leaf_string_boxed=$n.buckets.leaf_string_boxed;leaf_string_other=$n.buckets.leaf_string_other;leaf_metadata=$n.buckets.leaf_metadata;metadata_other=$n.buckets.metadata_other;leaf_other=$n.buckets.leaf_other;other=$n.buckets.other}})
 $requestRows=@(foreach($g in 'diagnosis-requests','requests'){foreach($s in Get-Phase8LeafStringSchedule $g){$r=$results[$g+'/'+$s.directory];foreach($m in $r.metrics){[pscustomobject][ordered]@{group=$g;sequence=$s.sequence;variant=$s.variant;fixture=$s.fixture;scope=$m.scope;operations=$m.operations;requests=$m.allocations+$m.reallocations;allocations=$m.allocations;deallocations=$m.deallocations;reallocations=$m.reallocations;bytes_allocated=$m.bytes_allocated;bytes_deallocated=$m.bytes_deallocated;bytes_reallocated=$m.bytes_reallocated}}}})
 $leafRows=@(foreach($g in 'diagnosis-leaf-cpu','leaf-cpu'){foreach($s in Get-Phase8LeafStringSchedule $g){$r=$results[$g+'/'+$s.directory];[pscustomobject][ordered]@{group=$g;sequence=$s.sequence;fixture=$s.fixture;route=$s.route;cycle=$s.cycle;variant=$s.variant;batch_size=$r.batch_size;leaf_count=$r.leaf_count;source_borrowed=$r.source_borrowed;source_inlined=$r.source_inlined;source_boxed=$r.source_boxed;source_leaf_bytes=$r.source_leaf_bytes;user_ns=$r.user_ns;kernel_ns=$r.kernel_ns;process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;collector_elapsed_ns=$r.collector_elapsed_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;process_ns_per_leaf=$r.process_ns_per_leaf;work_wall_ns_per_leaf=$r.work_wall_ns_per_leaf;syntax_digest=$r.syntax_digest;leaf_digest=$r.leaf_digest}}})
 $leafSummary=@(foreach($fixture in 'mixed-1mb','mixed-10mb','metadata-dense'){foreach($route in 'string','metadata'){$pairs=@($dv|Where-Object {$_.fixture-ceq $fixture-and $_.route-ceq $route-and $_.metric-ceq 'process_ns'});$known=@($pairs|Where-Object {$null-ne $_.percent});$percent=if($known.Count-eq 3){@($known.percent|Sort-Object)[1]}else{$null};[pscustomobject][ordered]@{fixture=$fixture;route=$route;paired_cycles=$pairs.Count;median_paired_cpu_change_percent=$percent;favorable_cycles=@($pairs|Where-Object delta -LT 0).Count;claim='Isolated operation kernel, diagnostic only'}}})
 $hot=@(foreach($n in $native){foreach($h in @(Get-Phase8StackHotRows @($n))){$h|Add-Member group $n.group;$h|Add-Member kind $n.kind;$h|Add-Member sequence $n.sequence -PassThru}})
 [pscustomobject]@{observations=$observations;diagnosis=@($observations|Where-Object group -CIn @('diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu'));requests=$requestRows;leaf_cpu=$leafRows;leaf_summary=$leafSummary;native=$nativeRows;hot=$hot;buckets=$buckets;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0);verdict=[pscustomobject][ordered]@{schema=1;attempts=$p.attempts.Count;valid=$observations.Count;native_profiles=$native.Count;request_profiles=@($observations|Where-Object route -CEQ assembly).Count;leaf_cpu_profiles=$leafRows.Count;candidate_accepted=$accepted;cpu_gates=$cv.gates;resource_accepted=$rv.accepted;resource_reasons=$rv.reasons;native_weights='Nearest project ancestor partitions QPC residence; diagnostic only; no subtraction';baseline=$p.runtimes.baseline;candidate=$p.runtimes.candidate}}
}
function Export-Phase8LeafStringEvidence {param($Result,[string]$Directory)
 foreach($name in 'observations','diagnosis','requests','deltas','increases'){@($Result.$name)|Export-Csv (Join-Path $Directory ($name+'.csv')) -NoTypeInformation}
 @($Result.native)|Export-Csv (Join-Path $Directory native.csv) -NoTypeInformation;@($Result.hot)|Export-Csv (Join-Path $Directory native-hot.csv) -NoTypeInformation
 @($Result.buckets)|Export-Csv (Join-Path $Directory native-buckets.csv) -NoTypeInformation
 @($Result.leaf_cpu)|Export-Csv (Join-Path $Directory leaf-cpu.csv) -NoTypeInformation;@($Result.leaf_summary)|Export-Csv (Join-Path $Directory leaf-summary.csv) -NoTypeInformation
 $Result.verdict|ConvertTo-Json -Depth 8|Set-Content (Join-Path $Directory verdict.json)
}
function Test-Phase8LeafStringPublication {param([string]$Directory,[string]$Repository)
 $r=Read-Phase8LeafStringArchive $Directory $Repository
 Invoke-Phase8DiagnosticScratch $Repository (Join-Path $Repository target/phase-08-leaf-string/replay) {param($scratch)
  Export-Phase8LeafStringEvidence $r $scratch
  foreach($name in 'observations','diagnosis','requests','deltas','increases'){Assert-Phase8StackTable @($r.$name) (Join-Path $Directory ($name+'.csv'))}
  Assert-Phase8StackTable @($r.native) (Join-Path $Directory native.csv);Assert-Phase8StackTable @($r.hot) (Join-Path $Directory native-hot.csv)
  Assert-Phase8StackTable @($r.buckets) (Join-Path $Directory native-buckets.csv)
  Assert-Phase8StackTable @($r.leaf_cpu) (Join-Path $Directory leaf-cpu.csv);Assert-Phase8StackTable @($r.leaf_summary) (Join-Path $Directory leaf-summary.csv)
  Assert-Phase8StackVerdict $r.verdict (Join-Path $Directory verdict.json)
 }
 "Leaf String audit:$($r.verdict.attempts) attempts/$($r.verdict.valid) valid/$($r.verdict.native_profiles) native profiles; accepted=$($r.verdict.candidate_accepted); all $($r.increases.Count) positive deltas retained"
}
