#Requires -Version 7.3
param([string]$CpuEvidence,[string]$AllocationEvidence,[ValidateSet(1,2,3,4,5)][int]$Protocol=1,[string]$ScratchRoot,[switch]$ExpectedCpuSpeedup)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo scripts/phase8-edit-costs-audit.ps1
if(Test-Path -LiteralPath $helper){. $helper}
$expectedColumns='cohort,measurement,fixture,role,policy,allocation_measured,seq,parent,kind,sample,stage,wall_ns,user_ns,kernel_ns,process_ns,observer_ns,allocations,deallocations,reallocations,bytes_allocated,bytes_deallocated,bytes_reallocated,source_calls,source_input_bytes,source_chunks,source_wall_ns,source_generation,source_overflowed'
if($Protocol-ge 2){$expectedColumns+=',work_generation,grapheme_passes,grapheme_bytes,boundary_emits,owner_queries,reveal_groups,reveal_slots,work_overflowed'}
if($Protocol-ge 3){$expectedColumns+=',inline_groups,markdown_generation,parse_events,parse_nodes,scan_candidates,scan_accepted,scan_match_slots,markdown_overflowed'}
if((@(Get-Phase8EditCostStageColumns -Protocol $Protocol)-join ',')-cne $expectedColumns){throw 'Edit-cost stable stage column contract differs'}
if(-not $ScratchRoot){$ScratchRoot=if($Protocol-ge 3){'target/phase-08-group-parse-scan-costs'}elseif($Protocol-eq 2){'target/phase-08-grapheme-reveal-costs'}else{'target/phase-08-edit-source-costs'}}
$testBoundary=if([IO.Path]::IsPathRooted($ScratchRoot)){[IO.Path]::GetFullPath($ScratchRoot)}else{[IO.Path]::GetFullPath((Join-Path $repo $ScratchRoot))}
if(-not $testBoundary.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Edit-cost test scratch outside repository'}
$root=Join-Path $testBoundary ('audit-model-'+[guid]::NewGuid().ToString('N'))
$cpu=Join-Path $root cpu;$allocation=Join-Path $root allocation
foreach($dir in @($cpu,$allocation)){New-Item -ItemType Directory -Path $dir -Force|Out-Null;[IO.File]::WriteAllText((Join-Path $dir verification.json),'sentinel')}
$failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory $cpu -AllocationDirectory $allocation -Repository $repo -Protocol $Protocol|Out-Null}catch{$failure=$_.Exception.Message}
if(-not $failure-or $failure-notlike '*Edit-cost*'-or [IO.File]::ReadAllText((Join-Path $cpu verification.json))-cne 'sentinel'-or [IO.File]::ReadAllText((Join-Path $allocation verification.json))-cne 'sentinel'){throw "Ownership failure touched unowned outputs or failed for unrelated reason: $failure"}
$cases=1
foreach($kind in @('cpu','allocation')){[IO.File]::WriteAllText((Join-Path (Join-Path $root $kind) '.edit-cost-archive'),('phase8-edit-costs-v'+$Protocol+'/'+$kind))}
$failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory $cpu -AllocationDirectory $allocation -Repository $repo -Protocol $Protocol|Out-Null}catch{$failure=$_.Exception.Message}
if(-not $failure-or $failure-notlike '*Edit-cost*'-or (Test-Path -LiteralPath (Join-Path $cpu verification.json))-or (Test-Path -LiteralPath (Join-Path $allocation verification.json))){throw 'Owned invalid archive retained a certificate'};$cases++
foreach($dir in @($cpu,$allocation)){[IO.File]::WriteAllText((Join-Path $dir verification.json),'sentinel')}
$outside=Join-Path $root external;New-Item -ItemType Directory $outside|Out-Null;[IO.File]::WriteAllText((Join-Path $outside external.txt),'preserve')
$linked=$false
try{$type=if($IsWindows){'Junction'}else{'SymbolicLink'};New-Item -ItemType $type -Path (Join-Path $cpu linked) -Target $outside -ErrorAction Stop|Out-Null;$linked=$true}catch{Write-Output 'SKIP link creation unavailable in this host'}
if($linked){
 $failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory $cpu -AllocationDirectory $allocation -Repository $repo -Protocol $Protocol|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'-or [IO.File]::ReadAllText((Join-Path $cpu verification.json))-cne 'sentinel'-or [IO.File]::ReadAllText((Join-Path $outside external.txt))-cne 'preserve'){throw 'Linked tree touched unowned output'};$cases++
}
if($CpuEvidence-and $AllocationEvidence){
 $canonicalCpu=(Resolve-Path -LiteralPath $CpuEvidence).ProviderPath;$canonicalAllocation=(Resolve-Path -LiteralPath $AllocationEvidence).ProviderPath
 $copyRoot=Join-Path $root valid;New-Item -ItemType Directory $copyRoot|Out-Null
 Copy-Item -LiteralPath $canonicalCpu -Destination (Join-Path $copyRoot cpu) -Recurse -Force;Copy-Item -LiteralPath $canonicalAllocation -Destination (Join-Path $copyRoot allocation) -Recurse -Force
 $cc=Join-Path $copyRoot cpu;$aa=Join-Path $copyRoot allocation
 $verified=Invoke-Phase8EditCostAudit -CpuDirectory $cc -AllocationDirectory $aa -Repository $repo -Protocol $Protocol
 if($Protocol-ge 2){Assert-Phase8TraversalPublishedVerdict $verified -ExpectedSpeedup ([bool]$ExpectedCpuSpeedup)}
 if($verified.cohorts-ne 24){throw 'Verbatim positive archive membership differs'};$cases++
 foreach($dir in @($cc,$aa)){
  if($Protocol-lt 3-and (Get-Content (Join-Path $dir proofs.csv) -TotalCount 1)-like '*extension_heap_bytes*'){throw 'Edit-cost old protocol exported an unmeasured extension metric'}
  if($Protocol-eq 1-and (Get-Content (Join-Path $dir proofs.csv) -TotalCount 1)-like '*reveal_heap_bytes*'){throw 'Edit-cost V1 exported an unmeasured retained metric'}
  if(((Get-Content (Join-Path $dir stages.csv) -TotalCount 1)-replace '"','')-cne $expectedColumns){throw 'Edit-cost actual stage CSV column order differs'}
 }
 foreach($fault in @('raw','raw-extra','hidden','cohort','kind','source','recipe','lock','tool','row-missing','row-replay','proof','outcome','lifetime','manifest-traversal')){
  $caseRoot=Join-Path $root $fault;New-Item -ItemType Directory $caseRoot|Out-Null
  Copy-Item -LiteralPath $canonicalCpu -Destination (Join-Path $caseRoot cpu) -Recurse -Force;Copy-Item -LiteralPath $canonicalAllocation -Destination (Join-Path $caseRoot allocation) -Recurse -Force
  $left=Join-Path $caseRoot cpu;$right=Join-Path $caseRoot allocation;$target=Join-Path $left edit-0-total-baseline
  $rehash=@()
  switch($fault){
   raw{Add-Content (Join-Path $target stdout.log) 'torn'}
   raw-extra{Set-Content (Join-Path $target unexpected.txt) extra}
   hidden{[IO.File]::WriteAllText((Join-Path $left '.unexpected'),'hidden')}
   cohort{$path=Join-Path $target capture.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.fixture='mixed-10kb';$m|ConvertTo-Json|Set-Content $path;$rehash+= 'edit-0-total-baseline/capture.json'}
   kind{$path=Join-Path $target capture.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.measurement='allocation';$m|ConvertTo-Json|Set-Content $path;$rehash+= 'edit-0-total-baseline/capture.json'}
   source{$path=Join-Path $left cpu-build.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.source_sha256['Cargo.toml']='0'*64;$m|ConvertTo-Json -Depth 8|Set-Content $path;$rehash+='cpu-build.json'}
   recipe{$path=Join-Path $left cpu-build.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.recipe_sha256='0'*64;$m|ConvertTo-Json -Depth 8|Set-Content $path;$rehash+='cpu-build.json'}
   lock{Add-Content (Join-Path $left Cargo.lock.snapshot) '#bad';$rehash+='Cargo.lock.snapshot'}
   tool{$path=Join-Path $left validation.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.tool_sha256['scripts/phase8-edit-costs.ps1']='0'*64;$m|ConvertTo-Json -Depth 5|Set-Content $path}
   row-missing{$path=Join-Path $target stdout.log;$lines=@(Get-Content $path);$removed=$false;$lines=@(foreach($line in $lines){if(-not $removed-and $line-like 'ROW,*edit_total,*'){$removed=$true;continue};$line});[IO.File]::WriteAllLines($path,$lines);$rehash+='edit-0-total-baseline/stdout.log'}
   row-replay{$path=Join-Path $target stdout.log;$lines=@(Get-Content $path);$lines=$lines[0..($lines.Count-2)]+@(@($lines|Where-Object {$_-like 'ROW,*edit_total,*'})[0],$lines[-1]);[IO.File]::WriteAllLines($path,$lines);$rehash+='edit-0-total-baseline/stdout.log'}
   proof{$path=Join-Path $target stdout.log;$text=[IO.File]::ReadAllText($path).Replace(',sample,0,edit,1,',',sample,0,edit,2,');[IO.File]::WriteAllText($path,$text);$rehash+='edit-0-total-baseline/stdout.log'}
   outcome{$path=Join-Path $target process.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.status='timeout';$m|ConvertTo-Json|Set-Content $path;$rehash+='edit-0-total-baseline/process.json'}
   lifetime{$path=Join-Path $target process.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.process_creation_100ns='1';$m|ConvertTo-Json|Set-Content $path;$rehash+='edit-0-total-baseline/process.json'}
   manifest-traversal{$path=Join-Path $left raw.manifest.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.files['../outside']='0'*64;$m|ConvertTo-Json -Depth 5|Set-Content $path}
  }
  if($rehash.Count){$path=Join-Path $left raw.manifest.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;foreach($file in $rehash){$m.files[$file]=(Get-FileHash (Join-Path $left $file)).Hash};$m|ConvertTo-Json -Depth 5|Set-Content $path}
  $failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory $left -AllocationDirectory $right -Repository $repo -Protocol $Protocol|Out-Null}catch{$failure=$_.Exception.Message}
  if(-not $failure-or $failure-notlike '*Edit-cost*'-or (Test-Path -LiteralPath (Join-Path $left verification.json))-or (Test-Path -LiteralPath (Join-Path $right verification.json))){throw "Archive mutation accepted/stale/unrelated failure: $fault / $failure"};$cases++
 }
 # Inject only an OS-style move failure; all archive parsing, files and moves
 # before that point are real. Failure after one certificate must roll back both.
 $publishRoot=Join-Path $root publish-failure;New-Item -ItemType Directory $publishRoot|Out-Null
 Copy-Item -LiteralPath $canonicalCpu -Destination (Join-Path $publishRoot cpu) -Recurse -Force;Copy-Item -LiteralPath $canonicalAllocation -Destination (Join-Path $publishRoot allocation) -Recurse -Force
 $script:editPublishMoves=0
 function Move-Item {
  param([string]$LiteralPath,[string]$Destination)
  $script:editPublishMoves++
  if($script:editPublishMoves-eq 12){throw 'Edit-cost simulated publication move failure'}
  Microsoft.PowerShell.Management\Move-Item -LiteralPath $LiteralPath -Destination $Destination
 }
 $failure=$null
 try{Invoke-Phase8EditCostAudit -CpuDirectory (Join-Path $publishRoot cpu) -AllocationDirectory (Join-Path $publishRoot allocation) -Repository $repo -Protocol $Protocol|Out-Null}catch{$failure=$_.Exception.Message}finally{Remove-Item -LiteralPath Function:Move-Item}
 if($failure-notlike '*simulated publication*'-or $script:editPublishMoves-ne 12){throw "Publication fault did not reach the second certificate: $failure"}
 foreach($kind in @('cpu','allocation')){
  $path=Join-Path $publishRoot $kind
  foreach($name in @('verification.json','comparison.json','roots.csv','stages.csv','proofs.csv','cohorts.csv')){if((Test-Path -LiteralPath (Join-Path $path $name))-or (Test-Path -LiteralPath (Join-Path $path ('.'+$name+'.pending')))){throw 'Partial publication survived rollback'}}
  $pins=Get-Content (Join-Path $path raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
  foreach($file in $pins.files.Keys){if((Get-FileHash -LiteralPath (Join-Path $path $file)).Hash-cne $pins.files[$file]){throw 'Publication failure touched raw bytes'}}
 }
 $cases++
 foreach($fault in @('original-states','warmup','control-both','role-pair-both')){
  $caseRoot=Join-Path $root $fault;New-Item -ItemType Directory $caseRoot|Out-Null
  Copy-Item -LiteralPath $canonicalCpu -Destination (Join-Path $caseRoot cpu) -Recurse -Force;Copy-Item -LiteralPath $canonicalAllocation -Destination (Join-Path $caseRoot allocation) -Recurse -Force
  foreach($kind in @('cpu','allocation')){
   $dir=Join-Path $caseRoot $kind;$cohorts=if($fault-ceq 'role-pair-both'){@('edit-0-stages-baseline','edit-0-stages-optimized')}else{@('control-10kb-optimized')}
   $pinsPath=Join-Path $dir raw.manifest.json;$pins=Get-Content $pinsPath -Raw|ConvertFrom-Json -AsHashtable
   foreach($cohort in $cohorts){
    $wirePath=Join-Path $dir ($cohort+'/stdout.log');$lines=@(Get-Content $wirePath)
    for($i=0;$i-lt $lines.Count;$i++){
     $parts=$lines[$i]-split ','
     if($parts[0]-cne 'PROOF'){continue}
     $change=if($fault-ceq 'original-states'){$parts[5]-cin @('before','reset')}elseif($fault-ceq 'warmup'){$parts[3]-ceq 'warmup'-and $parts[5]-ceq 'edit'}else{$parts[5]-ceq 'edit'}
     if($change){$parts[11]='1';$lines[$i]=$parts-join ','}
    }
    [IO.File]::WriteAllLines($wirePath,$lines);$pins.files[$cohort+'/stdout.log']=(Get-FileHash $wirePath).Hash
   }
   $pins|ConvertTo-Json -Depth 8|Set-Content -LiteralPath $pinsPath
  }
  $failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory (Join-Path $caseRoot cpu) -AllocationDirectory (Join-Path $caseRoot allocation) -Repository $repo -Protocol $Protocol|Out-Null}catch{$failure=$_.Exception.Message}
  if(-not $failure-or $failure-notlike '*Edit-cost*'-or (Test-Path (Join-Path $caseRoot cpu/pair-complete.json))){throw "Cross-run semantic mismatch certified: $fault / $failure"};$cases++
 }
}
Write-Output "PASS: $cases edit-cost ownership/actual archive regression cases"
