#Requires -Version 7.3
param([string]$Scratch='target/phase-08-leaf-string',[string]$Archive='docs/performance/2026-12-12-leaf-string',[string]$ExclusionsFile='')
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-leaf-string-evidence.ps1)
$root=Assert-Phase8DiagnosticScratchRoot $repo $Scratch;$dest=[IO.Path]::GetFullPath((Join-Path $repo $Archive))
if($root-cne (Join-Path $repo target/phase-08-leaf-string)-or $dest-cne (Join-Path $repo docs/performance/2026-12-12-leaf-string)-or (Test-Path -LiteralPath $dest)){throw 'Consumer archival requires fresh exact owned paths'}
$baseline='ca87b2e13c956f327f7ac1007f2785cba0e013e1';$candidate='ae0dec41af563d0ff3741df01c3b10d44f17100b'
foreach($path in Get-ChildItem -LiteralPath (Join-Path $root captures) -Recurse -Force){if($path.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Build/drop archival rejects linked capture children'}}
New-Item -ItemType Directory $dest | Out-Null
$exclusions=@()
if($ExclusionsFile){
 $decisions=Get-Content -LiteralPath $ExclusionsFile -Raw|ConvertFrom-Json -AsHashtable
 if($decisions.schema-ne 1-or $decisions.exclusions-isnot [array]){throw 'Assembly archival exclusion schema differs'}
 $exclusions=@($decisions.exclusions);$unique=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($e in $exclusions){if([string]::IsNullOrWhiteSpace($e.cohort)-or [string]::IsNullOrWhiteSpace($e.scheduled_directory)-or [string]::IsNullOrWhiteSpace($e.reason)-or -not $unique.Add($e.cohort+'/'+$e.scheduled_directory)){throw 'Assembly archival exclusion identity/reason differs'}}
 Copy-Item -LiteralPath $ExclusionsFile -Destination (Join-Path $dest exclusions.json)
}
foreach($f in Get-ChildItem -LiteralPath (Join-Path $root captures) -Recurse -File){
 $key=[IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/')
 if($key-cmatch '/(producer|profiler-temp)/'){continue}
 $to=Join-Path $dest $key;New-Item -ItemType Directory (Split-Path $to -Parent) -Force|Out-Null;Copy-Item -LiteralPath $f.FullName -Destination $to
}
Copy-Item -LiteralPath (Join-Path $root environment.json) -Destination (Join-Path $dest environment.json)
Copy-Item -LiteralPath (Join-Path $root comparison-environment.json) -Destination (Join-Path $dest comparison-environment.json)
Copy-Item -LiteralPath (Join-Path $repo docs/phase-08-owned-storage-design.csv) -Destination (Join-Path $dest storage-model.csv)
Copy-Item -LiteralPath (Join-Path $repo Cargo.lock) -Destination (Join-Path $dest Cargo.lock.snapshot)
Copy-Item -LiteralPath (Join-Path $repo docs/performance/2026-12-07-stack-cpu/native-tools.json) -Destination (Join-Path $dest native-tools.json)
foreach($g in 'cpu','controls','diagnostics','requests','leaf-cpu','native'){Copy-Item -LiteralPath (Join-Path $root ($g+'-prospective.csv')) -Destination (Join-Path $dest ($g+'-prospective.csv'))}
$builds=@()
foreach($phase in 'diagnosis','comparison'){
 foreach($dir in Get-ChildItem -LiteralPath (Join-Path $root ('builds/'+$phase)) -Directory|Where-Object Name -CIn @('baseline','candidate')){
  foreach($manifest in Get-ChildItem -LiteralPath $dir.FullName -Filter '*-build.json'){
   $b=Get-Content $manifest.FullName -Raw|ConvertFrom-Json -AsHashtable;$target=Join-Path $dest ('builds/'+$phase+'/'+$b.variant);New-Item -ItemType Directory $target -Force|Out-Null
   foreach($suffix in '-build.json','-build.log','-cargo.jsonl'){Copy-Item -LiteralPath (Join-Path $dir.FullName ($b.kind+$suffix)) -Destination (Join-Path $target ($b.kind+$suffix))}
   $entry=[ordered]@{id="$phase/$($b.variant)/$($b.kind)";variant=$b.variant;kind=$b.kind;controller_commit=$b.controller_commit;manifest="builds/$phase/$($b.variant)/$($b.kind)-build.json";artifact="builds/$phase/$($b.variant)/$($b.kind)-cargo.jsonl"}
   if($b.kind-cin @('native','native-control')){
    $exe=[IO.File]::ReadAllBytes((Join-Path $dir.FullName ($b.kind+'.exe')));$pdb=[IO.File]::ReadAllBytes((Join-Path $dir.FullName ($b.kind+'.pdb')))
    if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($exe))-cne $b.binary_sha256-or [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pdb))-cne $b.pdb_sha256){throw 'Native binary/PDB changed before archival'}
    $entry.debug_identity="builds/$phase/$($b.variant)/$($b.kind)-debug.json"
    @{binary_sha256=$b.binary_sha256;pdb_sha256=$b.pdb_sha256;identity=(Get-Phase8StackPdbIdentity $exe $pdb)}|ConvertTo-Json|Set-Content (Join-Path $dest $entry.debug_identity)
   }
   $builds+=@($entry)
  }
 }
}
# Register exactly the raw catalog occurrences, including failed/recovered cohorts.
$cohorts=@();$attempts=@();$cpu=@{};$resources=[Collections.Generic.List[object]]::new();$usedExclusions=0
foreach($dir in Get-ChildItem -LiteralPath (Join-Path $dest captures) -Directory){
 $catalog=@(Import-Csv (Join-Path $dir.FullName catalog.csv));$schedule=@(Import-Csv (Join-Path $dir.FullName schedule.csv));$first=$schedule[0].directory
 $group=if($first.StartsWith('diag-',[StringComparison]::Ordinal)){'diagnostics'}elseif($first.StartsWith('control-',[StringComparison]::Ordinal)){'controls'}else{@('diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu','cpu','requests','leaf-cpu','native')|Where-Object {$first.StartsWith($_+'-',[StringComparison]::Ordinal)}}
 if($group-cnotin @('diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu','cpu','controls','diagnostics','requests','leaf-cpu','native')){throw 'Builder assembly archival group differs'}
 $state=if($catalog[-1].status-cin @('failed','rejected')){'failed'}else{'complete'};$cohort=[ordered]@{id=$dir.Name;group=$group;directory='captures/'+$dir.Name;state=$state};$cohorts+=@($cohort)
 foreach($cat in $catalog){
  $leaf=if($cat.status-ceq 'rejected'){$cat.rejection_directory}else{$cat.directory};$d=Join-Path $dir.FullName $leaf;$record=if($cat.status-ceq 'rejected'){'prelaunch.json'}else{'capture.json'};$c=Get-Content (Join-Path $d $record) -Raw|ConvertFrom-Json -AsHashtable
  $phase=if($group-cin @('diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu')){'diagnosis'}else{'comparison'}
  $decision=Get-Phase8LeafStringArchiveDecision $dir.Name $cat $exclusions
  $attempt=[ordered]@{cohort=$dir.Name;group=$group;scheduled_directory=$cat.directory;directory='captures/'+$dir.Name+'/'+$leaf;status=$cat.status;error=$cat.error;controller_commit=$c.controller_commit;build="$phase/$($c.variant)/$($c.kind)"}
  if($decision.exclusion_reason){$attempt.interpreted=$false;$attempt.exclusion_reason=$decision.exclusion_reason;$usedExclusions++}
  $attempts+=@($attempt)
  if($cat.status-ceq 'completed'){$r=Read-Phase8LeafStringWorkload $d;Add-Phase8LeafStringGateResult $group $cat $decision $r $cpu $resources}
 }
}
if($usedExclusions-ne $exclusions.Count){throw 'Assembly orphan exclusion decision'}
$cv=Get-Phase8SecondpassCpuComparison @(Get-Phase8LeafStringSchedule cpu) $cpu;$rv=Get-Phase8GrowthCopyResourceComparison @($resources)
$files=[ordered]@{};foreach($f in Get-ChildItem -LiteralPath $dest -Recurse -File|Sort-Object FullName){$key=[IO.Path]::GetRelativePath($dest,$f.FullName).Replace('\','/');$files[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}
@{schema=1;files=$files}|ConvertTo-Json -Depth 4|Set-Content (Join-Path $dest raw.manifest.json)
$tools=[ordered]@{}
foreach($key in 'scripts/phase8-leaf-string.ps1','scripts/phase8-leaf-string-shapes.csv','scripts/phase8-child-payload-operations.csv','scripts/phase8-leaf-string-comparison.ps1','scripts/build-phase8-leaf-string.ps1','scripts/profile-phase8-leaf-string.ps1','scripts/profile-phase8-leaf-string-native.ps1','scripts/capture-phase8-leaf-string.ps1','scripts/archive-phase8-leaf-string.ps1','scripts/phase8-build-drop.ps1','scripts/phase8-consumer.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-secondpass-evidence.ps1','scripts/phase8-growth-copy.ps1','scripts/phase8-growth-copy-evidence.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-diagnostic-scratch.ps1','scripts/phase8-evidence-identities.ps1'){$tools[$key]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))[0]}
$cohorts=@($cohorts|Sort-Object { [Array]::IndexOf(@('diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu','cpu','controls','diagnostics','requests','leaf-cpu','native'),$_.group) },{[DateTimeOffset]::Parse(@(Import-Csv (Join-Path $dest ($_.directory+'/catalog.csv')))[0].started_utc).UtcTicks})
$policy=[ordered]@{schema=1;runtimes=@{baseline=$baseline;candidate=$candidate};candidate_accepted=($cv.accepted-and $rv.accepted);files=$files;current_tools=$tools;builds=$builds;cohorts=$cohorts;attempts=$attempts}
$policyPath=Join-Path $repo scripts/phase8-leaf-string-inventory.json;$policy|ConvertTo-Json -Depth 10|Set-Content $policyPath
$reader=Join-Path $repo scripts/phase8-leaf-string-evidence.ps1
$text=Update-Phase8LeafStringPolicyPin ([IO.File]::ReadAllText($reader)) (Get-FileHash $policyPath).Hash
[IO.File]::WriteAllText($reader,$text)
. $reader
$r=Read-Phase8LeafStringArchive $dest $repo;Export-Phase8LeafStringEvidence $r $dest
"Archived $($files.Count) immutable raw files, $($attempts.Count) attempts; candidate accepted=$($policy.candidate_accepted)"
