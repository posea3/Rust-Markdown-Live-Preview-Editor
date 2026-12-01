#Requires -Version 7.3
param([string]$Directory=$PSScriptRoot,[string]$Repository=([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))))
$ErrorActionPreference='Stop'
$aggregateFiles=@('verification.json','comparison.csv','process-observations.csv','diagnostic-gaps.csv','constructor-summary.csv')
foreach($file in $aggregateFiles){$path=Join-Path $Directory $file;if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
. (Join-Path $Repository 'scripts/phase8-parse-latency-models.ps1')
. (Join-Path $Repository 'scripts/phase8-parse-latency-identities.ps1')
. (Join-Path $Repository 'scripts/phase8-csv-records.ps1')
. (Join-Path $Repository 'scripts/phase8-constructor-latency.ps1')
$validation=Get-Content (Join-Path $Directory 'validation.json') -Raw|ConvertFrom-Json -AsHashtable
$tools=@(Get-Phase8LatencyToolFiles)
if((Compare-Object @($tools|Sort-Object) @($validation.tool_sha256.Keys|Sort-Object))){throw 'Latency tool identity differs: inventory'}
foreach($tool in $tools){Assert-Phase8Identity $validation.tool_sha256[$tool] ([IO.File]::ReadAllBytes((Join-Path $Repository $tool))) "Latency tool identity differs: $tool"}
$environment=@{};foreach($name in @('factorial','inline','outline','cgu1','output')){$environment[$name]=Get-Content (Join-Path $Directory "environment-$name.json") -Raw|ConvertFrom-Json -AsHashtable}
$base=$environment.factorial
if($base.reference_syntax_commit-cne '3c9a07168e31936a8b921dcb9b7ba63405edc9aa'){throw 'Reference syntax revision differs'}
$sources=Test-Phase8LatencySource $Directory $Repository $base;$sourcePins=$sources.source_pins;$utf8=[Text.UTF8Encoding]::new($false,$true)
foreach($name in @('inline','outline','cgu1')){
 $e=$environment[$name]
 if($e.source_commit-cne $base.source_commit-or $e.source_path-cne $base.source_path){throw 'Candidate source path/revision differs'}
 $policy=if($name-ceq 'cgu1'){'current'}else{$name}
 Assert-Phase8Identity $e.syntax_sha256 ($utf8.GetBytes((Get-Phase8LatencySyntax $sources.current $sources.old $policy))) 'Candidate syntax source differs';$sourcePins++
}
Assert-Phase8Identity $environment.outline.syntax_sha256 ([IO.File]::ReadAllBytes((Join-Path $Directory 'syntax-outline.rs'))) 'Outlined source artifact differs';$sourcePins++
$cargo=$utf8.GetString($sources.tree['Cargo.toml']).Replace("`r`n","`n")+"`n[profile.release.package.mdedit-markdown]`ncodegen-units = 1`n"
Assert-Phase8Identity $environment.cgu1.cargo_sha256 ($utf8.GetBytes($cargo)) 'Candidate Cargo profile differs';$sourcePins++
$outputTree=Get-Phase8LatencyGitTree $Repository $environment.output.source_commit
if($validation.constructor_source_commit-cne $environment.output.source_commit){throw 'Constructor source identity differs: revision'}
Assert-Phase8Identity $validation.constructor_source_sha256 $outputTree['crates/mdedit-markdown/src/pulldown/latency_kernel_tests.rs'] 'Constructor source identity differs';$sourcePins++
$constructor=Read-Phase8ConstructorLatency -Text ([IO.File]::ReadAllText((Join-Path $Directory 'constructor-kernel.log')))
if((Get-FileHash -LiteralPath (Join-Path $Directory 'constructor-kernel.log')).Hash-cne $validation.constructor_log_sha256){throw 'Constructor log identity differs'}
if($environment.output.source_path-cne $base.source_path){throw 'Output experiment source path differs'}
Assert-Phase8Identity $environment.output.harness_sha256 $outputTree['crates/mdedit-markdown/examples/parse_latency.rs'] 'Output harness source differs';$sourcePins++
foreach($file in @('Cargo.toml','crates/mdedit-markdown/src/syntax.rs')){if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($outputTree[$file]))-cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($sources.tree[$file]))){throw 'Output experiment changed product storage/profile'};$sourcePins++}
$cohorts=@(Import-Csv (Join-Path $Directory 'cohorts.csv'));Assert-Phase8LatencySchedule $cohorts
$unaccepted=Get-Content (Join-Path $Directory 'unaccepted.json') -Raw|ConvertFrom-Json
if($unaccepted.cohort-cne 'pinned-stage-0-outline'-or $unaccepted.accepted-ne $false){throw 'Unexpected unaccepted trial declaration'}
$expectedDirs=@($cohorts.cohort)+@($unaccepted.cohort);$actualDirs=@(Get-ChildItem -LiteralPath $Directory -Directory|Select-Object -ExpandProperty Name)
if(Compare-Object @($expectedDirs|Sort-Object) @($actualDirs|Sort-Object)){throw 'Latency raw directory membership differs'}
$rawManifest=Join-Path $Directory 'raw-captures.csv'
if((Get-FileHash -LiteralPath $rawManifest).Hash-cne $validation.raw_capture_manifest_sha256){throw 'Raw capture manifest identity differs'}
$rawPins=@(Import-Csv -LiteralPath $rawManifest);$expectedRaw=[Collections.Generic.List[object]]::new()
foreach($capture in (@($cohorts)+@([pscustomobject]@{cohort=$unaccepted.cohort;kind='kernel'}))){
 $files=if($capture.kind-ceq 'kernel'){@('kernel.csv','kernel.log','process.csv')}else{@('mixed-1mb.csv','mixed-1mb.stages.log','processes.csv')}
 foreach($file in $files){$expectedRaw.Add([pscustomobject]@{cohort=$capture.cohort;file=$file})}
}
if($rawPins.Count-ne $expectedRaw.Count){throw 'Raw capture membership differs'}
$rawIndex=@{}
for($index=0;$index-lt $expectedRaw.Count;$index++){
 $pin=$rawPins[$index];$expected=$expectedRaw[$index]
 if($pin.cohort-cne $expected.cohort-or $pin.file-cne $expected.file-or $pin.sha256-cnotmatch '^[A-F0-9]{64}$'){throw 'Raw capture membership/order differs'}
 $rawIndex[($pin.cohort+'/'+$pin.file)]=$pin.sha256
}
function Assert-LatencyRawCapture($cohort,$file){
 $key=$cohort+'/'+$file;$hash=(Get-FileHash -LiteralPath (Join-Path $Directory $key)).Hash
 if($hash-cne $rawIndex[$key]){throw "Raw capture identity differs: $key"}
}
# Verify the excluded bytes before considering its expected collector failure.
foreach($file in @('kernel.csv','kernel.log','process.csv')){Assert-LatencyRawCapture $unaccepted.cohort $file}
$rejected=$null;try{& (Join-Path $Repository 'scripts/extract-phase8-parse-latency.ps1') -Directory (Join-Path $Directory $unaccepted.cohort)|Out-Null}catch{$rejected=$_.Exception.Message}
if($null-eq $rejected-or $rejected-notlike '*Affinity not proven before measured samples*'){throw 'Unaccepted affinity trial was promoted or changed'}
if(Test-Path (Join-Path $Directory ($unaccepted.cohort+'/latency-summary.csv'))){throw 'Unaccepted trial has complete summary'}
$identities=@{};$gold=@{};$summary=@();$processRows=@();$stageGaps=@();$kernelCount=0;$pipelineCount=0;$samples=0;$warmups=0;$pipelineFrames=0;$pipelineMetadata=@{}
function Read-LatencyPipeline($Directory,$Fixture,$Process){
 $elapsed=0.0;$peak=0UL
 if(-not [double]::TryParse($Process.elapsed_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$elapsed)-or -not [double]::IsFinite($elapsed)-or $elapsed-le 0-or $elapsed-gt 90000-or $Process.observed_peak_working_set_bytes-cnotmatch '^[0-9]+$'-or -not [UInt64]::TryParse($Process.observed_peak_working_set_bytes,[ref]$peak)-or $peak-eq 0-or $peak-gt 1500000000){throw 'Pipeline observed guard differs'}
 $raw=Read-Phase8Csv -LiteralPath (Join-Path $Directory ($Fixture+'.csv')) -Interrupted $false
 $records=@($raw.Rows)
 $expected=[Collections.Generic.List[string]]::new()
 foreach($stage in @('schema_version','source_bytes','source_chars','allocation_counter','allocation_detail')){$expected.Add("$Fixture|meta-setup|0|setup|$stage")}
 $refresh=@('snapshot','parse','@syntax_digest_hi','@syntax_digest_lo','scan','@issues_count','@scan_digest_hi','@scan_digest_lo','blocks','delimiters','projection','@projection_digest_hi','@projection_digest_lo','@blocks_count','@matches_count','@delimiters_count','@widgets_count','@projected_bytes','@concealed_ranges','@visible_spans','@raw_fallback')
 foreach($kind in @('warmup','sample')){
  $count=if($kind-ceq 'warmup'){1}else{5}
  for($sample=0;$sample-lt $count;$sample++){
   foreach($phase in @('load','edit')){
    $stages=if($phase-ceq 'load'){@('document')+$refresh}else{@('transaction')+$refresh+@('caret_stops','@caret_count')}
    foreach($stage in $stages){$rowKind=$kind;if($stage.StartsWith('@')){$rowKind='meta-'+$kind;$stage=$stage.Substring(1)};$expected.Add("$Fixture|$rowKind|$sample|$phase|$stage")}
   }
  }
 }
 if($records.Count-ne $expected.Count){throw 'Pipeline row membership differs'}
 if(($records[0].PSObject.Properties.Name-join '|')-cne 'fixture|kind|sample|phase|stage|ns|items'){throw 'Pipeline row membership/schema differs'}
 $timed=[Collections.Generic.List[object]]::new();$sum=[decimal]0
 for($index=0;$index-lt $records.Count;$index++){
  $r=$records[$index]
  if($r.fixture-cne $Fixture){throw 'Pipeline row identity differs'}
  if((@($r.fixture,$r.kind,$r.sample,$r.phase,$r.stage)-join '|')-cne $expected[$index]){throw 'Pipeline row order/identity differs'}
  foreach($field in @('ns','items')){$value=0UL;if($r.$field-cnotmatch '^[0-9]+$'-or -not [UInt64]::TryParse($r.$field,[ref]$value)){throw 'Pipeline numeric field differs'}}
  if($r.kind.StartsWith('meta-')){
   if($r.ns-cne '0'-or ($r.stage-cmatch '_digest_(hi|lo)$'-and [UInt64]$r.items-gt [UInt32]::MaxValue)){throw 'Pipeline numeric metadata differs'}
  }else{
   if($r.items-cne '0'){throw 'Pipeline numeric timing payload differs'}
   $timed.Add($r);$sum+=[decimal]$r.ns
  }
 }
 $setupValues=@('2','1000000','969830','0','0')
 for($index=0;$index-lt $setupValues.Count;$index++){if($records[$index].items-cne $setupValues[$index]){throw 'Pipeline setup differs'}}
 # The runner rounds elapsed milliseconds to one decimal place.
 if($sum-gt ([decimal]$elapsed*1000000+100000)){throw 'Pipeline observed guard: intervals exceed process wall'}
 $text=[IO.File]::ReadAllText((Join-Path $Directory ($Fixture+'.stages.log')))
 if(-not $text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'Pipeline stage stream has unconfirmed tail'}
 $text=$text.Replace("`r`n","`n");$markers=@($text.Substring(0,$text.Length-1)-split "`n")
 if($markers.Count-ne $timed.Count+1-or $markers[-1]-cne "complete,$Fixture"){throw 'Pipeline stage stream membership differs'}
 for($index=0;$index-lt $timed.Count;$index++){
  $r=$timed[$index];$expectedMarker=@('begin',$r.fixture,$r.kind,$r.sample,$r.phase,$r.stage)-join ','
  if($markers[$index]-cne $expectedMarker){throw 'Pipeline stage stream order/identity differs'}
 }
 if($Process.last_stage-cne $markers[-2]){throw 'Pipeline stage stream/process boundary differs'}
 $summaries=@((Read-Phase8Csv -LiteralPath (Join-Path $Directory 'summary.csv') -Interrupted $false).Rows)
 $groups=@($timed|Where-Object kind -CEQ sample|Group-Object fixture,phase,stage)
 if($summaries.Count-ne $groups.Count){throw 'Pipeline summary membership differs'}
 $summaryIndex=@{}
 foreach($s in $summaries){
  $key=@($s.fixture,$s.phase,$s.stage)-join '|'
  if($summaryIndex.ContainsKey($key)-or $s.fixture-cne $Fixture-or $s.completed_samples-cne '5'){throw 'Pipeline summary identity/count differs'}
  foreach($field in @('min_ms','median_ms','max_ms')){$value=0.0;if(-not [double]::TryParse($s.$field,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$value)-or -not [double]::IsFinite($value)-or $value-lt 0){throw 'Pipeline summary numeric field differs'}}
  $summaryIndex[$key]=$s
 }
 foreach($group in $groups){
  $r=$group.Group[0];$key=@($r.fixture,$r.phase,$r.stage)-join '|'
  if(-not $summaryIndex.ContainsKey($key)){throw 'Pipeline summary identity differs'}
  $s=$summaryIndex[$key];$values=@($group.Group|ForEach-Object {[double]$_.ns/1000000}|Sort-Object)
  if($values.Count-ne 5-or [Math]::Abs([double]$s.min_ms-$values[0])-gt 1e-8-or [Math]::Abs([double]$s.median_ms-$values[2])-gt 1e-8-or [Math]::Abs([double]$s.max_ms-$values[-1])-gt 1e-8){throw 'Pipeline summary differs from raw samples'}
 }
 return $records
}

function Binary($row){
 $role=if($row.kind-ceq 'pipeline'){'pipeline'}else{$row.role}
 if($row.experiment-ceq 'factorial'){return $base.policies[$row.policy].binaries[$role]}
 if($row.experiment-ceq 'output'){return $environment.output.binary}
 if($row.policy-ceq 'baseline'){return $base.policies.current.binaries[$role]}
 $name=if($row.policy-ceq 'outline'){'outline'}elseif($row.policy-ceq 'cgu1'){'cgu1'}else{'inline'}
 return $environment[$name].binaries[$role]
}
foreach($row in $cohorts){
 $dir=Join-Path $Directory $row.cohort;$binary=Binary $row
 if($row.binary_sha256-cne $binary.sha256-or $row.binary_sha256-cnotmatch '^[A-F0-9]{64}$'){throw 'Latency binary provenance differs'}
 if($row.kind-ceq 'kernel'){
  & (Join-Path $Repository 'scripts/extract-phase8-parse-latency.ps1') -Directory $dir|Out-Null
  $p=@(Import-Csv (Join-Path $dir 'process.csv'))[0]
  if($p.fixture-cne $row.fixture-or $p.role-cne $row.role-or $p.samples-cne $row.samples-or $p.warmups-cne $row.warmups-or $p.binary_sha256-cne $binary.sha256-or $p.timeout_seconds-cne '90'-or $p.max_working_set_bytes-cne '1500000000'){throw 'Latency process provenance differs'}
  if([long]$p.observed_peak_working_set_bytes-le 0-or [long]$p.observed_peak_working_set_bytes-gt 1500000000){throw 'Latency process working-set guard differs'}
  $needsPin=$row.experiment-in @('pinned','cgu1','output')
  if($needsPin){if($p.affinity_mask-cne '8'-or $p.observed_affinity_mask-cne '8'){throw 'Latency affinity protocol differs'}}elseif($p.affinity_mask-notin @($null,'','0')){throw 'Unexpected latency affinity'}
  if($row.experiment-in @('cgu1','output')-and $p.affinity_mode-cne 'inherited'){throw 'Missing inherited affinity'}
  $id=Get-Content (Join-Path $dir 'latency-identity.json') -Raw|ConvertFrom-Json
  if($row.experiment-ceq 'output'){if($id.output_mode-cne $row.policy){throw 'Output experiment mode differs'}}elseif($id.output_mode-cne 'between'){throw 'Legacy output mode differs'}
  if($gold.ContainsKey($row.fixture)){Assert-Phase8LatencyIdentity $gold[$row.fixture] $id}else{$gold[$row.fixture]=$id};$identities[$row.cohort]=$id
  foreach($s in (Import-Csv (Join-Path $dir 'latency-summary.csv'))){$summary+=[pscustomobject]@{cohort=$row.cohort;experiment=$row.experiment;policy=$row.policy;role=$row.role;fixture=$row.fixture;block=$row.block;position=$row.position;stage=$s.stage;samples=$s.samples;min_ns=$s.min_ns;median_ns=$s.median_ns;max_ns=$s.max_ns}}
  $sampleRows=@(Import-Csv (Join-Path $dir 'latency-timings.csv')|Where-Object kind -CEQ sample);$sampleWall=[decimal]0
  foreach($t in $sampleRows){$sampleWall+=[decimal]$t.parse_ns+[decimal]$t.drop_ns;if($row.role-ceq 'stage'){$stageGaps+=[pscustomobject]@{cohort=$row.cohort;sample=$t.sample;outside_inner_ns=([long]$t.parse_ns-[long]$t.total)}}}
  $bound=Get-Phase8LatencyWaitBound $sampleWall $p.cpu_ms ($p.cpu_complete-ceq 'True')
  $processRows+=[pscustomobject]@{cohort=$row.cohort;cpu_ms=$p.cpu_ms;cpu_complete=$p.cpu_complete;wall_ms=$p.elapsed_ms;sample_wall_ms=($sampleWall/1000000);counter_relative_wait_lower_ms=$bound;peak_working_set_bytes=$p.observed_peak_working_set_bytes;affinity=$p.affinity_mask}
  $kernelCount++;$samples+=[int]$row.samples;$warmups+=[int]$row.warmups
 }else{
  $p=@(Import-Csv (Join-Path $dir 'processes.csv'));if($p.Count-ne 1-or $p[0].fixture-cne 'mixed-1mb'-or $p[0].status-cne 'completed'-or $p[0].exit_code-cne '0'-or $p[0].layout-cne 'False'-or $p[0].source_visible-cne 'False'-or $p[0].samples_requested-cne '5'-or $p[0].warmups-cne '1'-or $p[0].timeout_seconds-cne '90'-or $p[0].max_working_set_bytes-cne '1500000000'){throw 'Pipeline guard/protocol differs'}
   $records=@(Read-LatencyPipeline $dir $row.fixture $p[0])
  if(@($records|Group-Object fixture,kind,sample,phase,stage|Where-Object Count -GT 1).Count){throw 'Duplicate pipeline identity'}
  foreach($flag in @('allocation_counter','allocation_detail')){if(@($records|Where-Object{$_.kind-ceq 'meta-setup'-and $_.stage-ceq $flag-and $_.items-ceq '0'}).Count-ne 1){throw 'Pipeline is instrumented'}}
  $metadata=@($records|Where-Object kind -Like 'meta-*'|Select-Object fixture,kind,sample,phase,stage,items|ConvertTo-Csv -NoTypeInformation);$pipelineMetadata[$row.cohort]=$metadata
  foreach($kind in @('warmup','sample')){$count=if($kind-ceq 'warmup'){1}else{5};for($sample=0;$sample-lt $count;$sample++){foreach($phase in @('load','edit')){
   $timed=@($records|Where-Object{$_.kind-ceq $kind-and $_.sample-ceq [string]$sample-and $_.phase-ceq $phase})
   $expected=if($phase-ceq 'load'){@('document','snapshot','parse','scan','blocks','delimiters','projection')}else{@('transaction','snapshot','parse','scan','blocks','delimiters','projection','caret_stops')}
   if(($timed.stage-join '|')-cne ($expected-join '|')-or @($timed|Where-Object ns -CNotMatch '^[0-9]+$').Count){throw 'Pipeline timing membership differs'}
   if(@($records|Where-Object{$_.kind-ceq ('meta-'+$kind)-and $_.sample-ceq [string]$sample-and $_.phase-ceq $phase-and $_.stage-ceq 'raw_fallback'-and $_.items-ceq '0'}).Count-ne 1){throw 'Pipeline fallback differs'}
   if($phase-ceq 'edit'){$hi=@($records|Where-Object{$_.kind-ceq ('meta-'+$kind)-and $_.sample-ceq [string]$sample-and $_.phase-ceq 'edit'-and $_.stage-ceq 'syntax_digest_hi'});$lo=@($records|Where-Object{$_.kind-ceq ('meta-'+$kind)-and $_.sample-ceq [string]$sample-and $_.phase-ceq 'edit'-and $_.stage-ceq 'syntax_digest_lo'});if($hi.Count-ne 1-or $lo.Count-ne 1){throw 'Missing pipeline digest'};$digest=[System.Numerics.BigInteger]::Parse($hi[0].items)*4294967296+[System.Numerics.BigInteger]::Parse($lo[0].items);if($digest.ToString()-cne $gold['mixed-1mb'].syntax_digest){throw 'Pipeline/kernel semantic identity differs'}}
   $pipelineFrames++
  }}}
  $pipelineCount++
 }
}
foreach($prefix in @('pipeline','optpipe','cgupipe')){foreach($pair in @(@('a1','b1'),@('a2','b2'))){if(Compare-Object $pipelineMetadata[($prefix+'-'+$pair[0])] $pipelineMetadata[($prefix+'-'+$pair[1])]){throw 'Pipeline semantic metadata differs'}}}
$primaryHashes=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($capture in $cohorts){$file=if($capture.kind-ceq 'kernel'){'kernel.csv'}else{'mixed-1mb.csv'};if(-not $primaryHashes.Add((Get-FileHash -LiteralPath (Join-Path $Directory ($capture.cohort+'/'+$file))).Hash)){throw 'Duplicate primary capture across counterbalance positions'}}
foreach($pin in $rawPins){Assert-LatencyRawCapture $pin.cohort $pin.file}
$staged=@{};$published=$false
try{
 foreach($file in $aggregateFiles){$staged[$file]=Join-Path $Directory ('.audit-'+[guid]::NewGuid().ToString('N')+'-'+$file)}
 $summary|Export-Csv -LiteralPath $staged['comparison.csv'] -NoTypeInformation
 $processRows|Export-Csv -LiteralPath $staged['process-observations.csv'] -NoTypeInformation
 $stageGaps|Export-Csv -LiteralPath $staged['diagnostic-gaps.csv'] -NoTypeInformation
 $constructor.summary|Export-Csv -LiteralPath $staged['constructor-summary.csv'] -NoTypeInformation
 [ordered]@{cohorts=$cohorts.Count;kernel_cohorts=$kernelCount;pipeline_cohorts=$pipelineCount;accepted_kernel_samples=$samples;kernel_warmups=$warmups;pipeline_frames=$pipelineFrames;fixture_identity_groups=$gold.Count;source_pins=$sourcePins;tool_pins=$tools.Count;raw_capture_pins=$rawPins.Count;constructor_observations=$constructor.observations;constructor_raw_pins=1;unaccepted_trials=1}|ConvertTo-Json|Set-Content -LiteralPath $staged['verification.json']
 foreach($file in @('comparison.csv','process-observations.csv','diagnostic-gaps.csv','constructor-summary.csv','verification.json')){Move-Item -LiteralPath $staged[$file] -Destination (Join-Path $Directory $file) -Force}
 $published=$true
}finally{
 foreach($path in $staged.Values){if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
 if(-not $published){foreach($file in $aggregateFiles){$path=Join-Path $Directory $file;if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}}
}
Get-Content (Join-Path $Directory 'verification.json')
