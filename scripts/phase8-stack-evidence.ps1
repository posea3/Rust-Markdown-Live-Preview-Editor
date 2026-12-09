#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-stack-cpu.ps1)
. (Join-Path $PSScriptRoot phase8-diagnostic-scratch.ps1)
function Get-Phase8StackAllocationComparison {
 param([object[]]$Rows)
 if($Rows.Count-ne 18){throw 'Stack allocation coverage differs'};$reasons=@();$deltas=@()
 foreach($fixture in Get-Phase8OwnedPayloadFixtures){
  $a=@($Rows|Where-Object {$_.fixture-ceq $fixture-and $_.variant-ceq 'pr42'});$b=@($Rows|Where-Object {$_.fixture-ceq $fixture-and $_.variant-ceq 'candidate'})
  if($a.Count-ne 1-or $b.Count-ne 1){throw 'Stack allocation occurrence differs'};$a=$a[0];$b=$b[0]
  foreach($r in @($a,$b)){if($r.mode-cne 'allocation'-or $r.iterations-ne 1-or -not $r.census){throw 'Stack allocation work/census differs'}}
  if($a.syntax_digest-cne $b.syntax_digest){$reasons+="$fixture syntax differs"}
  if($b.requests-gt $a.requests-or $b.bytes_allocated-gt $a.bytes_allocated){$reasons+="$fixture allocation increased"}
  # Values/counts/layout stay equal; each retained backing budget may decrease.
  foreach($i in 3,6,7,8,10,11,12){if($a.census.head[$i]-cne $b.census.head[$i]){$reasons+="$fixture census value/count/layout differs"}}
  foreach($i in 4,5,9,13){if([decimal]$b.census.head[$i]-gt [decimal]$a.census.head[$i]){$reasons+="$fixture retained metadata/private backing increased"}}
  foreach($i in 0..9){
   if(($a.census.strings[$i][3..6]-join ',')-cne ($b.census.strings[$i][3..6]-join ',')){$reasons+="$fixture public String values/counts differ"}
   if([decimal]$b.census.strings[$i][7]-gt [decimal]$a.census.strings[$i][7]){$reasons+="$fixture public String backing increased"}
  }
  foreach($i in 0..3){
   if(($a.census.children[$i][3,4,5,7,8]-join ',')-cne ($b.census.children[$i][3,4,5,7,8]-join ',')){$reasons+="$fixture child values/counts differ"}
   if([decimal]$b.census.children[$i][6]-gt [decimal]$a.census.children[$i][6]){$reasons+="$fixture child backing increased"}
  }
  foreach($m in 'requests','bytes_allocated','user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$av=[decimal]$a.$m;$bv=[decimal]$b.$m;$deltas+=@([pscustomobject]@{fixture=$fixture;cycle=0;metric=$m;baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})}
 }
 [pscustomobject]@{accepted=($reasons.Count-eq 0);reasons=$reasons;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0)}
}
function Read-Phase8StackWorkload {
 param([string]$Directory)
 $c=Get-Content (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
 $p=Get-Content (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable
 if($p.exit_available-isnot [bool]-or -not $p.exit_available-or $p.stderr_complete-isnot [bool]-or -not $p.stderr_complete-or [string]$p.cleanup_error){throw 'Stack workload exit/stderr cleanup incomplete'}
 Read-Phase8OwnedPayload ([IO.File]::ReadAllLines((Join-Path $Directory stdout.log))) $c @(Import-Csv (Join-Path $Directory cpu.csv)) $p
}
function Assert-Phase8StackInventory {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 $comparison=Get-Phase8DiagnosticScratchComparison
 if(-not $root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Stack archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Stack archive linked ancestor'};if([string]::Equals($a.FullName,$repo,$comparison)){$matched=$true;break}}
 if(-not $matched){throw 'Stack archive ancestor differs'}
 $file=Join-Path $PSScriptRoot phase8-stack-inventory.json
 if((Get-FileHash $file).Hash-cne '0F8E6B067F236CFC4529713A73D88DCAE840BAA2D858B7CB58F353B1D4A1153A'){throw 'Stack fixed policy differs'}
 $p=Get-Content $file -Raw|ConvertFrom-Json -AsHashtable
 $m=Get-Content (Join-Path $root raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 $queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue($root);$files=@()
 while($queue.Count){foreach($f in Get-ChildItem -LiteralPath $queue.Dequeue() -Force){if($f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Stack archive linked child'};if($f.PSIsContainer){$queue.Enqueue($f.FullName)}else{$files+=@([IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/'))}}}
 $derived=@('README.md','audit-evidence.ps1','raw.manifest.json','observations.csv','native.csv','native-hot.csv','deltas.csv','increases.csv','verdict.json')
 $raw=@($files|Where-Object {$_-cnotin $derived}|Sort-Object)
 if($p.schema-ne 1-or $m.schema-ne 1-or (Compare-Object -CaseSensitive $raw @($p.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($m.files.Keys|Sort-Object) @($p.files.Keys|Sort-Object))){throw 'Stack raw membership differs'}
 foreach($key in $p.files.Keys){if($m.files[$key]-cne $p.files[$key]-or (Get-FileHash -LiteralPath (Join-Path $root $key)).Hash-cne $p.files[$key]){throw 'Stack raw byte identity differs'}}
 foreach($key in $p.current_tools.Keys){$bytes=[IO.File]::ReadAllBytes((Join-Path $repo $key));if($p.current_tools[$key]-cnotin @(Get-Phase8IdentityHashes $bytes)){throw 'Stack current tool identity differs'}}
 $p
}
function Assert-Phase8StackNativeProducerPaths {
 param([string]$Target,[string]$Output,[string]$ProducerName)
 if($ProducerName-cnotin @('stack_cpu_profile','secondpass_cpu','consumer_native')){throw 'Native producer name differs'}
 $suffix='/producer/'+$ProducerName+'.exe'
 if(-not $Target.EndsWith($suffix,[StringComparison]::Ordinal)-or $Output-cne ('/o:'+$Target.Substring(0,$Target.Length-$suffix.Length)+'/profile.sleepy')){throw 'Native target/output path differs'}
}
function Read-Phase8StackNative {
 param([string]$Directory,$Capture,$Process,$Result,[string]$ProfilerHash,[ValidateSet('stack_cpu_profile','secondpass_cpu','consumer_native')][string]$ProducerName='stack_cpu_profile')
 $sampler=Get-Content (Join-Path $Directory sampler.json) -Raw|ConvertFrom-Json -AsHashtable
 if($sampler.exit_code-ne 0-or $Capture.profiler_sha256-cne $ProfilerHash-or $Capture.pdb_identity-cnotmatch '^[A-F0-9]{32}-[1-9][0-9]*$'-or $Capture.sample_seconds-ne 3-or $Capture.minimum_samples-ne 100-or [decimal]$Capture.minimum_tagged_seconds-ne 0.2D-or [decimal]$Capture.maximum_unresolved_fraction-ne 0.05D){throw 'Native sampler/producer/coverage identity differs'}
 $args=@($sampler.arguments);if($args.Count-ne 5-or $args[0]-cne ('/a:'+$Capture.pid)-or $args[2]-cne '/t:3'-or $args[3]-cne '/q'-or $args[4]-cne '/mt'){throw 'Native controlled PID/arguments differ'}
 if([decimal]$sampler.creation_100ns-lt [decimal]$Process.process_creation_100ns-or [decimal]$sampler.exit_100ns-gt [decimal]$Process.process_exit_100ns-or [decimal]$sampler.exit_100ns-le [decimal]$sampler.creation_100ns){throw 'Native sampler/target lifetimes differ'}
 $zip=[IO.Compression.ZipFile]::OpenRead((Join-Path $Directory profile.sleepy))
 try{
  if((Compare-Object -CaseSensitive @($zip.Entries.FullName|Sort-Object) @('Callstacks.txt','IPCounts.txt','Stats.txt','Symbols.txt','Version 0.90 required'))){throw 'Native profile parts/minidump differ'}
  foreach($e in $zip.Entries){$reader=[IO.StreamReader]::new($e.Open());try{$text=$reader.ReadToEnd();if($text-cne [IO.File]::ReadAllText((Join-Path $Directory $e.FullName))){throw 'Native extracted profile differs'}}finally{$reader.Dispose()}}
 }finally{$zip.Dispose()}
 $stats=[IO.File]::ReadAllLines((Join-Path $Directory Stats.txt))
 if($stats.Count-ne 4-or $stats[0]-cnotmatch '^Filename: (.+)$'){throw 'Native stats framing differs'};$target=$Matches[1].Replace('\','/')
 Assert-Phase8StackNativeProducerPaths $target $args[1].Replace('\','/') $ProducerName
 if($stats[1]-cnotmatch '^Duration: ([0-9.]+)$'){throw 'Native duration missing'};$duration=ConvertTo-Phase8StackWeight $Matches[1]
 if($duration-lt 2.5D-or $duration-gt 3.5D-or $stats[3]-cnotmatch '^Samples: ([0-9]+)$'-or [long]$Matches[1]-lt 100){throw 'Native sample/duration coverage differs'};$count=[long]$Matches[1]
 $s=Read-Phase8StackSamples ([IO.File]::ReadAllLines((Join-Path $Directory Symbols.txt))) ([IO.File]::ReadAllLines((Join-Path $Directory IPCounts.txt))) ([IO.File]::ReadAllLines((Join-Path $Directory Callstacks.txt))) $Capture.route $ProducerName
 if($s.work_weight-lt 0.2D-or $s.unresolved_weight-gt 0.05D*$s.work_weight){throw 'Native tag/unresolved coverage differs'}
 $base=[ulong]$Capture.module_base;$end=$base+[ulong]$Capture.module_size
 foreach($f in $s.symbols.Values|Where-Object module -CEQ $ProducerName){$address=[Convert]::ToUInt64($f.address.Substring(2),16);if($address-lt $base-or $address-ge $end){throw 'Native app address outside loaded module'}}
 [pscustomobject]@{variant=$Capture.variant;fixture=$Capture.fixture;route=$Capture.route;samples=$count;duration_seconds=$duration;total_seconds=$s.total_weight;tagged_seconds=$s.work_weight;other_seconds=$s.other_weight;growth_seconds=$s.growth_weight;heap_seconds=$s.heap_weight;copy_seconds=$s.copy_weight;unresolved_seconds=$s.unresolved_weight;rows=$s.rows;result=$Result}
}
function Read-Phase8StackArchive {
 param([string]$Directory,[string]$Repository)
 $p=Assert-Phase8StackInventory $Directory $Repository;$sourceCache=@{};$builds=@{}
 if($p.builds.Count-ne 14){throw 'Stack complete build coverage differs'}
 $lock=Get-FileHash (Join-Path $Directory Cargo.lock.snapshot)
 if($lock.Hash-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Stack lock authority differs'}
 foreach($entry in $p.builds){
  $b=Get-Content (Join-Path $Directory $entry.manifest) -Raw|ConvertFrom-Json -AsHashtable
  $commit=$p.runtimes[$entry.variant];if(-not $sourceCache.ContainsKey($commit)){$sourceCache[$commit]=Get-Phase8StackRuntimePins $Repository $commit};$pins=$sourceCache[$commit]
  $debug=[int]$entry.kind.StartsWith('symbol-',[StringComparison]::Ordinal)
  $features=if($entry.kind-ceq 'symbol-parse'){''}elseif($entry.kind-ceq 'symbol-constructor'){'constructor-profiling'}else{@(Get-Phase8OwnedPayloadFeatures $entry.kind)-join ','}
  if($b.schema-ne 1-or $b.variant-cne $entry.variant-or $b.kind-cne $entry.kind-or $b.controller_commit-cne $entry.controller_commit-or $b.runtime_commit-cne $commit-or $b.lock_sha256-cne $lock.Hash-or $b.debug-ne $debug-or $b.features-cne $features-or $b.binary_sha256-cnotmatch '^[A-F0-9]{64}$'-or ($debug-and $b.pdb_sha256-cnotmatch '^[A-F0-9]{64}$')){throw 'Stack frozen build identity/recipe differs'}
  if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Stack source inventory differs'};foreach($key in $pins.Keys){if($b.source_sha256[$key]-cne $pins[$key]){throw 'Stack Git source bytes differ'}}
  $null=Get-Phase8StackArtifact ([IO.File]::ReadAllLines((Join-Path $Directory $entry.artifact))) $entry.kind
  if($debug){$overlay=Read-Phase8GitBytes $Repository @('show',($b.controller_commit+':crates/mdedit-markdown/examples/stack_cpu_profile.rs')) 'Stack overlay unavailable';if($b.stack_overlay_sha256-cnotin @(Get-Phase8IdentityHashes $overlay)){throw 'Stack tagged source overlay differs'};$identity=Get-Content (Join-Path $Directory $entry.debug_identity) -Raw|ConvertFrom-Json;if($identity.binary_sha256-cne $b.binary_sha256-or $identity.pdb_sha256-cne $b.pdb_sha256-or $identity.identity-cnotmatch '^[A-F0-9]{32}-[1-9][0-9]*$'){throw 'Stack PE/PDB identity certificate differs'}}
  if($builds.ContainsKey($entry.id)){throw 'Duplicate stack build'};$builds[$entry.id]=$b
 }
 $results=@{};$observations=@();$native=@();$gitTools=@{};$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lives=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 $tools=Get-Content (Join-Path $Directory native-tools.json) -Raw|ConvertFrom-Json -AsHashtable
 foreach($a in $p.attempts){
  $d=Join-Path $Directory $a.directory;$c=Get-Content (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$process=Get-Content (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable;$b=$builds[$a.build]
  if(-not $ids.Add([string]$c.run_id)-or -not $lives.Add(($c.pid.ToString()+'/'+$process.process_creation_100ns))){throw 'Stack duplicate workload process/run'}
  if($c.variant-cne $a.variant-or $c.source_commit-cne $b.runtime_commit-or $c.binary_sha256-cne $b.binary_sha256-or $c.controller_commit-cne $a.controller_commit-or $c.fixture-cne $a.fixture-or $c.route-cne $a.route-or $c.kind-cne $b.kind){throw 'Stack capture/build/work identity differs'}
  if($a.status-ceq 'failed'){
   if($process.status-cne 'failed'-or $process.done-or -not $process.error){throw 'Stack retained failure relabeled'};continue
  }
  if($a.group-cne 'native'){
   if((Compare-Object -CaseSensitive @($c.tool_sha256.Keys|Sort-Object) @('scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/profile-phase8-stack-cpu.ps1'))){throw 'Stack producer tool membership differs'}
   foreach($key in $c.tool_sha256.Keys){$identity=$c.controller_commit+':'+$key;if(-not $gitTools.ContainsKey($identity)){$gitTools[$identity]=@(Get-Phase8IdentityHashes (Read-Phase8GitBytes $Repository @('show',$identity) 'Stack collector source unavailable'))};if($c.tool_sha256[$key]-cnotin $gitTools[$identity]){throw 'Stack original collector tool differs'}}
  }
  $r=Read-Phase8StackWorkload $d
  $r|Add-Member variant $c.variant;$results[$a.directory]=$r
  if($a.group-ceq 'native'){
   $entry=@($p.builds|Where-Object id -CEQ $a.build)[0];$identity=Get-Content (Join-Path $Directory $entry.debug_identity) -Raw|ConvertFrom-Json
   if($c.pdb_sha256-cne $b.pdb_sha256-or $c.build_controller_commit-cne $b.controller_commit-or $c.pdb_identity-cne $identity.identity){throw 'Native PDB/build controller differs'}
   $n=Read-Phase8StackNative $d $c $process $r $tools.files['sleepy/app/sleepy.exe'];$native+=@($n)
  }
  $observations+=@([pscustomobject]@{group=$a.group;directory=$a.directory;variant=$c.variant;fixture=$c.fixture;route=$c.route;mode=$r.mode;iterations=$r.iterations;user_ns=$r.user_ns;kernel_ns=$r.kernel_ns;process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;collector_elapsed_ns=$r.collector_elapsed_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;requests=$r.requests;bytes_allocated=$r.bytes_allocated;syntax_digest=$r.syntax_digest})
 }
 if($p.attempts.Count-ne 75-or $results.Count-ne 74-or $native.Count-ne 8){throw 'Stack complete attempt coverage differs'}
 Assert-Phase8StackNativeCoverage $native
 $recovered=@($p.attempts|Where-Object status -CEQ recovered)
 if($recovered.Count-ne 1){throw 'Stack recovered attempt coverage differs'}
 $recovery=Get-Content (Join-Path $Directory ($recovered[0].directory+'/recovery.json')) -Raw|ConvertFrom-Json
 if($recovery.recovered-isnot [bool]-or -not $recovery.recovered-or $recovery.target_exit-ne 0-or $recovery.profiler_exit-ne 0-or $recovery.samples-ne 1439){throw 'Stack postprocessing recovery differs'}
 $comparisons=@{};$deltas=@()
 foreach($g in 'reproduction','candidate-cpu'){
  $schedule=Import-Csv (Join-Path $Directory ($g+'/schedule.csv'));$r=@{}
  foreach($a in $p.attempts|Where-Object group -CEQ $g){$r[($a.directory.Substring($g.Length+1))]=$results[$a.directory]}
  $v=Get-Phase8StackCpuComparison $schedule $r -Baseline $(if($g-ceq 'reproduction'){'pre42'}else{'pr42'}) -Candidate $(if($g-ceq 'reproduction'){'pr42'}else{'candidate'});$comparisons[$g]=$v
  foreach($row in $v.deltas){$row|Add-Member group $g;$deltas+=@($row)}
 }
 $allocation=Get-Phase8StackAllocationComparison @($p.attempts|Where-Object group -CEQ candidate-allocation|ForEach-Object {$results[$_.directory]})
 foreach($row in $allocation.deltas){$row|Add-Member group candidate-allocation;$deltas+=@($row)}
 foreach($fixture in 'mixed-1mb','mixed-10mb'){foreach($route in 'parse','constructor'){
  $a=@($native|Where-Object {$_.fixture-ceq $fixture-and $_.route-ceq $route-and $_.variant-ceq 'pre42'})[0];$b=@($native|Where-Object {$_.fixture-ceq $fixture-and $_.route-ceq $route-and $_.variant-ceq 'pr42'})[0]
  foreach($metric in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes','total_seconds','tagged_seconds','other_seconds','growth_seconds','heap_seconds','copy_seconds','unresolved_seconds'){
   $av=[decimal]$(if($metric.EndsWith('_seconds')){$a.$metric}else{$a.result.$metric});$bv=[decimal]$(if($metric.EndsWith('_seconds')){$b.$metric}else{$b.result.$metric})
   $deltas+=@([pscustomobject]@{fixture=$fixture;cycle=0;metric=($route+'/'+$metric);baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null});group='native'})
  }
 }}
 $accepted=$comparisons['candidate-cpu'].cpu_accepted-and $allocation.accepted
 if($accepted-ne [bool]$p.candidate_accepted){throw 'Stack recorded candidate decision differs'}
 $hot=@(Get-Phase8StackHotRows $native)
 [pscustomobject]@{observations=$observations;native=@($native|Select-Object * -ExcludeProperty rows,result);hot=$hot;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0);verdict=[pscustomobject]@{schema=1;attempts=75;valid_workloads=74;native_profiles=8;retained_failures=1;recovered_postprocessing=1;candidate_accepted=$accepted;allocation_accepted=$allocation.accepted;cpu_gates=$comparisons['candidate-cpu'].gates;reproduction_gates=$comparisons.reproduction.gates;whole_editor_speedup_claim=$false}}
}
function Assert-Phase8StackNativeCoverage {
 param([object[]]$Rows)
 $expected=@(foreach($f in 'mixed-1mb','mixed-10mb'){foreach($r in 'parse','constructor'){foreach($v in 'pre42','pr42'){"$f/$r/$v"}}})
 $actual=@($Rows|ForEach-Object {"$($_.fixture)/$($_.route)/$($_.variant)"})
 if($actual.Count-ne 8-or @($actual|Sort-Object -Unique).Count-ne 8-or (Compare-Object -CaseSensitive @($expected|Sort-Object) @($actual|Sort-Object))){throw 'Native fixture/route/variant coverage differs'}
}
function Get-Phase8StackHotRows {
 param([object[]]$Native)
 foreach($n in $Native){
  $sums=[Collections.Generic.Dictionary[string,decimal]]::new([StringComparer]::Ordinal)
  foreach($row in $n.rows|Where-Object tagged){if(-not $sums.ContainsKey($row.top_name)){$sums[$row.top_name]=0D};$sums[$row.top_name]+=[decimal]$row.weight}
  $rows=[Collections.Generic.List[object]]::new()
  foreach($key in $sums.Keys){$rows.Add([pscustomobject]@{variant=$n.variant;fixture=$n.fixture;route=$n.route;name=$key;seconds=$sums[$key]})}
  $rows.Sort([Comparison[object]]{param($a,$b);$c=[decimal]::Compare($b.seconds,$a.seconds);if($c){$c}else{[StringComparer]::Ordinal.Compare($a.name,$b.name)}})
  $rows|Select-Object -First 10
 }
}
function Test-Phase8StackPublication {
 param([string]$Directory,[string]$Repository)
 $r=Read-Phase8StackArchive $Directory $Repository
 foreach($pair in @(@('observations.csv',$r.observations),@('native.csv',$r.native),@('native-hot.csv',$r.hot),@('deltas.csv',$r.deltas),@('increases.csv',$r.increases))){Assert-Phase8StackTable $pair[1] (Join-Path $Directory $pair[0])}
 Assert-Phase8StackVerdict $r.verdict (Join-Path $Directory verdict.json)
 "Stack CPU audit:75 workload attempts /74 valid /8 native profiles; candidate accepted=$($r.verdict.candidate_accepted); all $($r.increases.Count) positive deltas retained"
}
function Assert-Phase8StackJsonValue {
 param($Expected,[Text.Json.JsonElement]$Actual)
 if($null-eq $Expected){if($Actual.ValueKind-ne [Text.Json.JsonValueKind]::Null){throw 'Stack JSON null differs'};return}
 if($Expected-is [bool]){if($Actual.ValueKind-notin @([Text.Json.JsonValueKind]::True,[Text.Json.JsonValueKind]::False)-or $Actual.GetBoolean()-ne $Expected){throw 'Stack JSON boolean differs'};return}
 if($Expected-is [string]){if($Actual.ValueKind-ne [Text.Json.JsonValueKind]::String-or $Actual.GetString()-cne $Expected){throw 'Stack JSON string differs'};return}
 if($Expected-is [ValueType]){if($Actual.ValueKind-ne [Text.Json.JsonValueKind]::Number-or $Actual.GetDecimal()-ne [decimal]$Expected){throw 'Stack JSON exact decimal differs'};return}
 if($Expected-is [array]){
  if($Actual.ValueKind-ne [Text.Json.JsonValueKind]::Array-or $Actual.GetArrayLength()-ne $Expected.Count){throw 'Stack JSON array differs'}
  for($i=0;$i-lt $Expected.Count;$i++){Assert-Phase8StackJsonValue $Expected[$i] $Actual[$i]};return
 }
 if($Actual.ValueKind-ne [Text.Json.JsonValueKind]::Object){throw 'Stack JSON object differs'}
 $names=@($Actual.EnumerateObject()|ForEach-Object Name);$expectedNames=@($Expected.PSObject.Properties.Name)
 if($names.Count-ne $expectedNames.Count-or @($names|Sort-Object -Unique).Count-ne $names.Count-or (Compare-Object -CaseSensitive @($names|Sort-Object) @($expectedNames|Sort-Object))){throw 'Stack JSON duplicate/member differs'}
 foreach($name in $names){Assert-Phase8StackJsonValue $Expected.$name $Actual.GetProperty($name)}
}
function Assert-Phase8StackVerdict {
 param($Expected,[string]$Path)
 $doc=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($Path))
 try{Assert-Phase8StackJsonValue $Expected $doc.RootElement}finally{$doc.Dispose()}
}
function Assert-Phase8StackTable {
 param([object[]]$Expected,[string]$Path)
 # CSV represents a null percentage as an empty field. Compare decoded field
 # strings, retaining exact nonempty values, columns and row order.
 $actualRows=@(Import-Csv -LiteralPath $Path)
 if($actualRows.Count-ne $Expected.Count){throw 'Stack published table row count differs'}
 for($i=0;$i-lt $Expected.Count;$i++){
  $names=@($Expected[$i].PSObject.Properties.Name)
  if(($actualRows[$i].PSObject.Properties.Name-join ',')-cne ($names-join ',')){throw 'Stack published table columns differ'}
  foreach($name in $names){if([string]$actualRows[$i].$name-cne [string]$Expected[$i].$name){throw 'Stack published table value/order differs'}}
 }
}
