#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-noalloc-comparison.ps1)
. (Join-Path $PSScriptRoot phase8-noalloc-allocation.ps1)
. (Join-Path $PSScriptRoot phase8-leaf-string-evidence.ps1)
function Get-Phase8NoallocGroups { @('diagnosis-requests','diagnosis-cpu','diagnosis-editor','cpu','controls','diagnostics','requests','editor-total','editor-controls','editor-stages') }
function Get-Phase8NoallocDerived { @('README.md','audit-evidence.ps1','raw.manifest.json','observations.csv','history.csv','requests.csv','editor.csv','memory.csv','cpu-gates.csv','native-gates.csv','deltas.csv','increases.csv','verdict.json') }
function Assert-Phase8NoallocHistory {param([object[]]$Rows)
 $groups=@(Get-Phase8NoallocGroups);$rank=-1;$lastCatalog=0L;$lastExit=0D;$accepted=@{};$next=@{};$cohorts=@{};$seenCohorts=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lives=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($r in $Rows){
  $index=[Array]::IndexOf($groups,[string]$r.group)
  if($index-lt 0-or $index-lt $rank){throw 'Noalloc all-attempt phase differs'};$rank=$index
  if(-not $r.cohort){throw 'Noalloc history cohort missing'}
  if($cohorts[$r.group]-cne $r.cohort){if(-not $seenCohorts.Add($r.group+'/'+$r.cohort)){throw 'Noalloc resumed old cohort'};$cohorts[$r.group]=$r.cohort;$next[$r.group]=[int]$accepted[$r.group]+1}
  if($r.sequence-ne $next[$r.group]-or $r.status-cnotin @('completed','failed','rejected')-or $r.included-isnot [bool]-or ($r.included-and $r.status-cne 'completed')){throw 'Noalloc pending sequence/outcome differs'}
  if($r.status-ceq 'completed'){$next[$r.group]++};if($r.included){if($r.sequence-ne [int]$accepted[$r.group]+1){throw 'Noalloc interpreted sequence differs'};$accepted[$r.group]=[int]$r.sequence}
  $stamp=[DateTimeOffset]::MinValue
  if(-not [DateTimeOffset]::TryParseExact([string]$r.started_utc,'o',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$stamp)-or $stamp.Offset-ne [TimeSpan]::Zero-or $stamp.UtcTicks-le $lastCatalog){throw 'Noalloc catalog timestamp differs'};$lastCatalog=$stamp.UtcTicks
  $catalog=[decimal]$stamp.UtcDateTime.ToFileTimeUtc();$start=ConvertTo-Phase8EditCostNumber ([string]$r.start);$end=ConvertTo-Phase8EditCostNumber ([string]$r.end);$id=ConvertTo-Phase8EditCostNumber ([string]$r.pid)
  if($catalog-lt $lastExit){throw 'Noalloc attempt admitted before prior exit'}
  Register-Phase8GrowthCopyAttemptIdentity $r.run_id ([long]$id) ([long]$start) ($r.status-cne 'completed') $ids $lives
  if($id-eq 0){if($r.status-ceq 'completed'-or $start-ne 0-or $end-ne 0){throw 'Noalloc unlaunched lifetime invented'}}else{
   if($r.status-ceq 'rejected'-or $start-le 0-or $end-le $start-or $start-lt $catalog-or $start-lt $lastExit){throw 'Noalloc launched lifetime incomplete/overlapping'};$lastExit=$end
  }
 }
}
function Assert-Phase8NoallocInventory {param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository);$comparison=Get-Phase8DiagnosticScratchComparison
 if(-not $root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Noalloc archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Noalloc linked ancestor'};if([string]::Equals($a.FullName,$repo,$comparison)){$matched=$true;break}}
 if(-not $matched){throw 'Noalloc archive ancestry differs'}
 $policy=Join-Path $PSScriptRoot phase8-noalloc-inventory.json
 if((Get-FileHash -LiteralPath $policy).Hash-cne '8676A91A5602A0431F8B0EF9C66E7CC08D225BC60BABB2945C49CBE8262DCEF2'){throw 'Noalloc fixed policy differs'}
 $p=Get-Content -LiteralPath $policy -Raw|ConvertFrom-Json -AsHashtable
 $m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $root raw.manifest.json)))
 $queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue($root);$files=@();$hashes=@{};$derived=@(Get-Phase8NoallocDerived)
 while($queue.Count){foreach($f in Get-ChildItem -LiteralPath $queue.Dequeue() -Force){if($f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Noalloc linked child'};if($f.PSIsContainer){$queue.Enqueue($f.FullName)}else{$key=[IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/');if($key-cnotin $derived){$files+=@($key);$hashes[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}}}}
 Assert-Phase8SecondpassFileIdentity $files $m $p $hashes
 foreach($key in $p.current_tools.Keys){Assert-Phase8Identity $p.current_tools[$key] ([IO.File]::ReadAllBytes((Join-Path $repo $key))) 'Noalloc current verifier identity differs'}
 $p
}
function Assert-Phase8NoallocBuildCertificate {param($Build,$Entry,[string[]]$Artifact,[string]$Repository,$Policy,[hashtable]$Sources)
 $b=$Build;$e=$Entry;$p=$Policy;Assert-Phase8StackFreshBuild $b
 $runtime=Get-Phase8NoallocRuntime $e.variant $e.kind $p.runtimes.baseline $p.runtimes.candidate
 $features=if($e.kind-ceq 'native-editor'){'native-host-profiling'}else{@(Get-Phase8NoallocFeatures $e.kind)-join ','}
 if($b.variant-cne $e.variant-or $b.kind-cne $e.kind-or $b.runtime_commit-cne $runtime-or $b.controller_commit-cne $e.controller_commit-or $b.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $b.features-cne $features-or $b.debug-ne 0-or $b.overlay_sha256.Count-or $b.binary_sha256-cnotmatch '\A[A-F0-9]{64}\z'){throw 'Noalloc original build identity differs'}
 Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $b.controller_commit $runtime
 if(-not $Sources.ContainsKey($runtime)){$Sources[$runtime]=Get-Phase8StackRuntimePins $Repository $runtime};$pins=$Sources[$runtime]
 if(Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object)){throw 'Noalloc runtime source membership differs'}
 foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Noalloc original runtime source bytes differ'}}
 if($e.kind-ceq 'native-editor'){$null=Get-Phase8EditorMemoryArtifact $Artifact $b;Assert-Phase8NativeProducerProtocol $b 6 $Repository}else{$null=Get-Phase8NoallocArtifact $Artifact $e.kind $b}
}
function Get-Phase8NoallocHeadlessTools {
 @('scripts/profile-phase8-noalloc.ps1','scripts/phase8-noalloc.ps1','scripts/phase8-leaf-string.ps1','scripts/phase8-leaf-string-shapes.csv','scripts/phase8-child-payload-operations.csv','scripts/phase8-build-drop.ps1','scripts/phase8-consumer.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-growth-copy.ps1')
}
function Assert-Phase8NoallocOriginalTools {param($Capture,[string[]]$Expected,[string]$Repository,[hashtable]$Cache)
 if(Compare-Object -CaseSensitive @($Expected|Sort-Object) @($Capture.tool_sha256.Keys|Sort-Object)){throw 'Noalloc original collector membership differs'}
 foreach($key in $Expected){$id=$Capture.controller_commit+':'+$key;if(-not $Cache.ContainsKey($id)){$Cache[$id]=Read-Phase8GitBytes $Repository @('show',$id) 'Noalloc original collector source unavailable'};Assert-Phase8Identity $Capture.tool_sha256[$key] $Cache[$id] 'Noalloc original collector bytes differ'}
}
function Assert-Phase8NoallocFailedEditorIdentity {param($Capture,$Process,$Runner,[string]$ErrorText)
 $c=$Capture;$p=$Process;$r=$Runner
 if($ErrorText-cne 'Editor memory failed attempt retained: '-or $c.controller_commit-cne '55bf991b7b99da16b247eada909f850455667e01'-or ($c.schema-isnot [int]-and $c.schema-isnot [long])-or $c.schema-ne 6-or $c.memory_observer_schema-ne 1-or $c.kind-cne 'native-editor'-or $c.mode-cne 'cpu-memory'-or $c.policy-cne 'optimized'-or $c.formal-isnot [bool]-or -not $c.formal-or $c.source_dirty-isnot [bool]-or $c.source_dirty-or $c.run_id-cnotmatch '\A[a-f0-9]{32}\z'){throw 'Noalloc original failed editor identity/error differs'}
 if($c.source_commit-cne $c.controller_commit-or $c.variant-cne 'baseline'-or $c.fixture-cne 'mixed-1mb'-or $c.action-cne 'edit'-or $c.role-cne 'total'-or $c.samples-ne 1-or $c.warmups-ne 0-or $c.features-cne 'native-host-profiling'-or $c.preparation-cne 'indexed'-or $c.anchor_layout-cne 'optimized'-or $c.refresh_reuse-cne 'optimized'-or $c.first_refresh-cne 'optimized'){throw 'Noalloc original failed editor scheduled work differs'}
 if($p.run_id-cne $c.run_id-or $p.pid-ne $r.pid-or $p.status-cne 'failed'-or $p.exit_code-ne 1-or $p.done-isnot [bool]-or $p.done-or $p.error-cne 'Native child exited before protocol completion'-or $p.timeout_seconds-ne 90-or $p.shutdown_grace_seconds-ne 5-or $p.max_working_set_bytes-ne 1500000000-or [decimal]$p.elapsed_ms-le 0-or [decimal]$p.elapsed_ms-ge 90000-or [decimal]$p.observed_peak_working_set_bytes-le 0-or [decimal]$p.observed_peak_working_set_bytes-gt 1500000000-or [string]$p.process_exit_100ns-cne '0'){throw 'Noalloc original failed native process differs'}
 if($r.schema-ne 1-or $r.run_id-cne $c.run_id-or $r.exit_code-ne 1-or $r.exit_available-isnot [bool]-or -not $r.exit_available-or $r.stdout_complete-isnot [bool]-or -not $r.stdout_complete-or $r.stderr_complete-isnot [bool]-or -not $r.stderr_complete-or [string]$r.error-or [decimal]$r.pid-le 0-or [decimal]$r.process_creation_100ns-le 0-or [decimal]$r.process_exit_100ns-le [decimal]$r.process_creation_100ns){throw 'Noalloc failed editor runner lifetime/streams differ'}
}
function Assert-Phase8NoallocFailedEditor {param([string]$Directory,[string]$Repository,[string]$ErrorText)
 $d=$Directory;$c=Get-Content -LiteralPath (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable
 $p=Get-Content -LiteralPath (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable
 $r=Get-Content -LiteralPath (Join-Path $d runner.json) -Raw|ConvertFrom-Json -AsHashtable
 # Only the observed frozen pre-handshake collector defect is certified here.
 # It cannot become an included run or acquire invented CPU/memory proof.
 Assert-Phase8NoallocFailedEditorIdentity $c $p $r $ErrorText
 $manifest=Join-Path $d build-manifest.json
 if((Get-FileHash -LiteralPath $manifest).Hash-cne $c.build_manifest_sha256){throw 'Noalloc original failed editor manifest hash differs'}
 $b=Get-Content -LiteralPath $manifest -Raw|ConvertFrom-Json -AsHashtable
 if($b.source_commit-cne $c.source_commit-or $b.binary_sha256-cne $c.binary_sha256){throw 'Noalloc original failed editor producer differs'}
 Assert-Phase8NoallocBuildCertificate $b @{variant=$c.variant;kind=$c.kind;controller_commit=$b.controller_commit} ([IO.File]::ReadAllLines((Join-Path $d native-editor-cargo.jsonl))) $Repository @{runtimes=@{baseline=$c.source_commit;candidate='51b4d8a2ebc24e268d4084d00e48e4edd0e68c4e'}} @{}
 $bytes=Read-Phase8GitBytes $Repository @('show',($c.controller_commit+':scripts/phase8-editor-memory-run.ps1')) 'Noalloc original failed observer source unavailable'
 $ast=[Management.Automation.Language.Parser]::ParseInput([Text.Encoding]::UTF8.GetString($bytes),[ref]$null,[ref]$null)
 $fn=$ast.Find({param($n) $n-is [Management.Automation.Language.FunctionDefinitionAst]-and $n.Name-ceq 'Get-Phase8EditorMemoryTools'},$false)
 if($null-eq $fn){throw 'Noalloc original failure observer membership unavailable'}
 . ([scriptblock]::Create($fn.Extent.Text));Assert-Phase8NoallocOriginalTools $c @(Get-Phase8EditorMemoryTools) $Repository @{}
 $profile=[Text.Encoding]::UTF8.GetString((Read-Phase8GitBytes $Repository @('show',($c.controller_commit+':scripts/profile-phase8-editor-memory.ps1')) 'Noalloc original failed collector unavailable'))
 if(-not $profile.Contains("`$pipe='mdedit-memory-'+`$run")){throw 'Noalloc original pipe defect differs'}
 foreach($name in 'stdout','stderr'){if((Get-FileHash -LiteralPath (Join-Path $d ($name+'.log'))).Hash-cne $r.($name+'_sha256')){throw 'Noalloc failed editor stream bytes differ'}}
 if([IO.File]::ReadAllText((Join-Path $d stdout.log)).Length-or [IO.File]::ReadAllText((Join-Path $d stderr.log)).Replace("`r`n","`n")-cne "Error: `"native pipe/run identity differs`"`n"){throw 'Noalloc original target rejection differs'}
 foreach($name in 'metadata.json','memory-verification.json','verification.json','result.json'){if(Test-Path -LiteralPath (Join-Path $d $name)){throw 'Noalloc pre-handshake failure invented success proof'}}
 foreach($name in 'native.csv','memory.csv','frames.csv','contexts.csv','preparation.csv'){if([IO.File]::ReadAllLines((Join-Path $d $name)).Count-ne 1){throw 'Noalloc pre-handshake failure contains measured rows'}}
}
function Read-Phase8NoallocArchive {param([string]$Directory,[string]$Repository)
 $p=Assert-Phase8NoallocInventory $Directory $Repository;$sources=@{};$builds=@{};$gitBytes=@{}
 if($p.runtimes.baseline-cnotmatch '\A[a-f0-9]{40}\z'-or $p.runtimes.candidate-cnotmatch '\A[a-f0-9]{40}\z'-or $p.candidate_accepted-isnot [bool]){throw 'Noalloc runtime/decision differs'}
 if((Get-FileHash -LiteralPath (Join-Path $Directory Cargo.lock.snapshot)).Hash-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Noalloc archived lock differs'}
 $prospective='b54acea2afcc4dc1787696467b72892f51c7a71f'
 $null=Read-Phase8GitBytes $Repository @('merge-base','--is-ancestor',$p.runtimes.baseline,$prospective) 'Noalloc prospective decision precedes baseline'
 $null=Read-Phase8GitBytes $Repository @('merge-base','--is-ancestor',$prospective,$p.runtimes.candidate) 'Noalloc candidate precedes prospective decision'
 foreach($group in Get-Phase8NoallocGroups){
  $name=$group+'-prospective.csv';Assert-Phase8StackTable @(Get-Phase8NoallocSchedule $group) (Join-Path $Directory $name)
  $original=Read-Phase8GitBytes $Repository @('show',($prospective+':docs/performance/2026-12-13-noalloc-editor/'+$name)) 'Noalloc original prospective schedule unavailable'
  Assert-Phase8Identity (Get-FileHash -LiteralPath (Join-Path $Directory $name)).Hash $original 'Noalloc schedule differs from prospective Git source'
 }
 $modelPath=Join-Path $Directory storage-model.csv
 Assert-Phase8Identity (Get-FileHash -LiteralPath $modelPath).Hash (Read-Phase8GitBytes $Repository @('show',($p.runtimes.baseline+':docs/phase-08-noalloc-reference-model.csv')) 'Noalloc original storage model unavailable') 'Noalloc storage model source differs'
 $model=@(Import-Csv -LiteralPath $modelPath)
 if($model.Count-ne 9-or (Compare-Object -CaseSensitive @($model.fixture|Sort-Object) @(Get-Phase8OwnedPayloadFixtures|Sort-Object))){throw 'Noalloc model nine-fixture coverage differs'}
 foreach($row in $model){
  foreach($key in $row.PSObject.Properties.Name|Where-Object {$_-cne 'fixture'}){$null=ConvertTo-Phase8EditCostNumber ([string]$row.$key)}
  if($row.legacy_link_bytes-cne '80'-or $row.packed_link_bytes-cne '72'-or $row.legacy_metadata_bytes-cne '88'-or $row.packed_metadata_bytes-cne '80'-or $row.additional_requests-cne '0'-or [decimal]$row.projected_metadata_bytes_saved-ne [decimal]$row.metadata_boxes*8-or [decimal]$row.observed_legacy_metadata_bytes-ne [decimal]$row.metadata_boxes*88){throw 'Noalloc compiled model layout/request/arithmetic differs'}
 }
 $expectedBuilds=@('diagnosis/baseline/cpu','diagnosis/baseline/child-requests','diagnosis/baseline/native-editor')
 foreach($variant in 'baseline','candidate'){foreach($kind in 'cpu','child-requests','parse-allocation','constructor-growth','native-editor'){$expectedBuilds+=@("comparison/$variant/$kind")}}
 if($p.builds.Count-ne 13-or (Compare-Object -CaseSensitive @($expectedBuilds|Sort-Object) @($p.builds.id|Sort-Object))){throw 'Noalloc13 original build coverage differs'}
 foreach($e in $p.builds){
  if($builds.ContainsKey($e.id)){throw 'Noalloc duplicate build'}
  $b=Get-Content -LiteralPath (Join-Path $Directory $e.manifest) -Raw|ConvertFrom-Json -AsHashtable
  Assert-Phase8NoallocBuildCertificate $b $e ([IO.File]::ReadAllLines((Join-Path $Directory $e.artifact))) $Repository $p $sources;$builds[$e.id]=$b
 }
 foreach($field in 'compiler_sha256','cargo_sha256'){if(@($builds.Values|ForEach-Object {$_.recipe.$field}|Sort-Object -Unique).Count-ne 1){throw 'Noalloc compiler/Cargo identity changed'}}
 foreach($family in 'headless','editor'){foreach($argument in '--manifest-path','--target-dir'){
  $paths=@(foreach($e in $p.builds|Where-Object {$_.phase-ceq 'comparison'-and $_.family-ceq $family}){$argsRecorded=@($builds[$e.id].cargo_arguments);$at=[Array]::IndexOf($argsRecorded,$argument);if($at-lt 0){throw 'Noalloc comparison path missing'};$argsRecorded[$at+1]})
  if(-not $paths.Count-or @($paths|Sort-Object -Unique).Count-ne 1){throw 'Noalloc variants used different physical source/cache paths'}
 }}
 $results=@{};$history=@();$observations=@();$requests=@();$editor=@();$memory=@();$last=@{};$cohorts=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($cohort in $p.cohorts){
  if($cohort.state-cnotin @('complete','failed')){throw 'Noalloc cohort state differs'}
  if(-not $cohorts.Add($cohort.id)){throw 'Noalloc duplicate cohort'};$group=$cohort.group;$schedule=@(Get-Phase8NoallocSchedule $group)
  Assert-Phase8StackTable $schedule (Join-Path $Directory ($cohort.directory+'/schedule.csv'))
  $catalog=@(Import-Csv -LiteralPath (Join-Path $Directory ($cohort.directory+'/catalog.csv')))
  if(-not $catalog.Count){throw 'Noalloc empty cohort'};$first=[int]$catalog[0].sequence
  if($first-lt 1-or $first-gt $schedule.Count){throw 'Noalloc cohort start differs'}
  for($i=0;$i-lt $catalog.Count;$i++){
   $cat=$catalog[$i];$sequence=$first+$i;if($sequence-gt $schedule.Count){throw 'Noalloc cohort exceeds schedule'};$s=$schedule[$sequence-1]
   foreach($key in 'sequence','fixture','route','role','cycle','variant','kind','directory'){if([string]$cat.$key-cne [string]$s.$key){throw 'Noalloc catalog work/order differs'}}
   $failed=$cohort.state-ceq 'failed'-and $i-eq $catalog.Count-1
   if($cat.status-cnotin @('completed','failed','rejected')-or (-not $failed-and $cat.status-cne 'completed')-or ($failed-and $cat.status-ceq 'completed')-or ($cat.status-ceq 'completed'-and $cat.error)){throw 'Noalloc cohort outcome differs'}
   $leaf=if($cat.status-ceq 'rejected'){$cat.rejection_directory}else{$s.directory};$d=Join-Path $Directory ($cohort.directory+'/'+$leaf)
   $h=[pscustomobject][ordered]@{group=$group;cohort=$cohort.id;sequence=$s.sequence;status=$cat.status;included=($cat.status-ceq 'completed');started_utc=$cat.started_utc;run_id='';pid=0;start=0;end=0;error=$cat.error};$history+=@($h)
   if($cat.status-ceq 'rejected'){
    if($leaf-cnotmatch '\Aprelaunch-[1-9][0-9]*-[a-f0-9]{32}\z'){throw 'Noalloc rejection directory differs'}
    $r=Get-Content -LiteralPath (Join-Path $d prelaunch.json) -Raw|ConvertFrom-Json -AsHashtable
    Assert-Phase8ConsumerRejection $r $s $r.controller_commit $cat.error $d
    if($r.role-cne $s.role-or $r.source_commit-cne (Get-Phase8NoallocRuntime $s.variant $s.kind $p.runtimes.baseline $p.runtimes.candidate)){throw 'Noalloc rejected source/role differs'}
    $h.run_id=$r.run_id;continue
   }
   $c=Get-Content -LiteralPath (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable
   $runtime=Get-Phase8NoallocRuntime $s.variant $s.kind $p.runtimes.baseline $p.runtimes.candidate
   $phase=if($group.StartsWith('diagnosis-',[StringComparison]::Ordinal)){'diagnosis'}else{'comparison'};$b=$builds[($phase+'/'+$s.variant+'/'+$s.kind)]
   if($null-eq $b-or $c.variant-cne $s.variant-or $c.fixture-cne $s.fixture-or $c.kind-cne $s.kind-or $c.source_commit-cne $runtime-or $c.binary_sha256-cne $b.binary_sha256){throw 'Noalloc capture/build/runtime differs'}
   Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $c.controller_commit $runtime
   if($s.kind-ceq 'native-editor'){
    foreach($key in 'role','samples','warmups','action'){$value=switch($key){samples{$s.iterations}action{$s.route}default{$s.$key}};if([string]$c.$key-cne [string]$value){throw 'Noalloc native capture work differs'}}
    $runner=Get-Content -LiteralPath (Join-Path $d runner.json) -Raw|ConvertFrom-Json -AsHashtable;$h.run_id=$c.run_id;$h.pid=$runner.pid;$h.start=$runner.process_creation_100ns;$h.end=$runner.process_exit_100ns
    if($failed){Assert-Phase8NoallocFailedEditor $d $Repository $cat.error;continue}
    $r=Read-Phase8EditorMemoryRun -Directory $d -Repository $Repository -SourceCertificates $sources -OriginalTools $gitBytes
    $v=Get-Content -LiteralPath (Join-Path $d memory-verification.json) -Raw|ConvertFrom-Json
    if($v.valid-isnot [bool]-or -not $v.valid-or $v.run_id-cne $c.run_id-or $v.memory_observer_schema-ne 1){throw 'Noalloc native verification differs'}
    Assert-Phase8StackVerdict $r (Join-Path $d result.json)
    $e=$r|Select-Object * -ExcludeProperty memory,cpu;$e|Add-Member group $group;$e|Add-Member sequence $s.sequence;$e|Add-Member cycle $s.cycle;$editor+=@($e)
    foreach($point in $r.memory){$copy=$point.PSObject.Copy();$copy|Add-Member group $group;$copy|Add-Member action $s.route;$copy|Add-Member role $s.role;$copy|Add-Member variant $s.variant;$copy|Add-Member sequence $s.sequence;$memory+=@($copy)}
   }else{
    if($c.route-cne $s.route-or $c.iterations-ne $s.iterations-or $c.build_controller_commit-cne $b.controller_commit){throw 'Noalloc headless capture work differs'}
    Assert-Phase8LeafStringCaptureMode $c
    $tools=@(Get-Phase8NoallocHeadlessTools)
    $allocationKey='scripts/phase8-noalloc-allocation.ps1'
    $listing=Read-Phase8GitBytes $Repository @('ls-tree','--name-only',$c.controller_commit,'--',$allocationKey) 'Noalloc original census reader availability differs'
    if([Text.Encoding]::UTF8.GetString($listing).Trim()-ceq $allocationKey){$tools+=@($allocationKey)}
    Assert-Phase8NoallocOriginalTools $c $tools $Repository $gitBytes
    $process=Get-Content -LiteralPath (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable;$h.run_id=$c.run_id;$h.pid=$c.pid;$h.start=$process.process_creation_100ns;$h.end=$process.process_exit_100ns
    $v=if(Test-Path (Join-Path $d verification.json)){Get-Content (Join-Path $d verification.json) -Raw|ConvertFrom-Json}else{$null}
    if($failed){Assert-Phase8LeafStringFailedVerification $d $c $process $v $cat.error;continue}
    if($v.valid-isnot [bool]-or -not $v.valid-or $v.run_id-cne $c.run_id){throw 'Noalloc headless verification differs'}
    $r=Read-Phase8NoallocWorkload $d;Assert-Phase8StackVerdict $r (Join-Path $d result.json)
    if($s.kind-ceq 'child-requests'){foreach($m in $r.metrics){$copy=$m.PSObject.Copy();$copy|Add-Member group $group;$copy|Add-Member sequence $s.sequence;$copy|Add-Member fixture $s.fixture;$copy|Add-Member variant $s.variant;$requests+=@($copy)}}
   }
   if($s.sequence-ne [int]$last[$group]+1){throw 'Noalloc interpreted occurrence differs'};$last[$group]=$s.sequence;$results[$group+'/'+$s.directory]=$r
   $observations+=@([pscustomobject][ordered]@{group=$group;sequence=$s.sequence;kind=$s.kind;fixture=$s.fixture;route=$s.route;role=$s.role;cycle=$s.cycle;variant=$s.variant;iterations=$s.iterations;run_id=$c.run_id;process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;collector_elapsed_ns=$r.collector_elapsed_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;syntax_digest=$r.syntax_digest;source_digest=$r.source_digest})
  }
  if($cohort.state-ceq 'complete'-and $first+$catalog.Count-1-ne $schedule.Count){throw 'Noalloc completed suffix unfinished'}
 }
 Assert-Phase8NoallocHistory $history
 foreach($group in Get-Phase8NoallocGroups){if([int]$last[$group]-ne @(Get-Phase8NoallocSchedule $group).Count){throw 'Noalloc final phase coverage differs'}}
 if($results.Count-ne 169){throw 'Noalloc169 workload coverage differs'}
 $cpu=@{};foreach($s in Get-Phase8NoallocSchedule cpu){$cpu[$s.directory]=$results['cpu/'+$s.directory]}
 $cv=Get-Phase8SecondpassCpuComparison @(Get-Phase8NoallocSchedule cpu) $cpu;$cg=@(Get-Phase8NoallocCpuGates $cv.gates $cv.deltas)
 $rv=Get-Phase8NoallocResourceComparison @(Get-Phase8NoallocSchedule diagnostics|ForEach-Object {$results['diagnostics/'+$_.directory]})
 foreach($row in $model){
  foreach($s in Get-Phase8NoallocSchedule diagnostics|Where-Object {$_.fixture-ceq $row.fixture-and $_.kind-ceq 'parse-allocation'}){
   $head=$results['diagnostics/'+$s.directory].census.head
   if([decimal]$head[3]-ne [decimal]$row.nodes-or [decimal]$head[4]-ne [decimal]$row.metadata_boxes){throw 'Noalloc measured node/metadata census differs from compiled model'}
  }
 }
 $rr=@{};foreach($s in Get-Phase8NoallocSchedule requests){$rr[$s.directory]=$results['requests/'+$s.directory]}
 $deltas=@($cv.deltas)+@($rv.deltas)+@(Get-Phase8LeafStringRequestComparison @(Get-Phase8NoallocSchedule requests) $rr);$ng=@();$nativeAccepted=$true
 foreach($group in 'editor-total','editor-controls','editor-stages'){
  $nr=@{};foreach($s in Get-Phase8NoallocSchedule $group){$nr[$s.directory]=$results[$group+'/'+$s.directory]}
  $nv=Get-Phase8NoallocEditorComparison $group @(Get-Phase8NoallocSchedule $group) $nr;$deltas+=@($nv.deltas);$ng+=@($nv.gates);$nativeAccepted=$nativeAccepted-and $nv.accepted
 }
 foreach($s in @(Get-Phase8NoallocSchedule controls|Where-Object variant -CEQ baseline)){
  $a=$results['controls/'+$s.directory];$other=@(Get-Phase8NoallocSchedule controls|Where-Object {$_.fixture-ceq $s.fixture-and $_.variant-ceq 'candidate'})[0];$b=$results['controls/'+$other.directory]
  foreach($metric in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$deltas+=@(New-Phase8SecondpassDelta controls $s.fixture parse 0 $metric ([decimal]$a.$metric) ([decimal]$b.$metric))}
 }
 Assert-Phase8ConsumerEventProofs @($results.Values|Where-Object event_proof)
 foreach($f in Get-Phase8OwnedPayloadFixtures){$proofs=@($observations|Where-Object {$_.fixture-ceq $f-and $_.kind-cne 'native-editor'}|Select-Object -ExpandProperty syntax_digest -Unique);if($proofs.Count-ne 1){throw 'Noalloc headless cross-route/variant syntax proof differs'}}
 $accepted=(@($cg|Where-Object {-not $_.accepted}).Count-eq 0)-and $rv.accepted-and $nativeAccepted
 if($accepted-ne $p.candidate_accepted){throw 'Noalloc fixed verdict differs'}
 $deltas=@(ConvertTo-Phase8GrowthCopyDeltas $deltas)
 [pscustomobject]@{observations=$observations;history=$history;requests=$requests;editor=$editor;memory=$memory;cpu_gates=$cg;native_gates=$ng;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0);verdict=[pscustomobject][ordered]@{schema=1;attempts=$history.Count;valid=$results.Count;diagnoses=17;comparisons=152;retained_failures=@($history|Where-Object status -CNE completed).Count;candidate_accepted=$accepted;cpu_nonregression=(@($cg|Where-Object {-not $_.accepted}).Count-eq 0);resources_accepted=$rv.accepted;resource_reasons=$rv.reasons;editor_bounded_nonregression=$nativeAccepted;parse_3_percent_speedup=(@($cg|Where-Object {$_.route-ceq 'parse'-and -not $_.cpu_speedup_3_percent}).Count-eq 0);whole_editor_memory_reduction_claim=$false;baseline=$p.runtimes.baseline;candidate=$p.runtimes.candidate}}
}
function Export-Phase8NoallocEvidence {param($Result,[string]$Directory)
 foreach($name in 'observations','history','requests','editor','memory','cpu_gates','native_gates','deltas','increases'){@($Result.$name)|Export-Csv -LiteralPath (Join-Path $Directory ($name.Replace('_','-')+'.csv')) -NoTypeInformation}
 $Result.verdict|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $Directory verdict.json)
}
function Test-Phase8NoallocPublication {param([string]$Directory,[string]$Repository)
 $r=Read-Phase8NoallocArchive $Directory $Repository
 foreach($name in 'observations','history','requests','editor','memory','cpu_gates','native_gates','deltas','increases'){Assert-Phase8StackTable @($r.$name) (Join-Path $Directory ($name.Replace('_','-')+'.csv'))}
 Assert-Phase8StackVerdict $r.verdict (Join-Path $Directory verdict.json)
 "Noalloc audit:$($r.history.Count) attempts/$($r.observations.Count) valid/$($r.editor.Count) editor runs;accepted=$($r.verdict.candidate_accepted);all $($r.increases.Count) positive deltas retained"
}
