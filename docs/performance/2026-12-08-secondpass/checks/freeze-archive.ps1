#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot ../..));$own=$PSScriptRoot
. (Join-Path $repo scripts/phase8-secondpass-evidence.ps1)
$archive=Join-Path $repo docs/performance/2026-12-08-secondpass
$resuming=Test-Path -LiteralPath $archive
if($resuming-and ((Test-Path -LiteralPath (Join-Path $archive raw.manifest.json))-or (Test-Path -LiteralPath (Join-Path $repo scripts/phase8-secondpass-inventory.json)))){throw 'Completed archive cannot be overwritten'}
$cpu=@{};foreach($s in Get-Phase8SecondpassSchedule cpu){$cpu[$s.directory]=Read-Phase8SecondpassWorkload (Join-Path $own ('comparison-cpu/'+$s.directory))}
$cv=Get-Phase8SecondpassCpuComparison @(Get-Phase8SecondpassSchedule cpu) $cpu
$rr=@(Get-Phase8SecondpassSchedule diagnostics|ForEach-Object {Read-Phase8SecondpassWorkload (Join-Path $own ('comparison-diagnostics/'+$_.directory))})
$rv=Get-Phase8GrowthCopyResourceComparison $rr
$accessAccepted=$true
foreach($fixture in Get-Phase8OwnedPayloadFixtures){
 $s=@(Get-Phase8SecondpassSchedule access|Where-Object fixture -CEQ $fixture)
 $a=(Read-Phase8SecondpassWorkload (Join-Path $own ('comparison-access/'+$s[0].directory))).event_proof
 $b=(Read-Phase8SecondpassWorkload (Join-Path $own ('comparison-access/'+$s[1].directory))).event_proof
 if($a.access.constructor_shared-ne $b.access.constructor_shared-or $a.access.constructor_mutable-ne $b.access.constructor_mutable-or $a.access.events_mutable-ne $b.access.events_mutable-or $a.access.events_shared-$b.access.events_shared-ne 3*$a.ends){$accessAccepted=$false}
}
if(-not $resuming){New-Item -ItemType Directory $archive|Out-Null}
$exported=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
function CopyRaw([string]$Source,[string]$Relative){
 $file=Get-Item -LiteralPath $Source -Force
 if($file.PSIsContainer-or $file.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Linked or nonfile raw source'}
 $target=[IO.Path]::GetFullPath((Join-Path $archive $Relative))
 if(-not $target.StartsWith($archive+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Archive export escaped'}
 New-Item -ItemType Directory (Split-Path $target -Parent) -Force|Out-Null
 $bytes=[IO.File]::ReadAllBytes($file.FullName)
 if(Test-Path -LiteralPath $target){if((Get-FileHash -LiteralPath $target).Hash-cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))){throw ('Partial export byte mismatch: '+$Relative)}}else{[IO.File]::WriteAllBytes($target,$bytes)}
 $null=$exported.Add($Relative)
}
CopyRaw (Join-Path $repo Cargo.lock) Cargo.lock.snapshot
CopyRaw (Join-Path $repo docs/performance/2026-12-07-stack-cpu/native-tools.json) native-tools.json
CopyRaw (Join-Path $own environment.json) environment.json
$policy=[ordered]@{schema=1;runtimes=@{baseline='51437a285c77dbcb9a8f33f7a57cbb1684417b51';diagnostic='da06f955b86aaf58a8f60a693604e58fea5cf5e0';candidate='738a8b7a00c3dd9ea02b276474797c42a633cb3f'};candidate_accepted=($cv.accepted-and $rv.accepted-and $accessAccepted);builds=@();cohorts=@();attempts=@();files=[ordered]@{};current_tools=[ordered]@{}}
foreach($phase in 'diagnosis','comparison'){
 $kinds=if($phase-ceq 'diagnosis'){@('access','symbol')}else{@('cpu','symbol','access','parse-allocation','constructor-growth')}
 $variants=if($phase-ceq 'diagnosis'){@('baseline')}else{@('baseline','candidate')}
 foreach($v in $variants){foreach($k in $kinds){
  $base=Join-Path $own ($phase+'-builds/'+$v);$prefix='builds/'+$phase+'/'+$v
  foreach($suffix in '-build.json','-build.log','-cargo.jsonl'){CopyRaw (Join-Path $base ($k+$suffix)) ($prefix+'/'+$k+$suffix)}
  $b=Get-Content -LiteralPath (Join-Path $base ($k+'-build.json')) -Raw|ConvertFrom-Json
  $entry=[ordered]@{id="$phase/$v/$k";variant=$v;kind=$k;controller_commit=$b.controller_commit;manifest="$prefix/$k-build.json";artifact="$prefix/$k-cargo.jsonl"}
  if($k-ceq 'symbol'){
   $identity=Get-Phase8StackPdbIdentity ([IO.File]::ReadAllBytes((Join-Path $base symbol.exe))) ([IO.File]::ReadAllBytes((Join-Path $base symbol.pdb)))
   $certificate=[ordered]@{binary_sha256=(Get-FileHash -LiteralPath (Join-Path $base symbol.exe)).Hash;pdb_sha256=(Get-FileHash -LiteralPath (Join-Path $base symbol.pdb)).Hash;identity=$identity}
   $certPath=Join-Path $archive ($prefix+'/symbol-debug.json')
   if(Test-Path -LiteralPath $certPath){$old=Get-Content -LiteralPath $certPath -Raw|ConvertFrom-Json;foreach($key in $certificate.Keys){if($old.$key-cne $certificate[$key]){throw 'Partial PE/PDB certificate differs'}}}else{$certificate|ConvertTo-Json|Set-Content -LiteralPath $certPath}
   $null=$exported.Add($prefix+'/symbol-debug.json')
   $entry.debug_identity=$prefix+'/symbol-debug.json'
  }
  $policy.builds+=@($entry)
 }}
}
$cohorts=@(
 @{id='failed-access';group='diagnosis-access';directory='diagnosis-access';phase='diagnosis';state='failed'},
 @{id='diagnosis-access';group='diagnosis-access';directory='diagnosis-access-r1';phase='diagnosis';state='complete'},
 @{id='diagnosis-native';group='diagnosis-native';directory='diagnosis-native';phase='diagnosis';state='complete'}
)
foreach($g in 'cpu','events','controls','diagnostics','access','native'){$cohorts+=@(@{id=$g;group=$g;directory=('comparison-'+$g);phase='comparison';state='complete'})}
$allowed=@('capture.json','process.json','cpu.csv','stdout.log','stderr.log','verification.json','result.json','sampler.json','profile.sleepy','Callstacks.txt','IPCounts.txt','Stats.txt','Symbols.txt','Version 0.90 required','stacks.csv','samples.json')
foreach($cohort in $cohorts){
 $policy.cohorts+=@($cohort);$base=Join-Path $own $cohort.directory
 foreach($file in 'schedule.csv','catalog.csv'){CopyRaw (Join-Path $base $file) ($cohort.directory+'/'+$file)}
 $catalog=@(Import-Csv -LiteralPath (Join-Path $base catalog.csv));$schedule=@(Get-Phase8SecondpassSchedule $cohort.group)
 if($cohort.state-ceq 'complete'-and ($catalog.Count-ne $schedule.Count-or @($catalog|Where-Object status -CNE completed).Count)){throw 'Incomplete cohort cannot freeze'}
 for($i=0;$i-lt $catalog.Count;$i++){
  $row=$catalog[$i];$s=$schedule[$i];foreach($key in 'sequence','fixture','route','cycle','variant','kind','directory'){if([string]$row.$key-cne [string]$s.$key){throw 'Catalog changed schedule'}}
  $source=Join-Path $base $row.directory;$relative=$cohort.directory+'/'+$row.directory
  foreach($item in Get-ChildItem -LiteralPath $source -Force){
   if($item.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Linked attempt child'}
   if($item.PSIsContainer){if($item.Name-cnotin @('producer','profiler-temp')){throw 'Unexpected attempt directory'};continue}
   if($item.Name-cnotin $allowed){throw ('Unexpected raw file: '+$item.Name)}
   CopyRaw $item.FullName ($relative+'/'+$item.Name)
  }
  $c=Get-Content -LiteralPath (Join-Path $source capture.json) -Raw|ConvertFrom-Json
  $policy.attempts+=@([ordered]@{cohort=$cohort.id;group=$cohort.group;directory=$relative;scheduled_directory=$row.directory;build=($cohort.phase+'/'+$row.variant+'/'+$row.kind);status=$row.status;error=$row.error;controller_commit=$c.controller_commit})
 }
}
foreach($file in Get-ChildItem -LiteralPath $own -File -Filter '*.log'|Where-Object Name -NotLike 'freeze*.log'|Sort-Object Name){CopyRaw $file.FullName ('checks/'+$file.Name)}
CopyRaw (Join-Path $own freeze-archive.ps1) checks/freeze-archive.ps1
$testContext=[ordered]@{correctness_original='ff95f64d10f58f64be1a0b2cd7faf4da35b1eda6';correctness_reviewed='cdcf103dc7a46b70b4e352baf3bafadc51f1eccf';main='51437a285c77dbcb9a8f33f7a57cbb1684417b51';capture_fixes='61743542a10e4ee18d223fc5c095ded91dbc7abc';diagnostic='da06f955b86aaf58a8f60a693604e58fea5cf5e0';live_observation='eee75b3c52ffc20be5e2b34ab36df662c13e6d56';candidate='738a8b7a00c3dd9ea02b276474797c42a633cb3f';note='Logs are original console files. Empty PowerShell RED files are retained as empty, not represented as full error transcripts; terminating errors were observed directly in the host. Candidate budget RED and Rust compiler/test logs are nonempty.'}
$testContext|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $archive checks/source-context.json)
$null=$exported.Add('checks/source-context.json')
$actual=@(Get-ChildItem -LiteralPath $archive -File -Recurse|ForEach-Object {[IO.Path]::GetRelativePath($archive,$_.FullName).Replace('\','/')})
if((Compare-Object -CaseSensitive @($actual|Sort-Object) @($exported|Sort-Object))){throw 'Partial export contains an unaccounted file'}
foreach($file in Get-ChildItem -LiteralPath $archive -File -Recurse|Sort-Object FullName){$key=[IO.Path]::GetRelativePath($archive,$file.FullName).Replace('\','/');$policy.files[$key]=(Get-FileHash -LiteralPath $file.FullName).Hash}
@{schema=1;files=$policy.files}|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $archive raw.manifest.json)
$policy|ConvertTo-Json -Depth 30|Set-Content -LiteralPath (Join-Path $repo scripts/phase8-secondpass-inventory.json)
$cv|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $own cpu-verdict.json)
$rv|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $own resource-verdict.json)
"Frozen $($policy.files.Count) raw files/$($policy.attempts.Count) attempts; candidate accepted=$($policy.candidate_accepted)"
