#Requires -Version 7.3
param([string]$Directory)
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-stack-evidence.ps1)
if(-not $Directory){$Directory=Join-Path $repo docs/performance/2026-12-07-stack-cpu}
if(-not (Test-Path (Join-Path $Directory tool-source/license.txt))){throw 'Archived VerySleepy GPL license missing'}
$null=Assert-Phase8StackInventory $Directory $repo
$root=Assert-Phase8DiagnosticScratchRoot $repo (Join-Path $repo target/phase-08-stack-cpu-costs)
$token=[guid]::NewGuid().ToString('N');$own=Join-Path $root ('archive-tests-'+$token);New-Item -ItemType Directory $own|Out-Null
[IO.File]::WriteAllText((Join-Path $own .owner),$token);$copy=Join-Path $own archive;Copy-Item -LiteralPath $Directory -Destination $copy -Recurse
$passed=$false;$cases=1
try{
 $work=Join-Path $copy reproduction/repro-01-pre42-mixed-1mb
 $null=Read-Phase8StackWorkload $work;$cases++
 $path=Join-Path $work process.json;$original=[IO.File]::ReadAllBytes($path)
 foreach($fault in 'stderr','exit','cleanup'){
  try{$p=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;switch($fault){stderr{$p.stderr_complete=$false}exit{$p.exit_available=$false}cleanup{$p.cleanup_error='incomplete'}};$p|ConvertTo-Json|Set-Content $path
   $failed=$false;try{Read-Phase8StackWorkload $work|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted $fault"};$cases++
  }finally{[IO.File]::WriteAllBytes($path,$original)}
 }
 $manifest=Join-Path $copy raw.manifest.json;$manifestBytes=[IO.File]::ReadAllBytes($manifest)
 foreach($fault in 'same-run-wall','source','features','catalog','missing','extra','profile'){
  $relative=switch($fault){'same-run-wall'{'reproduction/repro-01-pre42-mixed-1mb/stdout.log'}source{'candidate-cpu/repro-01-pr42-mixed-1mb/capture.json'}features{'builds/candidate/candidate/parse-cpu-cargo.jsonl'}catalog{'candidate-cpu/catalog.csv'}missing{'native/1-pre42-mixed-1mb-parse/stderr.log'}extra{'forged.log'}profile{'native/1-pre42-mixed-1mb-parse/profile.sleepy'}}
  $path=Join-Path $copy $relative;$existed=Test-Path $path;[byte[]]$bytes=@();if($existed){$bytes=[IO.File]::ReadAllBytes($path)}
  try{
   switch($fault){
    'same-run-wall'{$lines=[IO.File]::ReadAllLines($path);$end=$lines[2]-split ',';$end[4]=[string]([long]$end[4]+1);$lines[2]=$end-join ',';[IO.File]::WriteAllLines($path,$lines)}
    source{$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.source_commit='f'*40;$m|ConvertTo-Json -Depth 8|Set-Content $path}
    features{Add-Content $path '{"reason":"compiler-artifact","features":["cost-profiling"]}'}
    catalog{$r=@(Import-Csv $path);$r[0..22]|Export-Csv $path -NoTypeInformation}
    missing{Remove-Item -LiteralPath $path}extra{Set-Content $path forged}profile{$b=[byte[]]$bytes.Clone();$b[0]=0;[IO.File]::WriteAllBytes($path,$b)}
   }
   $m=Get-Content $manifest -Raw|ConvertFrom-Json -AsHashtable;if(Test-Path $path){$m.files[$relative]=(Get-FileHash $path).Hash}else{$m.files.Remove($relative)};$m|ConvertTo-Json -Depth 8|Set-Content $manifest
   $failed=$false;try{Assert-Phase8StackInventory $copy $repo|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted rehashed $fault"};$cases++
  }finally{if($existed){[IO.File]::WriteAllBytes($path,$bytes)}elseif(Test-Path $path){Remove-Item -LiteralPath $path};[IO.File]::WriteAllBytes($manifest,$manifestBytes)}
 }
 $d=Join-Path $copy native/1-pre42-mixed-1mb-parse;$capture=Get-Content (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$process=Get-Content (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable
 $tools=Get-Content (Join-Path $copy native-tools.json) -Raw|ConvertFrom-Json -AsHashtable;$hash=$tools.files['sleepy/app/sleepy.exe']
 foreach($fault in 'pid','tool','coverage','module','lifetime'){
  $c=$capture.Clone();$p=$process.Clone();switch($fault){pid{$c.pid++}tool{$c.profiler_sha256='0'*64}coverage{$c.minimum_samples=99}module{$c.module_base='0'}lifetime{$p.process_exit_100ns='1'}}
  $failed=$false;try{Read-Phase8StackNative $d $c $p $null $hash|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted native $fault"};$cases++
 }
 $passed=$true;"PASS: $cases archive authority/rehash/workload/shutdown/native identity cases"
}finally{
 if($passed){
  $resolved=[IO.Path]::GetFullPath($own)
  if(-not $resolved.StartsWith($root+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)-or (Split-Path $resolved -Leaf)-cne ('archive-tests-'+$token)-or [IO.File]::ReadAllText((Join-Path $resolved .owner))-cne $token){throw 'Test scratch ownership differs'}
  $null=Assert-Phase8DiagnosticScratchRoot $repo $resolved
  if(@(Get-ChildItem -LiteralPath $resolved -Recurse -Force|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Test scratch linked child'}
  Remove-Item -LiteralPath $resolved -Recurse -Force
 }
}
