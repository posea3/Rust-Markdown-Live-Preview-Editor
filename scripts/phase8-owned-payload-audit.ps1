#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-owned-payload.ps1)
. (Join-Path $PSScriptRoot phase8-diagnostic-scratch.ps1)
function Get-Phase8OwnedPayloadJsonString {
 param([string]$Text,[string]$Name)
 $doc=[Text.Json.JsonDocument]::Parse($Text)
 try{$doc.RootElement.GetProperty($Name).GetString()}finally{$doc.Dispose()}
}
function ConvertFrom-Phase8OwnedPayloadInventory {
 param([string]$Text)
 $value=$Text|ConvertFrom-Json -AsHashtable;$doc=[Text.Json.JsonDocument]::Parse($Text)
 try{$i=0;foreach($attempt in $doc.RootElement.GetProperty('attempts').EnumerateArray()){foreach($name in 'started_utc','finished_utc'){$value.attempts[$i][$name]=$attempt.GetProperty($name).GetString()};$i++}}finally{$doc.Dispose()}
 $value
}
function Get-Phase8OwnedPayloadComparison {
 param([object[]]$Rows)
 $rows=@($Rows|Where-Object kind -CEQ parse-allocation);$reasons=[Collections.Generic.List[string]]::new()
 if($rows.Count-ne 18){throw 'Owned payload allocation pair membership differs'}
 foreach($fixture in @(Get-Phase8OwnedPayloadFixtures)){
  $a=@($rows|Where-Object {$_.fixture-ceq $fixture-and $_.policy-ceq 'baseline'})
  $b=@($rows|Where-Object {$_.fixture-ceq $fixture-and $_.policy-ceq 'optimized'})
  if($a.Count-ne 1-or $b.Count-ne 1-or $a[0].mode-cne 'allocation'-or $b[0].mode-cne 'allocation'-or $a[0].iterations-ne 1-or $b[0].iterations-ne 1){throw 'Owned payload allocation occurrence differs'}
  $a=$a[0];$b=$b[0]
  if($a.syntax_digest-cne $b.syntax_digest){$reasons.Add("$fixture semantics differ")}
  $strict=$fixture-cin @('metadata-scalars','deep-wide')
  if($b.requests-gt $a.requests-or ($strict-and $b.requests-ge $a.requests)){$reasons.Add("$fixture requests failed")}
  if($b.bytes_allocated-gt $a.bytes_allocated-or (($strict-or $fixture-ceq 'deep-single')-and $b.bytes_allocated-ge $a.bytes_allocated)){$reasons.Add("$fixture requested bytes failed")}
  if(-not $a.census-or -not $b.census){throw 'Owned payload census missing'}
  foreach($i in 3,6,7,8,10,11,12,13){if([string]$a.census.head[$i]-cne [string]$b.census.head[$i]){$reasons.Add("$fixture census values differ")}}
  foreach($i in 4,5,9){if([long]$b.census.head[$i]-gt [long]$a.census.head[$i]){$reasons.Add("$fixture metadata backing increased")}}
  $sides=@($a,$b)|ForEach-Object {($_.census.strings|ForEach-Object {($_[3..7]-join ',')})-join '|'}
  if($sides[0]-cne $sides[1]){$reasons.Add("$fixture public String census differs")}
  $slots=@($a,$b)|ForEach-Object {$sum=0L;foreach($c in $_.census.children){$sum+=[long]$c[6]};$sum}
  if($slots[1]-gt $slots[0]){$reasons.Add("$fixture child slots increased")}
 }
 [pscustomobject]@{accepted=($reasons.Count-eq 0);cpu_speedup_claim=$false;reasons=$reasons.ToArray()}
}
function Assert-Phase8OwnedPayloadLegacySamples {
 param([object[]]$Samples,[string]$Fixture)
 $expected=@('load/document','load/snapshot','load/parse','load/scan','load/blocks','load/delimiters','load/projection','edit/transaction','edit/snapshot','edit/parse','edit/scan','edit/blocks','edit/delimiters','edit/projection','edit/caret_stops')
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($Samples.Count-ne $expected.Count){throw 'Owned payload legacy stage count differs'}
 foreach($row in $Samples){$key=$row.phase+'/'+$row.stage;if($row.kind-cne 'sample'-or $row.sample-cne '0'-or $row.fixture-cne $Fixture-or $key-cnotin $expected-or -not $seen.Add($key)){throw 'Owned payload legacy stage identity differs'};$null=ConvertTo-Phase8EditCostNumber ([string]$row.ns)}
}
function Assert-Phase8OwnedPayloadInventory {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 if(-not $root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Owned payload archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Owned payload linked ancestor'};if($a.FullName-ceq $repo){$matched=$true;break}}
 if(-not $matched){throw 'Owned payload ancestor differs'}
 $all=@(Get-ChildItem -LiteralPath $root -Recurse -Force)
 if(@($all|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Owned payload linked child'}
 $policyFile=Join-Path $PSScriptRoot phase8-owned-payload-inventory.json
 if((Get-FileHash $policyFile).Hash-cne '6631F489384EDF07F16DF859DC552472DA3BA50430B9E9B0B735BB9F30FF8599'){throw 'Owned payload fixed inventory policy differs'}
 $policy=ConvertFrom-Phase8OwnedPayloadInventory (Get-Content $policyFile -Raw)
 $manifest=Get-Content (Join-Path $root raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 $files=@($all|Where-Object {-not $_.PSIsContainer}|ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')}|Where-Object {$_-cnotin @('README.md','raw.manifest.json','observations.csv','deltas.csv','regressions.csv','verdict.json')})
 if($policy.schema-ne 1-or $manifest.schema-ne 1-or $policy.attempts.Count-ne 126-or (Compare-Object -CaseSensitive @($files|Sort-Object) @($policy.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($manifest.files.Keys|Sort-Object) @($policy.files.Keys|Sort-Object))){throw 'Owned payload raw membership differs'}
 foreach($file in $policy.files.Keys){if($manifest.files[$file]-cne $policy.files[$file]-or (Get-FileHash -LiteralPath (Join-Path $root $file)).Hash-cne $policy.files[$file]){throw 'Owned payload raw identity differs'}}
 $policy
}
function Read-Phase8OwnedPayloadArchive {
 param([string]$Directory,[string]$Repository)
 $policy=Assert-Phase8OwnedPayloadInventory $Directory $Repository
 $results=[Collections.Generic.List[object]]::new();$observations=[Collections.Generic.List[object]]::new()
 $ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lives=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 $sourceCache=@{};$gitBytes=@{};$digests=@{};$lastExit=0L;$index=0
 foreach($side in 'baseline','candidate-a','optimized'){
  $runtimePolicy=if($side-ceq 'baseline'){'baseline'}else{'optimized'}
  $catalog=@(Import-Csv (Join-Path $Directory ($side+'/catalog.csv')))
  if($catalog.Count-ne 42){throw 'Owned payload schedule count differs'}
  $sources=[string]$policy.sources[$side];$buildRoot=Join-Path $Directory ('builds/'+$side)
  if(-not $sourceCache.ContainsKey($sources)){$sourceCache[$sources]=Get-Phase8EditCostSourcePins $Repository $sources}
  $env=Get-Content (Join-Path $buildRoot environment.json) -Raw|ConvertFrom-Json
  if($env.schema-ne 1-or $env.source_commit-cne $sources-or $env.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $env.rustc-cnotmatch 'rustc 1\.90\.0'-or $env.logical_processors-lt 1){throw 'Owned payload build environment differs'}
  if((Get-FileHash (Join-Path $buildRoot Cargo.lock.snapshot)).Hash-cne $env.lock_sha256){throw 'Owned payload lock snapshot differs'}
  foreach($kind in 'parse-cpu','parse-allocation','constructor-cpu','constructor-growth','legacy-normal','legacy-detail'){
   $b=Get-Content (Join-Path $buildRoot ($kind+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
   $legacy=$kind.StartsWith('legacy-',[StringComparison]::Ordinal)
   $features=if($legacy){if($kind-ceq 'legacy-detail'){'parse-allocation-profiling'}else{''}}else{@(Get-Phase8OwnedPayloadFeatures $kind)-join ','}
   $mode=if($kind-ceq 'parse-allocation'){'allocation'}elseif($kind-ceq 'constructor-growth'){'growth'}elseif($legacy){$kind.Substring(7)}else{'cpu'}
   $route=if($kind-ceq 'constructor-cpu'){'constructor'}elseif($kind-ceq 'constructor-growth'){'growth'}elseif($legacy){'load-edit'}else{'parse'}
   if($b.schema-ne 1-or $b.protocol-ne 1-or $b.kind-cne $kind-or $b.mode-cne $mode-or $b.route-cne $route-or $b.source_commit-cne $sources-or $b.features-cne $features-or $b.lock_sha256-cne $env.lock_sha256-or $b.binary_sha256-cnotmatch '^[A-F0-9]{64}$'-or $b.recipe_path-cne 'scripts/build-phase8-owned-payload.ps1'){throw 'Owned payload frozen producer identity differs'}
   $pins=$sourceCache[$sources]
   if(Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object)){throw 'Owned payload source membership differs'}
   foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Owned payload source pin differs'}}
   $gitKey=$sources+':'+$b.recipe_path;if(-not $gitBytes.ContainsKey($gitKey)){$gitBytes[$gitKey]=Read-Phase8GitBytes $Repository @('show',$gitKey) 'Owned payload recipe missing'}
   Assert-Phase8Identity $b.recipe_sha256 $gitBytes[$gitKey] 'Owned payload build recipe differs'
   if(Compare-Object -CaseSensitive @(Get-Phase8OwnedPayloadCollectors|Sort-Object) @($b.collector_sha256.Keys|Sort-Object)){throw 'Owned payload collector membership differs'}
   foreach($tool in $b.collector_sha256.Keys){$gitKey=$sources+':'+$tool;if(-not $gitBytes.ContainsKey($gitKey)){$gitBytes[$gitKey]=Read-Phase8GitBytes $Repository @('show',$gitKey) 'Owned payload collector missing'};Assert-Phase8Identity $b.collector_sha256[$tool] $gitBytes[$gitKey] 'Owned payload collector source differs';if($tool-cnotmatch 'owned-payload|owned-pipeline'){Assert-Phase8Identity $b.collector_sha256[$tool] ([IO.File]::ReadAllBytes((Join-Path $Repository $tool))) 'Owned payload current legacy extractor differs'}}
   $cargo=[IO.File]::ReadAllLines((Join-Path $buildRoot ($kind+'-cargo.jsonl')))
   $null=if($legacy){Get-Phase8ParserStorageArtifact $cargo $mode}else{Get-Phase8OwnedPayloadArtifact $cargo $kind}
   $fixtures=if($kind.StartsWith('constructor-',[StringComparison]::Ordinal)){@('mixed-1mb','metadata-dense','single-line')}else{@(Get-Phase8OwnedPayloadFixtures)}
   foreach($fixture in $fixtures){
    $row=$catalog[$index%42];$name=$kind+'-'+$fixture;$relative=$side+'/'+$name;$dir=Join-Path $Directory $relative;$expected=$policy.attempts[$index]
    foreach($field in 'directory','kind','fixture','policy','source_commit','binary_sha256','run_id','started_utc','finished_utc','status','error'){if([string]$row.$field-cne [string]$expected.$field){throw 'Owned payload ordered attempt identity differs'}}
    if($row.directory-cne $name-or $row.kind-cne $kind-or $row.fixture-cne $fixture-or $row.policy-cne $runtimePolicy-or $row.source_commit-cne $sources-or $row.binary_sha256-cne $b.binary_sha256-or $row.status-cne 'completed'){throw 'Owned payload scheduled outcome differs'}
    $begin=[DateTimeOffset]::Parse($row.started_utc,[Globalization.CultureInfo]::InvariantCulture);$finish=[DateTimeOffset]::Parse($row.finished_utc,[Globalization.CultureInfo]::InvariantCulture)
    if($finish-le $begin){throw 'Owned payload attempt wall order differs'}
    if($legacy){
     $p=@(Import-Csv (Join-Path $dir processes.csv))
     if($p.Count-ne 1-or $p[0].fixture-cne $fixture-or $p[0].status-cne 'completed'-or $p[0].exit_code-ne '0'-or $p[0].samples_requested-ne '1'-or $p[0].warmups-ne '0'-or $p[0].timeout_seconds-ne '90'-or $p[0].max_working_set_bytes-ne '1500000000'-or $p[0].layout-cne 'False'-or $p[0].source_visible-cne 'False'-or [long]$p[0].observed_peak_working_set_bytes-le 0-or [long]$p[0].observed_peak_working_set_bytes-gt 1500000000){throw 'Owned payload legacy guard/outcome differs'}
     $timings=@(Import-Csv (Join-Path $dir ($fixture+'.csv')))
     foreach($stage in 'allocation_counter','allocation_detail'){$v=@($timings|Where-Object {$_.kind-ceq 'meta-setup'-and $_.stage-ceq $stage});if($v.Count-ne 1-or $v[0].items-cne $(if($mode-ceq 'detail'){'1'}else{'0'})){throw 'Owned payload legacy counter/detail mode differs'}}
     $sample=@($timings|Where-Object kind -CEQ sample)
     Assert-Phase8OwnedPayloadLegacySamples $sample $fixture
     foreach($t in $sample){$observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope=($t.phase+'/'+$t.stage);metric='wall_ns';value=[long]$t.ns})}
     $observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope='process';metric='observed_peak_working_set_bytes';value=[long]$p[0].observed_peak_working_set_bytes})
     $legacyElapsed=[decimal]::Parse($p[0].elapsed_ms,[Globalization.CultureInfo]::InvariantCulture)
     if($legacyElapsed-le 0){throw 'Owned payload legacy collector elapsed differs'}
     $observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope='collector';metric='collector_elapsed_ns';value=[long]($legacyElapsed*1000000)})
     if($mode-ceq 'detail'){
      Invoke-Phase8DiagnosticScratch $Repository (Join-Path $Repository target/phase8-audit-scratch/owned-payload) {param($scratch)
       foreach($file in 'processes.csv',($fixture+'.csv'),($fixture+'.stages.log')){Copy-Item -LiteralPath (Join-Path $dir $file) -Destination $scratch}
       foreach($extract in 'allocations','init-allocations','ownership','builder','storage'){& (Join-Path $PSScriptRoot ('extract-phase8-'+$extract+'.ps1')) -Directory $scratch|Out-Null}
       foreach($file in Get-ChildItem -LiteralPath $scratch -File|Where-Object {$_.Extension-ceq '.csv'-and $_.Name-cnotin @('processes.csv',($fixture+'.csv'))}){
        $actual=@(Import-Csv $file.FullName|ConvertTo-Csv -NoTypeInformation);$expectedRows=@(Import-Csv (Join-Path $dir $file.Name)|ConvertTo-Csv -NoTypeInformation)
        if($actual.Count-ne $expectedRows.Count-or (Compare-Object -CaseSensitive $actual $expectedRows)){throw 'Owned payload detailed re-extraction differs'}
       }
      }
      foreach($t in Import-Csv (Join-Path $dir ownership-summary.csv)){$observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope=('conversion/'+$t.phase+'/'+$t.field+'/'+$t.representation);metric=$t.metric;value=[long]$t.median})}
      foreach($t in Import-Csv (Join-Path $dir allocation-parse.csv)|Where-Object {$_.kind-ceq 'sample'}){foreach($metric in 'allocations','reallocations','bytes_allocated'){$observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope=('parse-attribution/'+$t.phase+'/'+$t.stage);metric=$metric;value=[long]$t.$metric})}}
     }
    }else{
     $captureText=Get-Content (Join-Path $dir capture.json) -Raw;$m=$captureText|ConvertFrom-Json -AsHashtable;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
     $n=if($kind-ceq 'parse-cpu'){16}elseif($kind-ceq 'constructor-cpu'){32}else{1}
     if($m.kind-cne $kind-or $m.mode-cne $mode-or $m.route-cne $route-or $m.policy-cne $runtimePolicy-or $m.fixture-cne $fixture-or $m.iterations-ne $n-or $m.source_commit-cne $sources-or $m.binary_sha256-cne $b.binary_sha256-or $m.run_id-cne $row.run_id-or -not $ids.Add($m.run_id)-or -not $lives.Add(([string]$p.pid+'|'+$p.process_creation_100ns))){throw 'Owned payload actual producer/run differs'}
     $tools=@('scripts/profile-phase8-owned-payload.ps1','scripts/phase8-owned-payload.ps1')
     if(Compare-Object -CaseSensitive @($m.tool_sha256.Keys|Sort-Object) @($tools|Sort-Object)){throw 'Owned payload capture tool membership differs'}
     foreach($tool in $tools){Assert-Phase8Identity $m.tool_sha256[$tool] $gitBytes[($sources+':'+$tool)] 'Owned payload capture tool differs'}
     $r=Read-Phase8OwnedPayload ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) $m @(Import-Csv (Join-Path $dir cpu.csv)) $p
     $captureStarted=[DateTimeOffset]::Parse((Get-Phase8OwnedPayloadJsonString $captureText started_utc),[Globalization.CultureInfo]::InvariantCulture).ToFileTime()
     if([long]$p.process_creation_100ns-lt $lastExit-or $captureStarted-gt [long]$p.process_creation_100ns){throw 'Owned payload reused/overlapping lifetime'};$lastExit=[long]$p.process_exit_100ns
     if($digests.ContainsKey($fixture)-and $digests[$fixture]-cne $r.syntax_digest){throw 'Owned payload cross-mode/policy syntax differs'};$digests[$fixture]=$r.syntax_digest
     $r|Add-Member kind $kind;$r|Add-Member experiment $side;$results.Add($r)
     foreach($metric in 'work_wall_ns','user_ns','kernel_ns','process_ns','requests','bytes_allocated','observed_peak_working_set_bytes'){$observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope=('batch'+$n);metric=$metric;value=[long]$r.$metric})}
     $observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope='collector';metric='collector_elapsed_ns';value=[long]$r.collector_elapsed_ns})
     if($r.census){
      $h=$r.census.head;$fields=@('nodes','metadata_boxes','metadata_bytes','node_bytes','enum_bytes','max_depth','metadata_vector_bytes','private_inline_fields','private_heap_fields','private_inline_bytes','private_heap_bytes')
      for($j=0;$j-lt $fields.Count;$j++){$observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope='live-census';metric=$fields[$j];value=[long]$h[3+$j]})}
      $live=[long]$h[5]+[long]$h[9]+[long]$h[13]
      foreach($s in $r.census.strings){foreach($j in 4..7){$observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope=('public-String/'+$s[3]);metric=@('fields','nonempty','bytes','capacity')[$j-4];value=[long]$s[$j]})};$live+=[long]$s[7]}
      foreach($c in $r.census.children){foreach($j in 4..8){$observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope=('child-depth/'+$c[3]);metric=@('nodes','elements','slots','single','wide')[$j-4];value=[long]$c[$j]})};$live+=[long]$c[6]*48}
      if($live-gt $r.bytes_allocated){throw 'Owned payload live backing exceeds requested bytes'}
     }
     if($r.growth){$names=@('node_bytes','initial_capacity','final_capacity','nodes','growth_calls','address_changes','live_nodes_at_growth','relocated_live_bytes_bound','requested_capacity_bytes','initial_wall_ns','growth_operation_wall_ns','overflowed','reserve_call_wall_ns','push_call_wall_ns');for($j=0;$j-lt $names.Count;$j++){$observations.Add([pscustomobject][ordered]@{policy=$side;kind=$kind;fixture=$fixture;scope='growth';metric=$names[$j];value=[long]$r.growth[3+$j]})}}
    }
    $index++
   }
  }
 }
 if($index-ne 126-or $results.Count-ne 72-or $ids.Count-ne 72-or $digests.Count-ne 9){throw 'Owned payload complete schedule differs'}
 $initial=@(Import-Csv (Join-Path $Directory baseline/catalog.initial-failed.csv))
 if($initial.Count-ne 25-or $initial[-1].status-cne 'failed'-or $initial[-1].error-cne 'Missing/calibration-incompatible allocation mode'-or $initial[-1].directory-cne 'legacy-normal-mixed-10kb'){throw 'Owned payload recovered collector failure missing'}
 $comparison=Get-Phase8OwnedPayloadComparison @($results|Where-Object experiment -CNE candidate-a)
 $rejected=Get-Phase8OwnedPayloadComparison @($results|Where-Object experiment -CNE optimized)
 if($rejected.accepted-or @($rejected.reasons).Count-ne 1-or $rejected.reasons[0]-cne 'deep-wide requested bytes failed'){throw 'Owned payload rejected candidate admission changed'}
 [pscustomobject]@{results=$results.ToArray();observations=$observations.ToArray();verdict=$comparison;rejected=$rejected;attempts=$index;raw_files=$policy.files.Count}
}
function Get-Phase8OwnedPayloadDeltas {
 param([object[]]$Observations)
 $before=@{};$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($r in $Observations|Where-Object policy -CEQ baseline){$key=@($r.kind,$r.fixture,$r.scope,$r.metric)-join '|';if($before.ContainsKey($key)){throw 'Owned payload duplicate baseline observation'};$before[$key]=$r}
 foreach($r in $Observations|Where-Object policy -CNE baseline){$key=@($r.kind,$r.fixture,$r.scope,$r.metric)-join '|';if($r.policy-cnotin @('candidate-a','optimized')-or -not $before.ContainsKey($key)-or -not $seen.Add(($r.policy+'|'+$key))){throw 'Owned payload paired observation differs'};$a=[long]$before[$key].value;$b=[long]$r.value
  [pscustomobject][ordered]@{candidate=$r.policy;kind=$r.kind;fixture=$r.fixture;scope=$r.scope;metric=$r.metric;baseline=$a;optimized=$b;delta=$b-$a}
 }
 if($seen.Count-ne $before.Count*2){throw 'Owned payload paired observation omitted'}
}
function Assert-Phase8OwnedPayloadTable {
 param([object[]]$Expected,[string]$Path)
 $actual=@(Import-Csv -LiteralPath $Path|ConvertTo-Csv -NoTypeInformation);$rows=@($Expected|ConvertTo-Csv -NoTypeInformation)
 if($actual.Count-ne $rows.Count-or (Compare-Object -CaseSensitive $actual $rows)){throw 'Owned payload published observation table differs'}
}
function Get-Phase8OwnedPayloadRegressions {
 param([object[]]$Deltas)
 $costs=@('user_ns','kernel_ns','process_ns','collector_elapsed_ns','work_wall_ns','wall_ns','observed_peak_working_set_bytes','initial_wall_ns','growth_operation_wall_ns','reserve_call_wall_ns','push_call_wall_ns','allocations','reallocations','requests','bytes_allocated')
 $Deltas|Where-Object {$_.metric-cin $costs-and $_.delta-gt 0}
}
function Test-Phase8OwnedPayloadPublication {
 param([string]$Directory,[string]$Repository)
 $r=Read-Phase8OwnedPayloadArchive $Directory $Repository
 $deltas=@(Get-Phase8OwnedPayloadDeltas $r.observations)
 foreach($table in 'observations','deltas','regressions'){
  $expected=if($table-ceq 'observations'){@($r.observations)}elseif($table-ceq 'deltas'){$deltas}else{@(Get-Phase8OwnedPayloadRegressions $deltas)}
  Assert-Phase8OwnedPayloadTable $expected (Join-Path $Directory ($table+'.csv'))
 }
 $v=Get-Content (Join-Path $Directory verdict.json) -Raw|ConvertFrom-Json
 if(-not $r.verdict.accepted-or $v.accepted-isnot [bool]-or -not $v.accepted-or $v.cpu_speedup_claim-isnot [bool]-or $v.cpu_speedup_claim-or $v.attempts-ne 126-or $v.rejected_candidates-ne 1-or $v.recovered_postprocessing_errors-ne 1){throw 'Owned payload publication verdict differs'}
 "Owned payload audit:126 retained processes /$($r.raw_files) raw files; final allocation accepted; rejectedA remains rejected; CPU speedup claim=False; one collector error retained/recovered without rerun"
}
