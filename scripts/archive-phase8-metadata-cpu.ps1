#Requires -Version 7.3
param([switch]$ResumeStaged)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-metadata-evidence.ps1)
$root=Assert-Phase8DiagnosticScratchRoot $repo (Join-Path $repo target/phase-08-metadata-cpu)
$dest=Join-Path $repo docs/performance/2026-12-14-metadata-cpu
if((Get-FileHash -LiteralPath (Join-Path $root owner.json)).Hash-cne'3348F0E0825EFA18165F5CA0698997B5643BE48DE07A691FAD7161B49B01208B'-or (Get-FileHash -LiteralPath (Join-Path $root .phase8-metadata-owned)).Hash-cne'5D0AA0F0F4C27CC1380705A395D12CC6682AF843AD38C8CA60989329B207C48E'){throw 'Metadata archive ownership differs'}
$state=Get-Content -LiteralPath (Join-Path $root state.json) -Raw|ConvertFrom-Json -AsHashtable
if($state.diagnostic_baseline-cne'3c7f2b127477cb923cb414db1c2a2b57f046e7a7'-or $state.candidate-cnotmatch'\A[a-f0-9]{40}\z'-or $state.prospective-cne'e726381e0c993607481d087abb9763560ebf33e2'){throw 'Metadata archive frozen state differs'}
$expected=@(Get-Phase8MetadataGroups|ForEach-Object {$_+'-prospective.csv'})
if((Test-Path -LiteralPath (Join-Path $dest raw.manifest.json))-or(Test-Path -LiteralPath (Join-Path $repo scripts/phase8-metadata-inventory.json))){throw 'Metadata sealed archive cannot be overwritten'}
foreach($f in Get-ChildItem -LiteralPath $dest -Recurse -Force){if($f.Attributes-band[IO.FileAttributes]::ReparsePoint){throw 'Metadata staged archive linked child'}}
if(-not$ResumeStaged-and(Compare-Object -CaseSensitive @($expected|Sort-Object) @((Get-ChildItem -LiteralPath $dest -Force).Name|Sort-Object))){throw 'Metadata archive already populated or prospective missing'}
foreach($g in Get-Phase8MetadataGroups){Assert-Phase8StackTable @(Get-Phase8MetadataSchedule $g) (Join-Path $dest ($g+'-prospective.csv'))}
function CopyMetadataOriginal([string]$From,[string]$Relative){
 $f=Get-Item -LiteralPath $From -Force
 if($f.PSIsContainer-or $f.Attributes-band[IO.FileAttributes]::ReparsePoint-or $Relative-cmatch'(^/|\\|(^|/)\.\.?(/|$)|^[A-Za-z]:)'){throw 'Metadata archival source/path is unsafe'}
 $to=Join-Path $dest $Relative
 if(Test-Path -LiteralPath $to){$existing=Get-Item -LiteralPath $to -Force;if(-not$ResumeStaged-or $existing.PSIsContainer-or $existing.Attributes-band[IO.FileAttributes]::ReparsePoint-or(Get-FileHash -LiteralPath $From).Hash-cne(Get-FileHash -LiteralPath $to).Hash){throw 'Metadata archival cannot overwrite original raw files'};return}
 [IO.Directory]::CreateDirectory((Split-Path $to -Parent))|Out-Null;Copy-Item -LiteralPath $From -Destination $to
}
$cohorts=@();$results=@{};$builds=@()
foreach($dir in Get-ChildItem -LiteralPath (Join-Path $root captures) -Directory){
 $cohort=Get-Content -LiteralPath (Join-Path $dir.FullName cohort.json) -Raw|ConvertFrom-Json -AsHashtable
 if($cohort.group-cnotin@(Get-Phase8MetadataGroups)-or $cohort.state-cnotin@('complete','failed')){throw 'Metadata archival cohort differs'}
 foreach($f in Get-ChildItem -LiteralPath $dir.FullName -Recurse -Force){if($f.Attributes-band[IO.FileAttributes]::ReparsePoint){throw 'Metadata archival linked capture child'};if(-not$f.PSIsContainer){CopyMetadataOriginal $f.FullName ($dir.Name+'/'+[IO.Path]::GetRelativePath($dir.FullName,$f.FullName).Replace('\','/'))}}
 $first=$cohort.attempts[0].directory;$capture=Get-Content -LiteralPath (Join-Path $dir.FullName ($first+'/capture.json')) -Raw|ConvertFrom-Json -AsHashtable
 $cohorts+=@([ordered]@{id=$dir.Name;group=$cohort.group;directory=$dir.Name;state=$cohort.state;first_started_utc=$capture.started_utc})
 foreach($cat in $cohort.attempts|Where-Object status -CEQ valid){$d=Join-Path $dir.FullName $cat.directory;$key=$cohort.group+'/'+$cat.directory;if($results.ContainsKey($key)){throw 'Metadata archival duplicate interpreted occurrence'};$results[$key]=Read-Phase8MetadataWorkload $d}
}
if($results.Count-ne193){throw 'Metadata archive requires all193 valid workloads'}
foreach($phase in 'diagnosis','comparison'){
 foreach($variant in Get-ChildItem -LiteralPath (Join-Path $root ('builds/'+$phase)) -Directory|Where-Object Name -CIn @('baseline','candidate')){
  foreach($manifest in Get-ChildItem -LiteralPath $variant.FullName -Filter '*-build.json'){
   $b=Get-Content -LiteralPath $manifest.FullName -Raw|ConvertFrom-Json -AsHashtable;$prefix='builds/'+$phase+'/'+$b.variant+'/'+$b.kind
   foreach($suffix in '-build.json','-build.log','-cargo.jsonl'){CopyMetadataOriginal (Join-Path $variant.FullName ($b.kind+$suffix)) ($prefix+$suffix)}
   $builds+=@([ordered]@{id=($phase+'/'+$b.variant+'/'+$b.kind);phase=$phase;variant=$b.variant;kind=$b.kind;controller_commit=$b.controller_commit;manifest=($prefix+'-build.json');artifact=($prefix+'-cargo.jsonl')})
  }
 }
}
CopyMetadataOriginal (Join-Path $repo Cargo.lock) Cargo.lock.snapshot
CopyMetadataOriginal (Join-Path $repo docs/phase-08-metadata-cpu-experiment.md) prospective-decision.md
foreach($f in Get-ChildItem -LiteralPath (Join-Path $root verification) -File -Filter '*.log'|Where-Object Name -CNotLike 'archive*'){CopyMetadataOriginal $f.FullName ('checks/'+$f.Name)}
if(-not(Test-Path -LiteralPath (Join-Path $dest environment.json))){
 [ordered]@{schema=1;os=[Environment]::OSVersion.VersionString;architecture=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString();powershell=$PSVersionTable.PSVersion.ToString();logical_processors=[Environment]::ProcessorCount;stopwatch_frequency=[Diagnostics.Stopwatch]::Frequency;recorded_utc=[DateTimeOffset]::UtcNow.ToString('o');baseline=$state.diagnostic_baseline;candidate=$state.candidate;prospective_commit=$state.prospective}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $dest environment.json)
}
$v=Get-Phase8MetadataComparison $results
$files=[ordered]@{};foreach($f in Get-ChildItem -LiteralPath $dest -Recurse -File|Sort-Object FullName){$key=[IO.Path]::GetRelativePath($dest,$f.FullName).Replace('\','/');$files[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}
@{schema=1;files=$files}|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $dest raw.manifest.json)
$tools=[ordered]@{};$queue=[Collections.Generic.Queue[string]]::new();$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($key in @(Get-Phase8MetadataTools $repo)+@('scripts/phase8-metadata-comparison.ps1','scripts/archive-phase8-metadata-cpu.ps1')){$queue.Enqueue($key)}
while($queue.Count){
 $key=$queue.Dequeue();if(-not$seen.Add($key)-or $key-ceq'scripts/phase8-metadata-evidence.ps1'){continue}
 $bytes=[IO.File]::ReadAllBytes((Join-Path $repo $key));$tools[$key]=@(Get-Phase8IdentityHashes $bytes)[0]
 if($key.EndsWith('.ps1')){foreach($m in [regex]::Matches([Text.Encoding]::UTF8.GetString($bytes),'Join-Path\s+\$PSScriptRoot\s+[''"]?([A-Za-z0-9_-]+\.(?:ps1|csv|cs))[''"]?')){$queue.Enqueue('scripts/'+$m.Groups[1].Value)}}
}
$cohorts=@($cohorts|Sort-Object {[Array]::IndexOf(@(Get-Phase8MetadataGroups),$_.group)},{[DateTimeOffset]::Parse($_.first_started_utc).UtcTicks})
$policy=[ordered]@{schema=1;runtimes=@{baseline=$state.diagnostic_baseline;candidate=$state.candidate};candidate_accepted=$v.accepted;files=$files;current_tools=$tools;builds=$builds;cohorts=$cohorts}
$policyPath=Join-Path $repo scripts/phase8-metadata-inventory.json;$policy|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $policyPath
$reader=Join-Path $repo scripts/phase8-metadata-evidence.ps1;$text=[IO.File]::ReadAllText($reader)
if([regex]::Matches($text,'METADATA_POLICY_SHA256').Count-ne1){throw 'Metadata fixed policy pin coverage differs'}
[IO.File]::WriteAllText($reader,$text.Replace('METADATA_POLICY_SHA256',(Get-FileHash -LiteralPath $policyPath).Hash))
. $reader;$result=Read-Phase8MetadataArchive $dest $repo;Export-Phase8MetadataEvidence $result $dest
$result.verdict|ConvertTo-Json -Depth 8
