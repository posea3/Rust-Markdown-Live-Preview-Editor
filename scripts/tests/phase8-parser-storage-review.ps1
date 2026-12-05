#Requires -Version 7.3
param([ValidateSet('all','occurrences','binding','standalone')][string]$Case='all')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
$prefix=Join-Path $repo docs/performance/2026-12-06-parser-storage
$own=Join-Path $repo ('target/phase-08-parser-storage-costs/review-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $own|Out-Null
$cases=0
foreach($fault in @('sample','warmup','environment','run-id')){
 if(($Case-ceq 'occurrences'-and $fault-cnotin @('sample','warmup'))-or ($Case-ceq 'binding'-and $fault-cnotin @('environment','run-id'))-or $Case-ceq 'standalone'){continue}
 $dir=Join-Path $own $fault;New-Item -ItemType Directory $dir|Out-Null
 foreach($kind in 'cpu','allocation'){Copy-Item -LiteralPath ($prefix+'-'+$kind) -Destination (Join-Path $dir $kind) -Recurse}
 $left=Join-Path $dir cpu;$right=Join-Path $dir allocation
 $changed=@{}
 if($fault-cin @('sample','warmup')){
  $relative='control-10kb-baseline/stdout.log';$path=Join-Path $right $relative
  $lines=@(foreach($line in [IO.File]::ReadAllLines($path)){$p=$line-split ',';if($p[0]-ceq 'ROW'-and $p[7]-ceq 'edit_total'-and $p[5]-ceq $fault-and $p[6]-eq '0'){$p[9]=[string]([long]$p[9]+1)};$p-join ','})
  [IO.File]::WriteAllLines($path,$lines);$changed[$right]=@($relative)
 }elseif($fault-ceq 'environment'){
  foreach($side in @($left,$right)){$path=Join-Path $side environment.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.created_utc='2026-12-05T15:40:14.4090927+00:00';$m|ConvertTo-Json -Depth 8|Set-Content $path;$changed[$side]=@('environment.json')}
 }else{
  $cohort='control-10kb-baseline';$old=(Get-Content (Join-Path $left ($cohort+'/capture.json')) -Raw|ConvertFrom-Json).run_id;$new=[guid]::NewGuid().ToString('N')
  $changed[$left]=@('capture.json','process.json','cpu.csv','stdout.log','.edit-cost-run'|ForEach-Object {$cohort+'/'+$_})
  foreach($relative in $changed[$left]){$path=Join-Path $left $relative;[IO.File]::WriteAllText($path,[IO.File]::ReadAllText($path).Replace($old,$new))}
 }
 foreach($side in $changed.Keys){$path=Join-Path $side raw.manifest.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;foreach($relative in $changed[$side]){$m.files[$relative]=(Get-FileHash (Join-Path $side $relative)).Hash};$m|ConvertTo-Json -Depth 8|Set-Content $path}
 $failure=$null
 try{if($fault-cin @('sample','warmup')){Invoke-Phase8EditCostAudit $left $right $repo -Protocol 4|Out-Null}else{& ($prefix+'-cpu/audit-evidence.ps1') -CpuDirectory $left -AllocationDirectory $right|Out-Null}}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notmatch 'Edit-cost|Parser storage'-or (Test-Path (Join-Path $left pair-complete.json))){throw "Parser storage review mutation certified: $fault / $failure"};$cases++
}
if($Case-cin @('all','standalone')){
 $table=Join-Path $repo docs/performance/2026-12-06-parser-storage-standalone.csv
 if(-not (Test-Path -LiteralPath $table)){throw 'Parser storage standalone load/edit/peak comparison is missing'}
 . (Join-Path $repo scripts/phase8-parser-storage-diagnostics.ps1)
 Assert-Phase8ParserStorageStandalone ($prefix+'-diagnostics') $table;$cases++
 $bad=Join-Path $own standalone.csv;Copy-Item -LiteralPath $table -Destination $bad
 $rows=@(Import-Csv $bad);$rows[0].optimized=[string]([decimal]$rows[0].optimized+1);$rows|Export-Csv $bad -NoTypeInformation
 $failure=$null;try{Assert-Phase8ParserStorageStandalone ($prefix+'-diagnostics') $bad}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Parser storage*'){throw 'Parser storage standalone changed observation accepted'};$cases++
}
"PASS: $cases parser storage final review occurrence/binding/standalone cases"
