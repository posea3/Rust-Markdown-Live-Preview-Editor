#Requires -Version 7.3
param([string]$Scratch='target/phase-08-noalloc-editor',[string]$Archive='docs/performance/2026-12-13-noalloc-editor',[switch]$ResumeStaged)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-noalloc-evidence.ps1)
$root=Assert-Phase8DiagnosticScratchRoot $repo $Scratch;$dest=[IO.Path]::GetFullPath((Join-Path $repo $Archive))
if($root-cne (Join-Path $repo target/phase-08-noalloc-editor)-or $dest-cne (Join-Path $repo docs/performance/2026-12-13-noalloc-editor)){throw 'Noalloc archive exact owned paths required'}
if((Get-FileHash -LiteralPath (Join-Path $root owner.json)).Hash-cne 'BA47E1F8AFF0BD30ECF9C03A870FE61C19281915F4244AEAE0B9479286CEC15C'-or (Get-FileHash -LiteralPath (Join-Path $root .phase8-noalloc-owned)).Hash-cne 'DAC21DC22AE85A84334155DFA695BA66752E79A963B74D17841BD68D98B5A807'){throw 'Noalloc archive ownership differs'}
$expected=@(Get-Phase8NoallocGroups|ForEach-Object {$_+'-prospective.csv'})
if($ResumeStaged){
 if((Test-Path -LiteralPath (Join-Path $dest raw.manifest.json))-or (Test-Path -LiteralPath (Join-Path $repo scripts/phase8-noalloc-inventory.json))){throw 'Noalloc sealed archive cannot be resumed'}
 foreach($f in Get-ChildItem -LiteralPath $dest -Recurse -Force){if($f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Noalloc staged archive linked child'}}
}elseif((Compare-Object -CaseSensitive @($expected|Sort-Object) @((Get-ChildItem -LiteralPath $dest -Force).Name|Sort-Object))){throw 'Noalloc archive already populated or prospective source missing'}
foreach($g in Get-Phase8NoallocGroups){Assert-Phase8StackTable @(Get-Phase8NoallocSchedule $g) (Join-Path $dest ($g+'-prospective.csv'))}
function CopyOwned([string]$From,[string]$Relative){
 $f=Get-Item -LiteralPath $From -Force
 if($f.PSIsContainer-or $f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Noalloc archival source is not a regular file'}
 $to=Join-Path $dest $Relative
 if(Test-Path -LiteralPath $to){
  $existing=Get-Item -LiteralPath $to -Force
  if(-not $ResumeStaged-or $existing.PSIsContainer-or $existing.Attributes-band [IO.FileAttributes]::ReparsePoint-or (Get-FileHash -LiteralPath $From).Hash-cne (Get-FileHash -LiteralPath $to).Hash){throw 'Noalloc archival cannot overwrite original raw files'}
  return
 }
 New-Item -ItemType Directory (Split-Path $to -Parent) -Force|Out-Null;Copy-Item -LiteralPath $From -Destination $to
}
$cohorts=@();$results=@{};$builds=@();$sourceCertificates=@{};$originalTools=@{}
foreach($dir in Get-ChildItem -LiteralPath $root -Directory|Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName catalog.csv)}){
 $groups=@(Get-Phase8NoallocGroups|Where-Object {$dir.Name-ceq $_-or $dir.Name.StartsWith($_+'-retry',[StringComparison]::Ordinal)})
 if($groups.Count-ne 1){throw 'Noalloc archival cohort group differs'};$group=$groups[0]
 foreach($f in Get-ChildItem -LiteralPath $dir.FullName -Recurse -Force){if($f.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Noalloc archival linked capture child'};if(-not $f.PSIsContainer){CopyOwned $f.FullName ([IO.Path]::GetRelativePath($root,$f.FullName).Replace('\','/'))}}
 $catalog=@(Import-Csv -LiteralPath (Join-Path $dir.FullName catalog.csv));$state=if($catalog[-1].status-cin @('failed','rejected')){'failed'}else{'complete'}
 $cohorts+=@([ordered]@{id=$dir.Name;group=$group;directory=$dir.Name;state=$state})
 foreach($cat in $catalog|Where-Object status -CEQ completed){
  $d=Join-Path $dir.FullName $cat.directory
  $r=if($cat.kind-ceq 'native-editor'){Read-Phase8EditorMemoryRun -Directory $d -Repository $repo -SourceCertificates $sourceCertificates -OriginalTools $originalTools}else{Read-Phase8NoallocWorkload $d}
  $key=$group+'/'+$cat.directory;if($results.ContainsKey($key)){throw 'Noalloc archival duplicate interpreted occurrence'};$results[$key]=$r
 }
}
foreach($set in @(@('diagnosis','headless','build-d-headless'),@('diagnosis','editor','build-d-editor'),@('comparison','headless','build-comparison-headless'),@('comparison','editor','build-comparison-editor'))){
 $source=Join-Path $root $set[2]
 foreach($variant in Get-ChildItem -LiteralPath $source -Directory|Where-Object Name -CIn @('baseline','candidate')){
  foreach($manifest in Get-ChildItem -LiteralPath $variant.FullName -Filter '*-build.json'){
   $b=Get-Content -LiteralPath $manifest.FullName -Raw|ConvertFrom-Json -AsHashtable;$prefix='builds/'+$set[0]+'/'+$b.variant+'/'+$b.kind
   foreach($suffix in '-build.json','-build.log','-cargo.jsonl'){CopyOwned (Join-Path $variant.FullName ($b.kind+$suffix)) ($prefix+$suffix)}
   $builds+=@([ordered]@{id=($set[0]+'/'+$b.variant+'/'+$b.kind);phase=$set[0];family=$set[1];variant=$b.variant;kind=$b.kind;controller_commit=$b.controller_commit;manifest=($prefix+'-build.json');artifact=($prefix+'-cargo.jsonl')})
  }
 }
}
CopyOwned (Join-Path $repo Cargo.lock) Cargo.lock.snapshot
CopyOwned (Join-Path $repo docs/phase-08-noalloc-reference-model.csv) storage-model.csv
CopyOwned (Join-Path $repo docs/phase-08-noalloc-hypothesis.md) prospective-decision.md
foreach($f in Get-ChildItem -LiteralPath $root -File -Filter '*.log'|Where-Object Name -CNE archive.log){CopyOwned $f.FullName ('checks/'+$f.Name)}
if(-not(Test-Path -LiteralPath (Join-Path $dest environment.json))){
 @{schema=1;os=[Environment]::OSVersion.VersionString;architecture=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString();powershell=$PSVersionTable.PSVersion.ToString();logical_processors=[Environment]::ProcessorCount;stopwatch_frequency=[Diagnostics.Stopwatch]::Frequency;recorded_utc=[DateTimeOffset]::UtcNow.ToString('o');baseline='55bf991b7b99da16b247eada909f850455667e01';candidate='51b4d8a2ebc24e268d4084d00e48e4edd0e68c4e';prospective_commit='b54acea2afcc4dc1787696467b72892f51c7a71f'}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $dest environment.json)
}
$cpu=@{};foreach($s in Get-Phase8NoallocSchedule cpu){$cpu[$s.directory]=$results['cpu/'+$s.directory]}
$cv=Get-Phase8SecondpassCpuComparison @(Get-Phase8NoallocSchedule cpu) $cpu;$gates=@(Get-Phase8NoallocCpuGates $cv.gates $cv.deltas)
$rv=Get-Phase8NoallocResourceComparison @(Get-Phase8NoallocSchedule diagnostics|ForEach-Object {$results['diagnostics/'+$_.directory]})
$native=@{};foreach($s in Get-Phase8NoallocSchedule editor-total){$native[$s.directory]=$results['editor-total/'+$s.directory]}
$nv=Get-Phase8NoallocEditorComparison editor-total @(Get-Phase8NoallocSchedule editor-total) $native
$accepted=(@($gates|Where-Object {-not $_.accepted}).Count-eq 0)-and $rv.accepted-and $nv.accepted
$files=[ordered]@{};foreach($f in Get-ChildItem -LiteralPath $dest -Recurse -File|Sort-Object FullName){$key=[IO.Path]::GetRelativePath($dest,$f.FullName).Replace('\','/');$files[$key]=(Get-FileHash -LiteralPath $f.FullName).Hash}
@{schema=1;files=$files}|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $dest raw.manifest.json)
$tools=[ordered]@{}
$current=@(Get-Phase8EditorMemoryTools)+@(Get-Phase8NoallocHeadlessTools)+@('scripts/phase8-noalloc-comparison.ps1','scripts/phase8-noalloc-allocation.ps1','scripts/build-phase8-noalloc.ps1','scripts/build-phase8-editor-memory.ps1','scripts/capture-phase8-noalloc.ps1','scripts/archive-phase8-noalloc.ps1','scripts/phase8-leaf-string-comparison.ps1','scripts/phase8-leaf-string-evidence.ps1','scripts/phase8-growth-copy-evidence.ps1')
foreach($key in $current|Sort-Object -Unique -CaseSensitive){$tools[$key]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))[0]}
$cohorts=@($cohorts|Sort-Object {[Array]::IndexOf(@(Get-Phase8NoallocGroups),$_.group)},{[DateTimeOffset]::Parse(@(Import-Csv -LiteralPath (Join-Path $dest ($_.directory+'/catalog.csv')))[0].started_utc).UtcTicks})
$policy=[ordered]@{schema=1;runtimes=@{baseline='55bf991b7b99da16b247eada909f850455667e01';candidate='51b4d8a2ebc24e268d4084d00e48e4edd0e68c4e'};candidate_accepted=$accepted;files=$files;current_tools=$tools;builds=$builds;cohorts=$cohorts}
$policyPath=Join-Path $repo scripts/phase8-noalloc-inventory.json;$policy|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $policyPath
$reader=Join-Path $repo scripts/phase8-noalloc-evidence.ps1;$text=[IO.File]::ReadAllText($reader)
$pattern="(?m)(?<=\.Hash-cne ')[A-F0-9]{64}(?='\)\{throw 'Noalloc fixed policy differs')|NOALLOC_POLICY_SHA256"
if([regex]::Matches($text,$pattern).Count-ne 1){throw 'Noalloc fixed policy pin coverage differs'}
[IO.File]::WriteAllText($reader,[regex]::Replace($text,$pattern,(Get-FileHash -LiteralPath $policyPath).Hash))
. $reader;$result=Read-Phase8NoallocArchive $dest $repo;Export-Phase8NoallocEvidence $result $dest
$result.verdict|ConvertTo-Json -Depth 8
