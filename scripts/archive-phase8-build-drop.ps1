#Requires -Version 7.3
param([string]$Scratch='target/phase-08-build-drop-native',[string]$Archive='docs/performance/2026-12-09-build-drop-native')
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-build-drop-evidence.ps1)
$root=Assert-Phase8DiagnosticScratchRoot $repo $Scratch;$dest=[IO.Path]::GetFullPath((Join-Path $repo $Archive))
if($root-cne (Join-Path $repo target/phase-08-build-drop-native)-or $dest-cne (Join-Path $repo docs/performance/2026-12-09-build-drop-native)-or (Test-Path -LiteralPath $dest)){throw 'Consumer archival requires fresh exact owned paths'}
$baseline='428c10583ef3fe01140a3bf063d929d47cde4ff8';$candidate='6eeac4017fd4fd0fb45f14e338633b1c309c905a'
foreach($path in Get-ChildItem -LiteralPath (Join-Path $root captures) -Recurse -Force){if($path.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Build/drop archival rejects linked capture children'}}
New-Item -ItemType Directory $dest | Out-Null
foreach($f in Get-ChildItem -LiteralPath (Join-Path $root captures) -Recurse -File){
 $key=[IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/')
 if($key-cmatch '/(producer|profiler-temp)/'){continue}
 $to=Join-Path $dest $key;New-Item -ItemType Directory (Split-Path $to -Parent) -Force|Out-Null;Copy-Item -LiteralPath $f.FullName -Destination $to
}
Copy-Item -LiteralPath (Join-Path $root environment.json) -Destination (Join-Path $dest environment.json)
Copy-Item -LiteralPath (Join-Path $repo Cargo.lock) -Destination (Join-Path $dest Cargo.lock.snapshot)
Copy-Item -LiteralPath (Join-Path $repo docs/performance/2026-12-07-stack-cpu/native-tools.json) -Destination (Join-Path $dest native-tools.json)
foreach($g in 'cpu','controls','diagnostics','native'){Copy-Item -LiteralPath (Join-Path $root ($g+'-prospective.csv')) -Destination (Join-Path $dest ($g+'-prospective.csv'))}
$builds=@()
foreach($phase in 'diagnosis','comparison'){
 foreach($dir in Get-ChildItem -LiteralPath (Join-Path $root ('builds/'+$phase)) -Directory|Where-Object Name -CIn @('baseline','candidate')){
  foreach($manifest in Get-ChildItem -LiteralPath $dir.FullName -Filter '*-build.json'){
   $b=Get-Content $manifest.FullName -Raw|ConvertFrom-Json -AsHashtable;$target=Join-Path $dest ('builds/'+$phase+'/'+$b.variant);New-Item -ItemType Directory $target -Force|Out-Null
   foreach($suffix in '-build.json','-build.log','-cargo.jsonl'){Copy-Item -LiteralPath (Join-Path $dir.FullName ($b.kind+$suffix)) -Destination (Join-Path $target ($b.kind+$suffix))}
   $entry=[ordered]@{id="$phase/$($b.variant)/$($b.kind)";variant=$b.variant;kind=$b.kind;controller_commit=$b.controller_commit;manifest="builds/$phase/$($b.variant)/$($b.kind)-build.json";artifact="builds/$phase/$($b.variant)/$($b.kind)-cargo.jsonl"}
   if($b.kind-ceq 'native'){
    $exe=[IO.File]::ReadAllBytes((Join-Path $dir.FullName native.exe));$pdb=[IO.File]::ReadAllBytes((Join-Path $dir.FullName native.pdb))
    if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($exe))-cne $b.binary_sha256-or [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pdb))-cne $b.pdb_sha256){throw 'Native binary/PDB changed before archival'}
    $entry.debug_identity="builds/$phase/$($b.variant)/native-debug.json"
    @{binary_sha256=$b.binary_sha256;pdb_sha256=$b.pdb_sha256;identity=(Get-Phase8StackPdbIdentity $exe $pdb)}|ConvertTo-Json|Set-Content (Join-Path $dest $entry.debug_identity)
   }
   $builds+=@($entry)
  }
 }
}
# Register exactly the raw catalog occurrences, including failed/recovered cohorts.
$cohorts=@();$attempts=@();$cpu=@{};$resources=@()
foreach($dir in Get-ChildItem -LiteralPath (Join-Path $dest captures) -Directory){
 $catalog=@(Import-Csv (Join-Path $dir.FullName catalog.csv));$schedule=@(Import-Csv (Join-Path $dir.FullName schedule.csv));$group=($schedule[0].directory -split '-')[0];if($group-ceq 'diag'){$group='diagnostics'};if($group-ceq 'control'){$group='controls'}
 if($group-cnotin @('diagnosis','cpu','controls','diagnostics','native')){throw 'Consumer archival group differs'}
 $state=if($catalog[-1].status-cin @('failed','rejected')){'failed'}else{'complete'};$cohort=[ordered]@{id=$dir.Name;group=$group;directory='captures/'+$dir.Name;state=$state};$cohorts+=@($cohort)
 foreach($cat in $catalog){
  $leaf=if($cat.status-ceq 'rejected'){$cat.rejection_directory}else{$cat.directory};$d=Join-Path $dir.FullName $leaf;$record=if($cat.status-ceq 'rejected'){'prelaunch.json'}else{'capture.json'};$c=Get-Content (Join-Path $d $record) -Raw|ConvertFrom-Json -AsHashtable
  $phase=if($group-ceq 'diagnosis'){'diagnosis'}else{'comparison'}
  $attempts+=@([ordered]@{cohort=$dir.Name;group=$group;scheduled_directory=$cat.directory;directory='captures/'+$dir.Name+'/'+$leaf;status=$cat.status;error=$cat.error;controller_commit=$c.controller_commit;build="$phase/$($c.variant)/$($c.kind)"})
  if($cat.status-ceq 'completed'){$r=Read-Phase8BuildDropWorkload $d;if($group-ceq 'cpu'){$cpu[$cat.directory]=$r};if($group-ceq 'diagnostics'){$resources+=@($r)}}
 }
}
$cv=Get-Phase8SecondpassCpuComparison @(Get-Phase8BuildDropSchedule cpu) $cpu;$rv=Get-Phase8GrowthCopyResourceComparison $resources
$files=[ordered]@{};foreach($f in Get-ChildItem -LiteralPath $dest -Recurse -File|Sort-Object FullName){$key=[IO.Path]::GetRelativePath($dest,$f.FullName).Replace('\','/');$files[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}
@{schema=1;files=$files}|ConvertTo-Json -Depth 4|Set-Content (Join-Path $dest raw.manifest.json)
$tools=[ordered]@{}
foreach($key in 'scripts/phase8-build-drop.ps1','scripts/build-phase8-build-drop.ps1','scripts/profile-phase8-build-drop.ps1','scripts/profile-phase8-build-drop-native.ps1','scripts/capture-phase8-build-drop.ps1','scripts/archive-phase8-build-drop.ps1','scripts/phase8-consumer.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-secondpass-evidence.ps1','scripts/phase8-growth-copy.ps1','scripts/phase8-growth-copy-evidence.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-diagnostic-scratch.ps1','scripts/phase8-evidence-identities.ps1'){$tools[$key]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))[0]}
$cohorts=@($cohorts|Sort-Object { [Array]::IndexOf(@('diagnosis','cpu','controls','diagnostics','native'),$_.group) },{[DateTimeOffset]::Parse(@(Import-Csv (Join-Path $dest ($_.directory+'/catalog.csv')))[0].started_utc).UtcTicks})
$policy=[ordered]@{schema=1;runtimes=@{baseline=$baseline;candidate=$candidate};candidate_accepted=($cv.accepted-and $rv.accepted);files=$files;current_tools=$tools;builds=$builds;cohorts=$cohorts;attempts=$attempts}
$policyPath=Join-Path $repo scripts/phase8-build-drop-inventory.json;$policy|ConvertTo-Json -Depth 10|Set-Content $policyPath
$reader=Join-Path $repo scripts/phase8-build-drop-evidence.ps1
$text=Update-Phase8BuildDropPolicyPin ([IO.File]::ReadAllText($reader)) (Get-FileHash $policyPath).Hash
[IO.File]::WriteAllText($reader,$text)
. $reader
$r=Read-Phase8BuildDropArchive $dest $repo;Export-Phase8BuildDropEvidence $r $dest
"Archived $($files.Count) immutable raw files, $($attempts.Count) attempts; candidate accepted=$($policy.candidate_accepted)"
