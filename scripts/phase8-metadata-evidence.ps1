#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-metadata-comparison.ps1)
function Get-Phase8MetadataDerived {@('README.md','audit-evidence.ps1','raw.manifest.json','observations.csv','history.csv','requests.csv','cpu-gates.csv','deltas.csv','increases.csv','verdict.json')}
function Get-Phase8MetadataStartedUtc {param([string]$Text)
 # ConvertFrom-Json on newer PowerShell auto-converts ISO strings to DateTime.
 # JsonDocument preserves the original spelling and also works on PowerShell7.3.
 $doc=[Text.Json.JsonDocument]::Parse($Text)
 try{
  $rows=@($doc.RootElement.EnumerateObject()|Where-Object Name -CEQ started_utc)
  if($rows.Count-ne1-or $rows[0].Value.ValueKind-ne[Text.Json.JsonValueKind]::String){throw 'Metadata original UTC member/type differs'}
  $text=$rows[0].Value.GetString();$stamp=[DateTimeOffset]::MinValue
  if(-not[DateTimeOffset]::TryParseExact($text,'o',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$stamp)-or $stamp.Offset-ne[TimeSpan]::Zero){throw 'Metadata original UTC format/offset differs'}
  $text
 }finally{$doc.Dispose()}
}
function Assert-Phase8MetadataHistory {param([object[]]$Rows)
 $groups=@(Get-Phase8MetadataGroups);$rank=-1;$lastCatalog=0L;$lastExit=0D;$accepted=@{};$next=@{};$cohorts=@{};$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lives=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($r in $Rows){
  $index=[Array]::IndexOf($groups,[string]$r.group)
  if($index-lt0-or $index-lt$rank-or -not$r.cohort){throw 'Metadata history phase/cohort differs'};$rank=$index
  if($cohorts[$r.group]-cne$r.cohort){if(-not$seen.Add($r.group+'/'+$r.cohort)){throw 'Metadata resumed old cohort'};$cohorts[$r.group]=$r.cohort;$next[$r.group]=[int]$accepted[$r.group]+1}
  if($r.sequence-ne$next[$r.group]-or $r.status-cnotin@('completed','failed','rejected')-or $r.included-isnot[bool]-or ($r.included-and $r.status-cne'completed')){throw 'Metadata pending sequence/outcome differs'}
  if($r.status-ceq'completed'){$next[$r.group]++};if($r.included){if($r.sequence-ne[int]$accepted[$r.group]+1){throw 'Metadata interpreted sequence differs'};$accepted[$r.group]=[int]$r.sequence}
  $stamp=[DateTimeOffset]::MinValue
  if(-not[DateTimeOffset]::TryParseExact([string]$r.started_utc,'o',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$stamp)-or $stamp.Offset-ne[TimeSpan]::Zero-or $stamp.UtcTicks-le$lastCatalog){throw 'Metadata history timestamp differs'};$lastCatalog=$stamp.UtcTicks
  $catalog=[decimal]$stamp.UtcDateTime.ToFileTimeUtc();$start=ConvertTo-Phase8EditCostNumber ([string]$r.start);$end=ConvertTo-Phase8EditCostNumber ([string]$r.end);$id=ConvertTo-Phase8EditCostNumber ([string]$r.pid)
  if($catalog-lt$lastExit){throw 'Metadata attempt admitted before prior exit'}
  Register-Phase8GrowthCopyAttemptIdentity $r.run_id ([long]$id) ([long]$start) ($r.status-cne'completed') $ids $lives
  if($id-eq0){if($r.status-ceq'completed'-or $start-ne0-or $end-ne0){throw 'Metadata unlaunched lifetime invented'}}else{
   if($r.status-ceq'rejected'-or $start-le0-or $end-le$start-or $start-lt$catalog-or $start-lt$lastExit){throw 'Metadata launched lifetime incomplete/overlapping'};$lastExit=$end
  }
 }
}
function Assert-Phase8MetadataInventory {param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository);$comparison=Get-Phase8DiagnosticScratchComparison
 if(-not$root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Metadata archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne$a;$a=$a.Parent){if($a.Attributes-band[IO.FileAttributes]::ReparsePoint){throw 'Metadata linked ancestor'};if([string]::Equals($a.FullName,$repo,$comparison)){$matched=$true;break}}
 if(-not$matched){throw 'Metadata archive ancestry differs'}
 $policy=Join-Path $PSScriptRoot phase8-metadata-inventory.json
 if((Get-FileHash -LiteralPath $policy).Hash-cne '30C54747E25A7C078EAD88A61926E9517CD0468B5086108EC0B3D961DA8635BA'){throw 'Metadata fixed policy differs'}
 $p=Get-Content -LiteralPath $policy -Raw|ConvertFrom-Json -AsHashtable;$m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $root raw.manifest.json)))
 $queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue($root);$files=@();$hashes=@{};$derived=@(Get-Phase8MetadataDerived)
 while($queue.Count){foreach($f in Get-ChildItem -LiteralPath $queue.Dequeue() -Force){if($f.Attributes-band[IO.FileAttributes]::ReparsePoint){throw 'Metadata linked child'};if($f.PSIsContainer){$queue.Enqueue($f.FullName)}else{$key=[IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/');if($key-cnotin$derived){$files+=@($key);$hashes[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}}}}
 Assert-Phase8SecondpassFileIdentity $files $m $p $hashes
 foreach($key in $p.current_tools.Keys){if($p.current_tools[$key]-cnotin@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))){throw 'Metadata current verifier identity differs'}}
 $p
}
function Assert-Phase8MetadataBuildCertificate {param($Build,$Entry,[string[]]$Artifact,[string]$Repository,$Policy,[hashtable]$Sources,[hashtable]$GitBytes)
 $b=$Build;$e=$Entry;$p=$Policy;Assert-Phase8StackFreshBuild $b
 $runtime=Get-Phase8MetadataRuntime $e.variant $e.kind $p.runtimes.baseline $p.runtimes.candidate
 if($b.schema-ne2-or $b.variant-cne$e.variant-or $b.kind-cne$e.kind-or $b.runtime_commit-cne$runtime-or $b.controller_commit-cne$e.controller_commit-or $b.lock_sha256-cne'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $b.features-cne(@(Get-Phase8MetadataFeatures $e.kind)-join',')-or $b.debug-ne0-or $b.overlay_sha256.Count-or $b.binary_sha256-cnotmatch'\A[A-F0-9]{64}\z'){throw 'Metadata original build identity differs'}
 Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $b.controller_commit $runtime
 $key=$b.controller_commit+':scripts/build-phase8-metadata-cpu.ps1'
 if(-not$GitBytes.ContainsKey($key)){$GitBytes[$key]=Read-Phase8GitBytes $Repository @('show',$key) 'Metadata original builder unavailable'}
 Assert-Phase8Identity $b.builder_sha256 $GitBytes[$key] 'Metadata original builder bytes differ'
 if(-not$Sources.ContainsKey($runtime)){$Sources[$runtime]=Get-Phase8StackRuntimePins $Repository $runtime};$pins=$Sources[$runtime]
 if(Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object)){throw 'Metadata original runtime membership differs'}
 foreach($key in $pins.Keys){if($pins[$key]-cne$b.source_sha256[$key]){throw 'Metadata original runtime bytes differ'}}
 $null=Get-Phase8MetadataArtifact $Artifact $e.kind $b
}
function Assert-Phase8MetadataOriginalTools {param($Capture,[string]$Repository,[hashtable]$Cache)
 $commit=$Capture.controller_commit;$membership=$commit+':metadata-tool-membership'
 if(-not$Cache.ContainsKey($membership)){$Cache[$membership]=@(Get-Phase8MetadataTools $Repository $commit)}
 if(Compare-Object -CaseSensitive @($Cache[$membership]|Sort-Object) @($Capture.tool_sha256.Keys|Sort-Object)){throw 'Metadata original collector membership differs'}
 foreach($key in $Cache[$membership]){
  $id=$commit+':'+$key;if(-not$Cache.ContainsKey($id)){$Cache[$id]=Read-Phase8GitBytes $Repository @('show',$id) 'Metadata original collector unavailable'}
  Assert-Phase8Identity $Capture.tool_sha256[$key] $Cache[$id] 'Metadata original collector bytes differ'
 }
}
function Assert-Phase8MetadataOriginalValidationFailure {param([string]$Directory,[string]$Repository,[string]$ErrorText)
 $c=Get-Content -LiteralPath (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
 $v=Get-Content -LiteralPath (Join-Path $Directory verification.json) -Raw|ConvertFrom-Json -AsHashtable
 if($c.controller_commit-cne'3c7f2b127477cb923cb414db1c2a2b57f046e7a7'-or $c.run_id-cne'9b511d041ae441459008751e69476a59'-or $ErrorText-cne'Metadata successful workload has stderr'-or $v.valid-isnot[bool]-or $v.valid-or $v.run_id-cne$c.run_id-or $v.error-cne$ErrorText-or $v.failure_identity-cne(Get-Phase8MetadataFailureIdentity $ErrorText $Directory)-or(Test-Path -LiteralPath (Join-Path $Directory result.json))){throw 'Metadata original validation failure certificate differs'}
 $bytes=Read-Phase8GitBytes $Repository @('show',($c.controller_commit+':scripts/phase8-metadata-protocol.ps1')) 'Metadata original failed verifier unavailable'
 $ast=[Management.Automation.Language.Parser]::ParseInput([Text.Encoding]::UTF8.GetString($bytes),[ref]$null,[ref]$null)
 $fn=$ast.Find({param($n)$n-is[Management.Automation.Language.FunctionDefinitionAst]-and $n.Name-ceq'Read-Phase8MetadataWorkload'},$false)
 if($null-eq$fn){throw 'Metadata original failed verifier function unavailable'}
 # A child scope shadows only this function; the current reader stays installed.
 $observed=& {param($body,$d)
  . ([scriptblock]::Create($body))
  try{$null=Read-Phase8MetadataWorkload $d;throw 'Original failure unexpectedly passed'}catch{$_.Exception.Message}
 } $fn.Extent.Text $Directory
 if($observed-cne$ErrorText){throw 'Metadata original failure cannot be reproduced'}
 $r=Read-Phase8MetadataWorkload $Directory
 if($r.fixture-cne'mixed-1mb'-or $r.route-cne'parse'-or $r.iterations-ne16){throw 'Metadata original repaired ordinary proof differs'}
}
function Read-Phase8MetadataArchive {param([string]$Directory,[string]$Repository)
 $p=Assert-Phase8MetadataInventory $Directory $Repository;$sources=@{};$builds=@{};$gitBytes=@{}
 if($p.runtimes.baseline-cne'3c7f2b127477cb923cb414db1c2a2b57f046e7a7'-or $p.runtimes.candidate-cnotmatch'\A[a-f0-9]{40}\z'-or $p.candidate_accepted-isnot[bool]){throw 'Metadata runtime/decision differs'}
 if((Get-FileHash -LiteralPath (Join-Path $Directory Cargo.lock.snapshot)).Hash-cne'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Metadata archived lock differs'}
 $prospective='e726381e0c993607481d087abb9763560ebf33e2'
 $null=Read-Phase8GitBytes $Repository @('merge-base','--is-ancestor',$p.runtimes.baseline,$prospective) 'Metadata prospective precedes baseline'
 $null=Read-Phase8GitBytes $Repository @('merge-base','--is-ancestor',$prospective,$p.runtimes.candidate) 'Metadata candidate precedes hypothesis'
 foreach($group in Get-Phase8MetadataGroups){
  $name=$group+'-prospective.csv';Assert-Phase8StackTable @(Get-Phase8MetadataSchedule $group) (Join-Path $Directory $name)
  Assert-Phase8Identity (Get-FileHash -LiteralPath (Join-Path $Directory $name)).Hash (Read-Phase8GitBytes $Repository @('show',($prospective+':docs/performance/2026-12-14-metadata-cpu/'+$name)) 'Metadata prospective unavailable') 'Metadata prospective original Git bytes differ'
 }
 $expectedBuilds=@('diagnosis/baseline/cpu','diagnosis/baseline/metadata-cpu','diagnosis/baseline/metadata-requests')
 foreach($variant in 'baseline','candidate'){foreach($kind in Get-Phase8MetadataKinds){$expectedBuilds+=@("comparison/$variant/$kind")}}
 if($p.builds.Count-ne13-or (Compare-Object -CaseSensitive @($expectedBuilds|Sort-Object) @($p.builds.id|Sort-Object))){throw 'Metadata13 original build coverage differs'}
 foreach($e in $p.builds){
  if($builds.ContainsKey($e.id)){throw 'Metadata duplicate build'}
  $b=Get-Content -LiteralPath (Join-Path $Directory $e.manifest) -Raw|ConvertFrom-Json -AsHashtable
  Assert-Phase8MetadataBuildCertificate $b $e ([IO.File]::ReadAllLines((Join-Path $Directory $e.artifact))) $Repository $p $sources $gitBytes;$builds[$e.id]=$b
 }
 Assert-Phase8MetadataBuildPair @($p.builds|Where-Object phase -CEQ comparison|ForEach-Object {$builds[$_.id]})
 foreach($field in 'compiler_sha256','cargo_sha256'){if(@($builds.Values|ForEach-Object {$_.recipe.$field}|Sort-Object -Unique).Count-ne1){throw 'Metadata compiler/Cargo identity changed'}}
 $results=@{};$history=@();$observations=@();$requests=@();$last=@{};$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($entry in $p.cohorts){
  if(-not$seen.Add($entry.id)){throw 'Metadata duplicate cohort'};$group=$entry.group;$schedule=@(Get-Phase8MetadataSchedule $group)
  $base=Join-Path $Directory $entry.directory;Assert-Phase8StackTable $schedule (Join-Path $base prospective.csv)
  $cohort=Get-Content -LiteralPath (Join-Path $base cohort.json) -Raw|ConvertFrom-Json -AsHashtable
  $first=$cohort.start_sequence
  if($cohort.schema-ne1-or $cohort.group-cne$group-or $cohort.state-cnotin@('complete','failed')-or $cohort.state-cne$entry.state-or ($first-isnot[int]-and $first-isnot[long])-or $first-lt1-or $first-gt$schedule.Count-or -not$cohort.attempts.Count-or $cohort.diagnostic_baseline-cne$p.runtimes.baseline-or ($group-cnotlike'diagnosis-*'-and $cohort.candidate_commit-cne$p.runtimes.candidate)){throw 'Metadata cohort identity/suffix differs'}
  for($i=0;$i-lt$cohort.attempts.Count;$i++){
   $cat=$cohort.attempts[$i];$sequence=$first+$i;if($sequence-gt$schedule.Count){throw 'Metadata cohort exceeds schedule'};$s=$schedule[$sequence-1]
   if($cat.sequence-ne$s.sequence-or $cat.directory-cne$s.directory-or $cat.status-cnotin@('valid','failed','rejected')-or $cat.included-isnot[bool]-or $cat.included-ne($cat.status-ceq'valid')-or ($cat.status-ceq'valid'-and $cat.error)){throw 'Metadata catalog work/outcome differs'}
   $failed=$cohort.state-ceq'failed'-and $i-eq$cohort.attempts.Count-1
   if(($failed-and $cat.status-ceq'valid')-or(-not$failed-and $cat.status-cne'valid')){throw 'Metadata cohort state/order differs'}
   $d=Join-Path $base $s.directory
   if($cat.status-ceq'rejected'){throw 'Metadata study has an unregistered prelaunch rejection'}
   $captureText=[IO.File]::ReadAllText((Join-Path $d capture.json));$c=$captureText|ConvertFrom-Json -AsHashtable
   $process=Get-Content -LiteralPath (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable
   $phase=if($group.StartsWith('diagnosis-',[StringComparison]::Ordinal)){'diagnosis'}else{'comparison'};$b=$builds[($phase+'/'+$s.variant+'/'+$s.kind)]
   $runtime=Get-Phase8MetadataRuntime $s.variant $s.kind $p.runtimes.baseline $p.runtimes.candidate
   if($null-eq$b-or $c.controller_commit-cne$cohort.controller_commit-or $c.source_commit-cne$runtime-or $c.binary_sha256-cne$b.binary_sha256-or $c.build_controller_commit-cne$b.controller_commit-or $c.build_manifest_sha256-cne$p.files[('builds/'+$phase+'/'+$s.variant+'/'+$s.kind+'-build.json')]-or $c.source_dirty-isnot[bool]-or $c.source_dirty){throw 'Metadata capture/build/runtime/clean-source differs'}
   foreach($key in 'fixture','route','kind','variant','iterations','warmups'){if([string]$c.$key-cne[string]$s.$key){throw 'Metadata capture scheduled work differs'}}
   Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $c.controller_commit $runtime
   Assert-Phase8MetadataOriginalTools $c $Repository $gitBytes
   $h=[pscustomobject][ordered]@{group=$group;cohort=$entry.id;sequence=$s.sequence;status=$(if($cat.status-ceq'valid'){'completed'}else{$cat.status});included=$cat.included;started_utc=(Get-Phase8MetadataStartedUtc $captureText);run_id=$c.run_id;pid=$c.pid;start=$process.process_creation_100ns;end=$process.process_exit_100ns;error=$cat.error};$history+=@($h)
   if($failed){Assert-Phase8MetadataOriginalValidationFailure $d $Repository $cat.error;continue}
   $v=Get-Content -LiteralPath (Join-Path $d verification.json) -Raw|ConvertFrom-Json -AsHashtable
   if($v.schema-ne1-or $v.valid-isnot[bool]-or -not$v.valid-or $v.run_id-cne$c.run_id){throw 'Metadata successful verification differs'}
   $r=Read-Phase8MetadataWorkload $d;Assert-Phase8StackVerdict $r (Join-Path $d result.json)
   if($s.sequence-ne[int]$last[$group]+1){throw 'Metadata interpreted occurrence differs'};$last[$group]=$s.sequence;$results[$group+'/'+$s.directory]=$r
   if($s.kind-ceq'metadata-requests'){foreach($m in $r.metrics){$copy=$m.PSObject.Copy();foreach($key in 'sequence','fixture','variant'){$copy|Add-Member $key $s.$key};$copy|Add-Member group $group;$requests+=@($copy)}}
   $observations+=@([pscustomobject][ordered]@{group=$group;sequence=$s.sequence;kind=$s.kind;fixture=$s.fixture;route=$s.route;cycle=$s.cycle;variant=$s.variant;iterations=$s.iterations;run_id=$c.run_id;process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;collector_elapsed_ns=$r.collector_elapsed_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;syntax_digest=$r.syntax_digest;operation_count=$r.operation_count;process_ns_per_operation=$r.process_ns_per_operation;work_wall_ns_per_operation=$r.work_wall_ns_per_operation})
  }
  if($cohort.state-ceq'complete'-and $first+$cohort.attempts.Count-1-ne$schedule.Count){throw 'Metadata completed suffix unfinished'}
 }
 Assert-Phase8MetadataHistory $history
 foreach($group in Get-Phase8MetadataGroups){if([int]$last[$group]-ne@(Get-Phase8MetadataSchedule $group).Count){throw 'Metadata final phase coverage differs'}}
 if($results.Count-ne193-or $history.Count-ne194){throw 'Metadata193valid/194attempt coverage differs'}
 Assert-Phase8ConsumerEventProofs @($results.Values|Where-Object event_proof)
 foreach($f in Get-Phase8OwnedPayloadFixtures){if(@($observations|Where-Object fixture -CEQ $f|Select-Object -ExpandProperty syntax_digest -Unique).Count-ne1){throw 'Metadata cross-route default-tree proof differs'}}
 $v=Get-Phase8MetadataComparison $results
 if($v.accepted-ne$p.candidate_accepted){throw 'Metadata fixed verdict differs'}
 [pscustomobject]@{observations=$observations;history=$history;requests=$requests;cpu_gates=$v.cpu_gates;deltas=$v.deltas;increases=$v.increases;verdict=[pscustomobject][ordered]@{schema=1;attempts=$history.Count;valid=$results.Count;diagnoses=29;comparisons=164;retained_failures=1;candidate_accepted=$v.accepted;cpu_accepted=$v.cpu_accepted;resources_accepted=$v.resources_accepted;resource_reasons=$v.resource_reasons;requests_accepted=$v.requests_accepted;whole_editor_speedup_claim=$false;physical_copy_cpu_claim=$false;baseline=$p.runtimes.baseline;candidate=$p.runtimes.candidate}}
}
function Export-Phase8MetadataEvidence {param($Result,[string]$Directory)
 foreach($name in 'observations','history','requests','cpu_gates','deltas','increases'){@($Result.$name)|Export-Csv -LiteralPath (Join-Path $Directory ($name.Replace('_','-')+'.csv')) -NoTypeInformation}
 $Result.verdict|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $Directory verdict.json)
}
function Test-Phase8MetadataPublication {param([string]$Directory,[string]$Repository)
 $r=Read-Phase8MetadataArchive $Directory $Repository
 foreach($name in 'observations','history','requests','cpu_gates','deltas','increases'){Assert-Phase8StackTable @($r.$name) (Join-Path $Directory ($name.Replace('_','-')+'.csv'))}
 Assert-Phase8StackVerdict $r.verdict (Join-Path $Directory verdict.json)
 "Metadata audit:$($r.history.Count) attempts/$($r.observations.Count) valid;accepted=$($r.verdict.candidate_accepted);all $($r.increases.Count) positive deltas retained"
}
