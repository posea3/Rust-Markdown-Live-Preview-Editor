#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-growth-copy.ps1)
function ConvertTo-Phase8GrowthCopyDeltas {
 param([object[]]$Rows)
 $columns=@('group','fixture','route','cycle','metric','baseline','candidate','delta','percent')
 foreach($r in $Rows){if((Compare-Object -CaseSensitive @($r.PSObject.Properties.Name|Sort-Object) @($columns|Sort-Object))){throw 'Growth/copy delta schema differs'};$r|Select-Object $columns}
}
function Assert-Phase8GrowthCopySerialLifetimes {
 param([object[]]$Rows)
 $previous=0D
 foreach($r in $Rows){
  $start=ConvertTo-Phase8EditCostNumber ([string]$r.start);$end=ConvertTo-Phase8EditCostNumber ([string]$r.end)
  if($end-le $start-or $start-lt $previous){throw 'Growth/copy interpreted target lifetimes overlap or differ'};$previous=$end
 }
}
function Assert-Phase8GrowthCopyInventory {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository);$comparison=Get-Phase8DiagnosticScratchComparison
 if(-not $root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Growth/copy archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Growth/copy archive linked ancestor'};if([string]::Equals($a.FullName,$repo,$comparison)){$matched=$true;break}}
 if(-not $matched){throw 'Growth/copy archive ancestor differs'}
 $policy=Join-Path $PSScriptRoot phase8-growth-copy-inventory.json
 if((Get-FileHash $policy).Hash-cne '6A5F4A8FA12ABF1961085E4895FC8A7C1786E11A8C330A1DA1EC164A0A7F42B8'){throw 'Growth/copy fixed policy differs'}
 $p=Get-Content $policy -Raw|ConvertFrom-Json -AsHashtable;$m=Get-Content (Join-Path $root raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 $queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue($root);$files=@()
 while($queue.Count){foreach($f in Get-ChildItem -LiteralPath $queue.Dequeue() -Force){if($f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Growth/copy archive linked child'};if($f.PSIsContainer){$queue.Enqueue($f.FullName)}else{$files+=@([IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/'))}}}
 $derived=@('README.md','audit-evidence.ps1','raw.manifest.json','observations.csv','native.csv','native-hot.csv','deltas.csv','increases.csv','verdict.json')
 $raw=@($files|Where-Object {$_-cnotin $derived}|Sort-Object)
 if($p.schema-ne 1-or $m.schema-ne 1-or (Compare-Object -CaseSensitive $raw @($p.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($m.files.Keys|Sort-Object) @($p.files.Keys|Sort-Object))){throw 'Growth/copy raw membership differs'}
 foreach($key in $p.files.Keys){if($m.files[$key]-cne $p.files[$key]-or (Get-FileHash -LiteralPath (Join-Path $root $key)).Hash-cne $p.files[$key]){throw 'Growth/copy raw bytes differ'}}
 foreach($key in $p.current_tools.Keys){if($p.current_tools[$key]-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))){throw 'Growth/copy current tool identity differs'}}
 $p
}
function Read-Phase8GrowthCopyArchive {
 param([string]$Directory,[string]$Repository)
 $p=Assert-Phase8GrowthCopyInventory $Directory $Repository;$builds=@{};$sources=@{};$gitTools=@{}
 if($p.runtimes.baseline-cne (Get-Phase8GrowthCopyRuntime baseline '')-or $p.runtimes.candidate-cne (Get-Phase8GrowthCopyRuntime candidate $p.runtimes.candidate)-or $p.builds.Count-ne 12){throw 'Growth/copy frozen runtime/build coverage differs'}
 $lock=(Get-FileHash (Join-Path $Directory Cargo.lock.snapshot)).Hash
 if($lock-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Growth/copy lock authority differs'}
 $keys=@(foreach($v in 'baseline','candidate'){foreach($k in 'parse-cpu','parse-allocation','constructor-cpu','constructor-growth','symbol-parse','symbol-constructor'){"$v/$k"}})
 if((Compare-Object -CaseSensitive @($p.builds.id|Sort-Object) @($keys|Sort-Object))){throw 'Growth/copy build membership differs'}
 foreach($entry in $p.builds){
  $b=Get-Content (Join-Path $Directory $entry.manifest) -Raw|ConvertFrom-Json -AsHashtable;Assert-Phase8StackFreshBuild $b
  $commit=$p.runtimes[$entry.variant];if(-not $sources.ContainsKey($commit)){$sources[$commit]=Get-Phase8StackRuntimePins $Repository $commit};$pins=$sources[$commit]
  $debug=[int]$entry.kind.StartsWith('symbol-',[StringComparison]::Ordinal);$mapped=if($debug){$entry.kind.Replace('symbol-','')+'-cpu'}else{$entry.kind};$features=@(Get-Phase8OwnedPayloadFeatures $mapped)-join ','
  if($b.variant-cne $entry.variant-or $b.kind-cne $entry.kind-or $b.controller_commit-cne $entry.controller_commit-or $b.runtime_commit-cne $commit-or $b.lock_sha256-cne $lock-or $b.debug-ne $debug-or $b.features-cne $features-or $b.binary_sha256-cnotmatch '^[A-F0-9]{64}$'-or ($debug-and $b.pdb_sha256-cnotmatch '^[A-F0-9]{64}$')){throw 'Growth/copy build identity differs'}
  if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Growth/copy Git source membership differs'};foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Growth/copy Git source byte identity differs'}}
  $null=Get-Phase8GrowthCopyArtifact ([IO.File]::ReadAllLines((Join-Path $Directory $entry.artifact))) $entry.kind
  if($debug){
   $identity=Get-Content (Join-Path $Directory $entry.debug_identity) -Raw|ConvertFrom-Json
   if($identity.binary_sha256-cne $b.binary_sha256-or $identity.pdb_sha256-cne $b.pdb_sha256-or $identity.identity-cnotmatch '^[A-F0-9]{32}-[1-9][0-9]*$'){throw 'Growth/copy PDB certificate differs'}
   $overlay=Read-Phase8GitBytes $Repository @('show',($b.controller_commit+':crates/mdedit-markdown/examples/stack_cpu_profile.rs')) 'Growth/copy overlay unavailable'
   if($b.stack_overlay_sha256-cnotin @(Get-Phase8IdentityHashes $overlay)){throw 'Growth/copy tagged overlay differs'}
  }
  $builds[$entry.id]=$b
 }
 $results=@{};$observations=@();$native=@();$timelines=@{};$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lives=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$ancestry=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 $tools=Get-Content (Join-Path $Directory native-tools.json) -Raw|ConvertFrom-Json -AsHashtable
 foreach($a in $p.attempts){
  $d=Join-Path $Directory $a.directory;$c=Get-Content (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$process=Get-Content (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable;$b=$builds[$a.build]
  if(-not $ids.Add([string]$c.run_id)-or -not $lives.Add(($c.pid.ToString()+'/'+$process.process_creation_100ns))){throw 'Growth/copy duplicate process/run'}
  if($c.variant-cne $a.variant-or $c.source_commit-cne $b.runtime_commit-or $c.binary_sha256-cne $b.binary_sha256-or $c.controller_commit-cne $a.controller_commit-or $c.fixture-cne $a.fixture-or $c.route-cne $a.route-or $c.kind-cne $b.kind){throw 'Growth/copy capture/build/work identity differs'}
  if($a.status-ceq 'failed'){if($process.status-cnotin @('failed','completed')-or -not $a.error){throw 'Growth/copy retained failure differs'};continue}
  if($a.status-cnotin @('completed','recovered','excluded')){throw 'Growth/copy attempt outcome differs'}
  $included=$a.status-cne 'excluded'
  if(-not $included-and $a.error-cne 'Complete first98-process round excluded after CPU/control overlap; no pooling or selection'){throw 'Growth/copy exclusion reason differs'}
  if($included-and $c.build_controller_commit-cne $b.controller_commit){throw 'Growth/copy original build controller differs'}
  if($ancestry.Add($b.runtime_commit+'/'+$b.controller_commit+'/'+$c.controller_commit)){Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $c.controller_commit $b.runtime_commit}
  if($a.group-cne 'native'){
   if((Compare-Object -CaseSensitive @($c.tool_sha256.Keys|Sort-Object) @('scripts/phase8-owned-payload.ps1','scripts/phase8-growth-copy.ps1','scripts/profile-phase8-growth-copy.ps1'))){throw 'Growth/copy collector membership differs'}
   foreach($key in $c.tool_sha256.Keys){$id=$c.controller_commit+':'+$key;if(-not $gitTools.ContainsKey($id)){$gitTools[$id]=@(Get-Phase8IdentityHashes (Read-Phase8GitBytes $Repository @('show',$id) 'Growth/copy original collector unavailable'))};if($c.tool_sha256[$key]-cnotin $gitTools[$id]){throw 'Growth/copy original collector differs'}}
  }
  $r=Read-Phase8StackWorkload $d;$r|Add-Member variant $c.variant
  if($included){$key=$a.group+'/'+$a.scheduled_directory;if($results.ContainsKey($key)){throw 'Growth/copy duplicate valid scheduled occurrence'};$results[$key]=$r;$timelines[$key]=[pscustomobject]@{start=$process.process_creation_100ns;end=$process.process_exit_100ns}}
  if($a.group-ceq 'native'){
   $entry=@($p.builds|Where-Object id -CEQ $a.build)[0];$identity=Get-Content (Join-Path $Directory $entry.debug_identity) -Raw|ConvertFrom-Json
   if($c.pdb_sha256-cne $b.pdb_sha256-or $c.build_controller_commit-cne $b.controller_commit-or $c.pdb_identity-cne $identity.identity){throw 'Growth/copy native PDB identity differs'}
   $native+=@(Read-Phase8StackNative $d $c $process $r $tools.files['sleepy/app/sleepy.exe'])
  }
  $observations+=@([pscustomobject]@{group=$a.group;directory=$a.directory;included_in_comparison=$included;variant=$c.variant;fixture=$c.fixture;route=$c.route;mode=$r.mode;iterations=$r.iterations;warmups=$r.warmups;user_ns=$r.user_ns;kernel_ns=$r.kernel_ns;process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;collector_elapsed_ns=$r.collector_elapsed_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;requests=$r.requests;bytes_allocated=$r.bytes_allocated;syntax_digest=$r.syntax_digest})
 }
 if($results.Count-ne 106-or $native.Count-ne 8){throw 'Growth/copy valid schedule coverage differs'}
 $serial=@(foreach($group in 'cpu','controls','diagnostics','native'){foreach($s in Get-Phase8GrowthCopySchedule $group){$timelines[$group+'/'+$s.directory]}})
 Assert-Phase8GrowthCopySerialLifetimes $serial
 $excluded=@($p.attempts|Where-Object status -CEQ excluded)
 if($excluded.Count-ne 98){throw 'Growth/copy complete excluded round coverage differs'}
 foreach($group in 'cpu','controls','diagnostics'){
  $expected=@(Get-Phase8GrowthCopySchedule $group);$actual=@($excluded|Where-Object group -CEQ $group)
  if($actual.Count-ne $expected.Count-or (Compare-Object -CaseSensitive @($actual.scheduled_directory|Sort-Object) @($expected.directory|Sort-Object))){throw 'Growth/copy excluded round membership differs'}
 }
 foreach($group in 'cpu','controls','diagnostics','native'){
  $schedule=@(Get-Phase8GrowthCopySchedule $group);Assert-Phase8StackTable $schedule (Join-Path $Directory ($group+'/schedule.csv'))
  foreach($s in $schedule){$r=$results[$group+'/'+$s.directory];if(-not $r-or $r.fixture-cne $s.fixture-or $r.route-cne $s.route-or $r.iterations-ne $s.iterations-or $r.warmups-ne $s.warmups-or $r.variant-cne $s.variant){throw 'Growth/copy workload/schedule differs'}}
 }
 $cpu=@{};foreach($s in Get-Phase8GrowthCopySchedule cpu){$cpu[$s.directory]=$results['cpu/'+$s.directory]}
 $comparison=Get-Phase8GrowthCopyCpuComparison @(Get-Phase8GrowthCopySchedule cpu) $cpu
 $resources=Get-Phase8GrowthCopyResourceComparison @(Get-Phase8GrowthCopySchedule diagnostics|ForEach-Object {$results['diagnostics/'+$_.directory]})
 $deltas=@($comparison.deltas)+@($resources.deltas)
 foreach($s in Get-Phase8GrowthCopySchedule controls|Where-Object variant -CEQ baseline){
  $a=$results['controls/'+$s.directory];$right=@(Get-Phase8GrowthCopySchedule controls|Where-Object {$_.fixture-ceq $s.fixture-and $_.variant-ceq 'candidate'})[0];$b=$results['controls/'+$right.directory]
  if($a.syntax_digest-cne $b.syntax_digest){throw 'Growth/copy control syntax differs'}
  foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$av=[decimal]$a.$m;$bv=[decimal]$b.$m;$deltas+=@([pscustomobject]@{group='controls';fixture=$s.fixture;route='parse';cycle=0;metric=$m;baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})}
 }
 foreach($f in 'mixed-1mb','mixed-10mb'){foreach($route in 'parse','constructor'){
  $a=@($native|Where-Object {$_.fixture-ceq $f-and $_.route-ceq $route-and $_.variant-ceq 'baseline'});$b=@($native|Where-Object {$_.fixture-ceq $f-and $_.route-ceq $route-and $_.variant-ceq 'candidate'})
  if($a.Count-ne 1-or $b.Count-ne 1-or $a[0].result.syntax_digest-cne $b[0].result.syntax_digest){throw 'Growth/copy native matrix/proof differs'};$a=$a[0];$b=$b[0]
  foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes','total_seconds','tagged_seconds','other_seconds','growth_seconds','heap_seconds','copy_seconds','unresolved_seconds'){
   $av=[decimal]$(if($m.EndsWith('_seconds')){$a.$m}else{$a.result.$m});$bv=[decimal]$(if($m.EndsWith('_seconds')){$b.$m}else{$b.result.$m})
   $deltas+=@([pscustomobject]@{group='native';fixture=$f;route=$route;cycle=0;metric=$m;baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})
  }
 }}
 $accepted=$comparison.accepted-and $resources.accepted
 if($accepted-ne [bool]$p.candidate_accepted){throw 'Growth/copy recorded decision differs'}
 $deltas=@(ConvertTo-Phase8GrowthCopyDeltas $deltas)
 [pscustomobject]@{observations=$observations;native=@($native|Select-Object * -ExcludeProperty rows,result);hot=@(Get-Phase8StackHotRows $native);deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0);verdict=[pscustomobject]@{schema=1;attempts=$p.attempts.Count;valid_workloads=$results.Count;excluded_workloads=$excluded.Count;native_profiles=$native.Count;retained_failures=@($p.attempts|Where-Object status -CEQ failed).Count;recovered_postprocessing=@($p.attempts|Where-Object status -CEQ recovered).Count;candidate_accepted=$accepted;resources_accepted=$resources.accepted;resource_reasons=$resources.reasons;cpu_gates=$comparison.gates;whole_editor_speedup_claim=$false}}
}
function Test-Phase8GrowthCopyPublication {
 param([string]$Directory,[string]$Repository)
 $r=Read-Phase8GrowthCopyArchive $Directory $Repository
 foreach($pair in @(@('observations.csv',$r.observations),@('native.csv',$r.native),@('native-hot.csv',$r.hot),@('deltas.csv',$r.deltas),@('increases.csv',$r.increases))){Assert-Phase8StackTable $pair[1] (Join-Path $Directory $pair[0])}
 Assert-Phase8StackVerdict $r.verdict (Join-Path $Directory verdict.json)
 "Growth/copy audit:$($r.verdict.attempts) attempts/$($r.verdict.valid_workloads) valid/$($r.verdict.native_profiles) native; accepted=$($r.verdict.candidate_accepted); all $($r.increases.Count) positive deltas retained"
}
