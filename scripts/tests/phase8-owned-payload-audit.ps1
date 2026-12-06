#Requires -Version 7.3
param([string]$Directory)
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-owned-payload-audit.ps1)
if(-not $Directory){$Directory=Join-Path $repo docs/performance/2026-12-06-owned-payload}
$null=Assert-Phase8OwnedPayloadInventory $Directory $repo;$cases=1
$own=Join-Path $repo ('target/phase-08-owned-payload-costs/archive-tests-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $own|Out-Null;$copy=Join-Path $own archive
Copy-Item -LiteralPath $Directory -Destination $copy -Recurse
$manifestPath=Join-Path $copy raw.manifest.json;$manifestBytes=[IO.File]::ReadAllBytes($manifestPath)
foreach($fault in 'same-id-wall','foreign-run','source','features','catalog','missing','extra'){
 $null=Assert-Phase8OwnedPayloadInventory $copy $repo
 $relative=switch($fault){'same-id-wall'{'baseline/parse-cpu-mixed-10kb/stdout.log'}'foreign-run'{'baseline/parse-cpu-mixed-10kb/capture.json'}source{'builds/baseline/parse-cpu-build.json'}features{'builds/baseline/parse-cpu-cargo.jsonl'}catalog{'baseline/catalog.csv'}missing{'baseline/parse-cpu-mixed-10kb/stderr.log'}extra{'invented.log'}}
 $path=Join-Path $copy $relative;$existed=Test-Path $path;[byte[]]$bytes=@();if($existed){$bytes=[IO.File]::ReadAllBytes($path)}
 try{
  switch($fault){
   'same-id-wall'{$lines=[IO.File]::ReadAllLines($path);$e=$lines[2]-split ',';$e[4]=[string]([long]$e[4]+1);$lines[2]=$e-join ',';[IO.File]::WriteAllLines($path,$lines)}
   'foreign-run'{$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.run_id='f'*32;$m|ConvertTo-Json -Depth 8|Set-Content $path}
   source{$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.source_commit='f'*40;$m|ConvertTo-Json -Depth 8|Set-Content $path}
   features{Add-Content $path '{"reason":"compiler-artifact","features":["cost-profiling"]}'}
   catalog{$rows=@(Import-Csv $path);$rows[0..40]|Export-Csv $path -NoTypeInformation}
   missing{Remove-Item -LiteralPath $path}extra{Set-Content $path forged}
  }
  $m=Get-Content $manifestPath -Raw|ConvertFrom-Json -AsHashtable
  if(Test-Path $path){$m.files[$relative]=(Get-FileHash $path).Hash}else{$m.files.Remove($relative)}
  $m|ConvertTo-Json -Depth 8|Set-Content $manifestPath
  $failed=$false;try{Assert-Phase8OwnedPayloadInventory $copy $repo|Out-Null}catch{$failed=$true}
  if(-not $failed){throw "Owned payload canonical accepted rehashed $fault"};$cases++
 }finally{if($existed){[IO.File]::WriteAllBytes($path,$bytes)}elseif(Test-Path $path){Remove-Item -LiteralPath $path};[IO.File]::WriteAllBytes($manifestPath,$manifestBytes)}
}
foreach($kind in 'parse-allocation','constructor-growth'){
 $fixture=if($kind-ceq 'parse-allocation'){'mixed-1mb'}else{'mixed-1mb'};$dir=Join-Path $Directory ('baseline/'+$kind+'-'+$fixture)
 $m=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
 $wire=[IO.File]::ReadAllLines((Join-Path $dir stdout.log));$cpu=@(Import-Csv (Join-Path $dir cpu.csv));$null=Read-Phase8OwnedPayload $wire $m $cpu $p;$cases++
 foreach($fault in @('run','cpu','lifetime')+$(if($kind-ceq 'parse-allocation'){@('strings','children')}else{@('growth-phases')})){
  $lines=@($wire);$a=$m.Clone();$b=$p.Clone();$c=($cpu|ConvertTo-Json)|ConvertFrom-Json -AsHashtable
  switch($fault){run{$b.run_id='f'*32}cpu{$c[1].user_100ns='9223372036854775807'}lifetime{$b.process_exit_100ns=$b.process_creation_100ns}strings{$s=$lines[4]-split ',';$s[7]='0';$lines[4]=$s-join ','}children{$s=$lines[14]-split ',';$s[5]='0';$lines[14]=$s-join ','}'growth-phases'{$g=$lines[3]-split ',';$g[15]=[string]([long]$g[13]+1);$lines[3]=$g-join ','}}
  $failed=$false;try{Read-Phase8OwnedPayload $lines $a $c $b|Out-Null}catch{$failed=$true};if(-not $failed){throw "Owned payload reader accepted $kind/$fault"};$cases++
 }
}
$table=Join-Path $own table.csv;$expected=@([pscustomobject]@{metric='process_ns';baseline=100;optimized=120;delta=20})
$expected|Export-Csv $table -NoTypeInformation;Assert-Phase8OwnedPayloadTable $expected $table;$cases++
$bad=@(Import-Csv $table);$bad[0].delta='-20';$bad|Export-Csv $table -NoTypeInformation
$failed=$false;try{Assert-Phase8OwnedPayloadTable $expected $table}catch{$failed=$true};if(-not $failed){throw 'Owned payload positive CPU regression was replaced'};$cases++
"PASS: $cases owned payload raw authority/wire/envelope/growth/publication cases"
