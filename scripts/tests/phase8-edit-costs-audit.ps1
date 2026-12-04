#Requires -Version 7.3
param([string]$CpuEvidence,[string]$AllocationEvidence)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo scripts/phase8-edit-costs-audit.ps1
if(Test-Path -LiteralPath $helper){. $helper}
$root=Join-Path $repo ('target/phase-08-edit-source-costs/audit-model-'+[guid]::NewGuid().ToString('N'))
$cpu=Join-Path $root cpu;$allocation=Join-Path $root allocation
foreach($dir in @($cpu,$allocation)){New-Item -ItemType Directory -Path $dir -Force|Out-Null;[IO.File]::WriteAllText((Join-Path $dir verification.json),'sentinel')}
$failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory $cpu -AllocationDirectory $allocation -Repository $repo|Out-Null}catch{$failure=$_.Exception.Message}
if(-not $failure-or $failure-notlike '*Edit-cost*'-or [IO.File]::ReadAllText((Join-Path $cpu verification.json))-cne 'sentinel'-or [IO.File]::ReadAllText((Join-Path $allocation verification.json))-cne 'sentinel'){throw "Ownership failure touched unowned outputs or failed for unrelated reason: $failure"}
$cases=1
foreach($kind in @('cpu','allocation')){[IO.File]::WriteAllText((Join-Path (Join-Path $root $kind) '.edit-cost-archive'),('phase8-edit-costs-v1/'+$kind))}
$failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory $cpu -AllocationDirectory $allocation -Repository $repo|Out-Null}catch{$failure=$_.Exception.Message}
if(-not $failure-or $failure-notlike '*Edit-cost*'-or (Test-Path -LiteralPath (Join-Path $cpu verification.json))-or (Test-Path -LiteralPath (Join-Path $allocation verification.json))){throw 'Owned invalid archive retained a certificate'};$cases++
foreach($dir in @($cpu,$allocation)){[IO.File]::WriteAllText((Join-Path $dir verification.json),'sentinel')}
$outside=Join-Path $root external;New-Item -ItemType Directory $outside|Out-Null;[IO.File]::WriteAllText((Join-Path $outside external.txt),'preserve')
$linked=$false
try{$type=if($IsWindows){'Junction'}else{'SymbolicLink'};New-Item -ItemType $type -Path (Join-Path $cpu linked) -Target $outside -ErrorAction Stop|Out-Null;$linked=$true}catch{Write-Output 'SKIP link creation unavailable in this host'}
if($linked){
 $failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory $cpu -AllocationDirectory $allocation -Repository $repo|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'-or [IO.File]::ReadAllText((Join-Path $cpu verification.json))-cne 'sentinel'-or [IO.File]::ReadAllText((Join-Path $outside external.txt))-cne 'preserve'){throw 'Linked tree touched unowned output'};$cases++
}
if($CpuEvidence-and $AllocationEvidence){
 $canonicalCpu=(Resolve-Path -LiteralPath $CpuEvidence).ProviderPath;$canonicalAllocation=(Resolve-Path -LiteralPath $AllocationEvidence).ProviderPath
 $copyRoot=Join-Path $root valid;New-Item -ItemType Directory $copyRoot|Out-Null
 Copy-Item -LiteralPath $canonicalCpu -Destination (Join-Path $copyRoot cpu) -Recurse -Force;Copy-Item -LiteralPath $canonicalAllocation -Destination (Join-Path $copyRoot allocation) -Recurse -Force
 $cc=Join-Path $copyRoot cpu;$aa=Join-Path $copyRoot allocation
 $verified=Invoke-Phase8EditCostAudit -CpuDirectory $cc -AllocationDirectory $aa -Repository $repo
 if($verified.cohorts-ne 24){throw 'Verbatim positive archive membership differs'};$cases++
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
  $failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory $left -AllocationDirectory $right -Repository $repo|Out-Null}catch{$failure=$_.Exception.Message}
  if(-not $failure-or $failure-notlike '*Edit-cost*'-or (Test-Path -LiteralPath (Join-Path $left verification.json))-or (Test-Path -LiteralPath (Join-Path $right verification.json))){throw "Archive mutation accepted/stale/unrelated failure: $fault / $failure"};$cases++
 }
}
Write-Output "PASS: $cases edit-cost ownership/actual archive regression cases"
