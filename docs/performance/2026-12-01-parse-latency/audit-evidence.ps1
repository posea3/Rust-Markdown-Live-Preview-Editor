#Requires -Version 7.0
param([string]$Directory=$PSScriptRoot,[string]$Repository=([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))))
$ErrorActionPreference='Stop'
. (Join-Path $Repository 'scripts/phase8-parse-latency-models.ps1')
. (Join-Path $Repository 'scripts/phase8-parse-latency-identities.ps1')
. (Join-Path $Repository 'scripts/phase8-csv-records.ps1')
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
if($environment.output.source_path-cne $base.source_path){throw 'Output experiment source path differs'}
Assert-Phase8Identity $environment.output.harness_sha256 $outputTree['crates/mdedit-markdown/examples/parse_latency.rs'] 'Output harness source differs';$sourcePins++
foreach($file in @('Cargo.toml','crates/mdedit-markdown/src/syntax.rs')){if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($outputTree[$file]))-cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($sources.tree[$file]))){throw 'Output experiment changed product storage/profile'};$sourcePins++}
$cohorts=@(Import-Csv (Join-Path $Directory 'cohorts.csv'));Assert-Phase8LatencySchedule $cohorts
$unaccepted=Get-Content (Join-Path $Directory 'unaccepted.json') -Raw|ConvertFrom-Json
if($unaccepted.cohort-cne 'pinned-stage-0-outline'-or $unaccepted.accepted-ne $false){throw 'Unexpected unaccepted trial declaration'}
$expectedDirs=@($cohorts.cohort)+@($unaccepted.cohort);$actualDirs=@(Get-ChildItem -LiteralPath $Directory -Directory|Select-Object -ExpandProperty Name)
if(Compare-Object @($expectedDirs|Sort-Object) @($actualDirs|Sort-Object)){throw 'Latency raw directory membership differs'}
$rejected=$null;try{& (Join-Path $Repository 'scripts/extract-phase8-parse-latency.ps1') -Directory (Join-Path $Directory $unaccepted.cohort)|Out-Null}catch{$rejected=$_.Exception.Message}
if($null-eq $rejected-or $rejected-notlike '*Affinity not proven before measured samples*'){throw 'Unaccepted affinity trial was promoted or changed'}
if(Test-Path (Join-Path $Directory ($unaccepted.cohort+'/latency-summary.csv'))){throw 'Unaccepted trial has complete summary'}
$identities=@{};$gold=@{};$summary=@();$processRows=@();$stageGaps=@();$kernelCount=0;$pipelineCount=0;$samples=0;$warmups=0;$pipelineFrames=0;$pipelineMetadata=@{}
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
  $raw=Read-Phase8Csv -LiteralPath (Join-Path $dir 'mixed-1mb.csv') -Interrupted $false;$records=@($raw.Rows)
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
$summary|Export-Csv (Join-Path $Directory 'comparison.csv') -NoTypeInformation
$processRows|Export-Csv (Join-Path $Directory 'process-observations.csv') -NoTypeInformation
$stageGaps|Export-Csv (Join-Path $Directory 'diagnostic-gaps.csv') -NoTypeInformation
[ordered]@{cohorts=$cohorts.Count;kernel_cohorts=$kernelCount;pipeline_cohorts=$pipelineCount;accepted_kernel_samples=$samples;kernel_warmups=$warmups;pipeline_frames=$pipelineFrames;fixture_identity_groups=$gold.Count;source_pins=$sourcePins;tool_pins=$tools.Count;unaccepted_trials=1}|ConvertTo-Json|Set-Content (Join-Path $Directory 'verification.json')
Get-Content (Join-Path $Directory 'verification.json')
