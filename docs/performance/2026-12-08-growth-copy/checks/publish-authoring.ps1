#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=(Get-Location).ProviderPath;$own=Join-Path $repo target/phase-08-growth-copy-hotpath
. (Join-Path $repo scripts/phase8-growth-copy-evidence.ps1)
$candidate=(Get-Content (Join-Path $own candidate.txt) -Raw).Trim();$archive=Join-Path $repo docs/performance/2026-12-08-growth-copy
if(Test-Path -LiteralPath $archive){throw 'Publish requires a fresh archive'}
New-Item -ItemType Directory $archive|Out-Null
Copy-Item -LiteralPath (Join-Path $repo Cargo.lock) -Destination (Join-Path $archive Cargo.lock.snapshot)
Copy-Item -LiteralPath (Join-Path $repo docs/performance/2026-12-07-stack-cpu/native-tools.json) -Destination (Join-Path $archive native-tools.json)
$builds=@();$attempts=@()
foreach($variant in 'baseline','candidate'){
 $dest=Join-Path $archive ('builds/'+$variant);New-Item -ItemType Directory $dest -Force|Out-Null
 $base=Join-Path $own ('builds/'+$variant);Copy-Item -LiteralPath (Join-Path $base source.json) -Destination (Join-Path $dest source.json)
 foreach($kind in 'parse-cpu','parse-allocation','constructor-cpu','constructor-growth','symbol-parse','symbol-constructor'){
  foreach($tail in '-build.json','-build.log','-cargo.jsonl'){Copy-Item -LiteralPath (Join-Path $base ($kind+$tail)) -Destination (Join-Path $dest ($kind+$tail))}
  $manifest=Get-Content (Join-Path $base ($kind+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
  $entry=[ordered]@{id=($variant+'/'+$kind);variant=$variant;kind=$kind;controller_commit=$manifest.controller_commit;manifest=('builds/'+$variant+'/'+$kind+'-build.json');artifact=('builds/'+$variant+'/'+$kind+'-cargo.jsonl')}
  if($kind.StartsWith('symbol-')){
   $identity=Get-Phase8StackPdbIdentity ([IO.File]::ReadAllBytes((Join-Path $base ($kind+'.exe')))) ([IO.File]::ReadAllBytes((Join-Path $base ($kind+'.pdb'))))
   $entry.debug_identity='builds/'+$variant+'/'+$kind+'-debug-identity.json'
   @{binary_sha256=$manifest.binary_sha256;pdb_sha256=$manifest.pdb_sha256;identity=$identity}|ConvertTo-Json|Set-Content (Join-Path $archive $entry.debug_identity)
  }
  $builds+=@($entry)
 }
}
foreach($round in 'excluded','formal'){
 foreach($group in 'cpu','controls','diagnostics','native'){
  if($round-ceq 'excluded'-and $group-ceq 'native'){continue}
  $roots=if($round-ceq 'excluded'){@(Join-Path $own $group)}else{@(Get-ChildItem -LiteralPath $own -Directory|Where-Object {$_.Name-ceq ('formal-'+$group)-or $_.Name.StartsWith('formal-'+$group+'-retry',[StringComparison]::Ordinal)}|Sort-Object Name|ForEach-Object FullName)}
  foreach($root in $roots){
   $name=if($round-ceq 'excluded'){'excluded-'+$group}elseif((Split-Path $root -Leaf)-ceq ('formal-'+$group)){$group}else{(Split-Path $root -Leaf).Replace('formal-','')}
   $dest=Join-Path $archive $name;New-Item -ItemType Directory $dest -Force|Out-Null
   foreach($file in 'schedule.csv','catalog.csv'){Copy-Item -LiteralPath (Join-Path $root $file) -Destination (Join-Path $dest $file)}
   foreach($row in Import-Csv (Join-Path $root catalog.csv)){
    $from=Join-Path $root $row.directory;$to=Join-Path $dest $row.directory;New-Item -ItemType Directory $to|Out-Null
    foreach($file in Get-ChildItem -LiteralPath $from -File){if($file.Extension-in @('.json','.csv','.log','.sleepy','.txt')-or $file.Name-ceq 'Version 0.90 required'){Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $to $file.Name)}}
    $capture=Get-Content (Join-Path $to capture.json) -Raw|ConvertFrom-Json -AsHashtable
    $status=if($round-ceq 'excluded'){'excluded'}elseif(Test-Path (Join-Path $to recovery.json)){'recovered'}else{$row.status}
    $attempts+=@([ordered]@{group=$group;directory=($name+'/'+$row.directory);scheduled_directory=$row.directory;fixture=$row.fixture;route=$row.route;variant=$row.variant;status=$status;error=$(if($round-ceq 'excluded'){'Complete first98-process round excluded after CPU/control overlap; no pooling or selection'}else{$row.error});controller_commit=$capture.controller_commit;build=($row.variant+'/'+$row.kind)})
   }
  }
 }
}
$checks=Join-Path $archive checks;New-Item -ItemType Directory $checks|Out-Null
Copy-Item -LiteralPath $PSCommandPath -Destination (Join-Path $checks publish-authoring.ps1)
foreach($file in 'workspace-test.log','markdown-test.log','vendor-test.log','workspace-clippy.log','markdown-clippy.log','nodes-red.log','nodes-green.log','combined-red.log','progress.md'){Copy-Item -LiteralPath (Join-Path $own $file) -Destination (Join-Path $checks $file)}
foreach($file in Get-ChildItem -LiteralPath $own -File -Filter '*capture.log'){Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $checks $file.Name)}
$source=Join-Path $archive source;New-Item -ItemType Directory $source|Out-Null
foreach($pair in @(@('baseline',(Get-Phase8GrowthCopyRuntime baseline '')),@('candidate',$candidate))){
 $dest=Join-Path $source $pair[0];New-Item -ItemType Directory $dest|Out-Null
 foreach($file in 'vendor/pulldown-cmark/src/tree.rs','vendor/pulldown-cmark/src/lib.rs','crates/mdedit-markdown/src/pulldown/buffered.rs','vendor/pulldown-cmark/src/tree/nodes.rs','vendor/pulldown-cmark/src/tree/nodes_tests.rs'){
  git -C $repo cat-file -e ($pair[1]+':'+$file) 2>$null;if($LASTEXITCODE){continue}
  [IO.File]::WriteAllBytes((Join-Path $dest ([IO.Path]::GetFileName($file))),(Read-Phase8GitBytes $repo @('show',($pair[1]+':'+$file)) 'Frozen storage source unavailable'))
 }
}
@{os=[Environment]::OSVersion.VersionString;architecture=[Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString();powershell=$PSVersionTable.PSVersion.ToString();logical_processors=[Environment]::ProcessorCount;compiler=@(& rustc -Vv);cargo=@(& cargo -Vv);captured_utc=[DateTimeOffset]::UtcNow.ToString('o');fixed_threshold=16384;inline_tails=15;additional_descriptors_64bit=400;consumer_scratch_64bit=3584;combined_scratch_64bit=3984;node_bytes_64bit=48;metadata_bytes_64bit=88;open_node_bytes_64bit=56;no_power_affinity_clock_changes=$true}|ConvertTo-Json -Depth 4|Set-Content (Join-Path $archive environment.json)
$cpu=@{};foreach($s in Get-Phase8GrowthCopySchedule cpu){$cpu[$s.directory]=Read-Phase8StackWorkload (Join-Path $own ('formal-cpu/'+$s.directory))}
$cv=Get-Phase8GrowthCopyCpuComparison @(Get-Phase8GrowthCopySchedule cpu) $cpu
$resources=@(foreach($s in Get-Phase8GrowthCopySchedule diagnostics){$r=Read-Phase8StackWorkload (Join-Path $own ('formal-diagnostics/'+$s.directory));$r|Add-Member variant $s.variant;$r})
$rv=Get-Phase8GrowthCopyResourceComparison $resources
$raw=[ordered]@{};foreach($file in Get-ChildItem -LiteralPath $archive -Recurse -File|Sort-Object FullName){$key=[IO.Path]::GetRelativePath($archive,$file.FullName).Replace('\','/');$raw[$key]=(Get-FileHash -LiteralPath $file.FullName).Hash}
$tools=[ordered]@{};$toolFiles=@('scripts/phase8-growth-copy.ps1','scripts/build-phase8-growth-copy.ps1','scripts/capture-phase8-growth-copy.ps1','scripts/profile-phase8-growth-copy.ps1','scripts/profile-phase8-growth-native.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-diagnostic-scratch.ps1','crates/mdedit-markdown/examples/stack_cpu_profile.rs','crates/mdedit-markdown/examples/owned_payload_profile.rs','crates/mdedit-markdown/examples/support/phase8_fixture.rs')
foreach($file in $toolFiles){$tools[$file]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $file))))[0]}
$policy=[ordered]@{schema=1;runtimes=@{baseline=(Get-Phase8GrowthCopyRuntime baseline '');candidate=$candidate};candidate_accepted=($cv.accepted-and $rv.accepted);builds=$builds;attempts=$attempts;files=$raw;current_tools=$tools}
$policyPath=Join-Path $repo scripts/phase8-growth-copy-inventory.json;$policy|ConvertTo-Json -Depth 10|Set-Content $policyPath
@{schema=1;files=$raw}|ConvertTo-Json -Depth 5|Set-Content (Join-Path $archive raw.manifest.json)
$evidence=Join-Path $repo scripts/phase8-growth-copy-evidence.ps1;$text=[IO.File]::ReadAllText($evidence);if(-not $text.Contains('POLICY_HASH')){throw 'Unexpected policy placeholder'};[IO.File]::WriteAllText($evidence,$text.Replace('POLICY_HASH',(Get-FileHash $policyPath).Hash))
. $evidence
$r=Read-Phase8GrowthCopyArchive $archive $repo
foreach($pair in @(@('observations.csv',$r.observations),@('native.csv',$r.native),@('native-hot.csv',$r.hot),@('deltas.csv',$r.deltas),@('increases.csv',$r.increases))){$pair[1]|Export-Csv (Join-Path $archive $pair[0]) -NoTypeInformation}
$r.verdict|ConvertTo-Json -Depth 6|Set-Content (Join-Path $archive verdict.json)
$r.verdict|ConvertTo-Json -Depth 6
"Raw files=$($raw.Count); positive deltas=$($r.increases.Count)"
