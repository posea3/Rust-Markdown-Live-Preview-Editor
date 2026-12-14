#Requires -Version 7.3
param([switch]$ModelsOnly)
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-metadata-evidence.ps1)
$stamp=[DateTimeOffset]::Parse('2026-12-14T00:00:00.0000000+00:00');$start=$stamp.UtcDateTime.ToFileTimeUtc();$cases=0
$utc='2026-12-14T00:00:00.0000000+00:00'
if((Get-Phase8MetadataStartedUtc ('{"started_utc":"'+$utc+'"}'))-cne$utc){throw 'Original JSON UTC string was not preserved'};$cases++
foreach($json in '{"started_utc":1}','{"started_utc":"12/14/2026"}','{"started_utc":"2026-12-14T00:00:00.0000000+09:00"}','{}','{"started_utc":"2026-12-14T00:00:00.0000000+00:00","started_utc":"2026-12-14T00:00:00.0000000+00:00"}'){
 $bad=$false;try{$null=Get-Phase8MetadataStartedUtc $json}catch{$bad=$true};if(-not$bad){throw 'Malformed original JSON timestamp admitted'};$cases++
}
$rows=@(1..2|ForEach-Object {[pscustomobject]@{group='diagnosis-cpu';cohort=('retry-'+$_);sequence=1;status='failed';included=$false;started_utc=$stamp.AddSeconds($_).ToString('o');run_id=($_.ToString('x32'));pid=0;start=0;end=0}})
Assert-Phase8MetadataHistory $rows;$cases++
foreach($fault in 'empty-id','duplicate-id','invented-start','missing-exit','phase','repeat-cohort','included-failure','sequence','timestamp'){
 $copy=@($rows|ForEach-Object {$_.PSObject.Copy()})
 switch($fault){'empty-id'{$copy[1].run_id=''}'duplicate-id'{$copy[1].run_id=$copy[0].run_id}'invented-start'{$copy[1].start=1}'missing-exit'{$copy[1].pid=4;$copy[1].start=$start+30000000}phase{$copy[0].group='cpu'}'repeat-cohort'{$copy+=@($copy[0])}'included-failure'{$copy[1].included=$true}sequence{$copy[1].sequence=2}timestamp{$copy[1].started_utc=$copy[0].started_utc}}
 $bad=$false;try{Assert-Phase8MetadataHistory $copy}catch{$bad=$true};if(-not$bad){throw "Accepted metadata history $fault"};$cases++
}
if($ModelsOnly){"PASS: $cases metadata all-attempt/zero-sentinel history cases";exit}
$archive=Join-Path $repo docs/performance/2026-12-14-metadata-cpu
$p=Assert-Phase8MetadataInventory $archive $repo;$r=Read-Phase8MetadataArchive $archive $repo
if($r.observations.Count-ne193-or $r.history.Count-ne194-or $r.cpu_gates.Count-ne4-or $r.requests.Count-ne108-or $r.verdict.comparisons-ne164){throw 'Metadata canonical coverage differs'};$cases++
$buildEntry=@($p.builds|Where-Object id -CEQ 'diagnosis/baseline/metadata-cpu')[0]
$build=Get-Content -LiteralPath (Join-Path $archive $buildEntry.manifest) -Raw|ConvertFrom-Json -AsHashtable
$artifact=[IO.File]::ReadAllLines((Join-Path $archive $buildEntry.artifact));$sources=@{};$gitBytes=@{}
Assert-Phase8MetadataBuildCertificate $build $buildEntry $artifact $repo $p $sources $gitBytes;$cases++
foreach($fault in 'builder','source','features','runtime','compiler','command','lock','counter'){
 $copy=$build|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable;$lines=@($artifact)
 switch($fault){builder{$copy.builder_sha256='0'*64}source{$copy.source_sha256['crates/mdedit-markdown/src/lib.rs']='0'*64}features{$copy.features='consumer-kernel,metadata-profiling'}runtime{$copy.runtime_commit=$p.runtimes.candidate}compiler{$copy.recipe.compiler_sha256='bad'}command{$copy.cargo_arguments+=@('--features','metadata-profiling')}lock{$copy.lock_sha256='0'*64}counter{
  $lines=@($artifact|ForEach-Object {$row=$_|ConvertFrom-Json -AsHashtable;if($row.reason-ceq'compiler-artifact'-and $row.target.name-ceq'mdedit_markdown'){$row.features+=@('metadata-profiling')};$row|ConvertTo-Json -Depth 25 -Compress})
 }}
 $bad=$false;try{Assert-Phase8MetadataBuildCertificate $copy $buildEntry $lines $repo $p $sources $gitBytes}catch{$bad=$true};if(-not$bad){throw "Accepted metadata build certificate $fault"};$cases++
}
$raw=@($p.files.Keys)
foreach($fault in 'missing','extra','case','hash','manifest'){
 $files=@($raw);$hashes=@{};foreach($key in $raw){$hashes[$key]=$p.files[$key]};$m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $archive raw.manifest.json)));$key=$raw[0]
 switch($fault){missing{$files=$files[1..($files.Count-1)]}extra{$files+=@('unregistered.log')}case{$files[0]=$files[0].ToUpperInvariant()}hash{$hashes[$key]='0'*64}manifest{$m.files.Remove($key)}}
 $bad=$false;try{Assert-Phase8SecondpassFileIdentity $files $m $p $hashes}catch{$bad=$true};if(-not$bad){throw "Accepted metadata raw $fault"};$cases++
}
Invoke-Phase8DiagnosticScratch $repo (Join-Path $repo target/phase-08-metadata-cpu/audit-models) {param($scratch)
 $table=Join-Path $scratch table.csv;$rows=@($r.deltas);$rows|Export-Csv $table -NoTypeInformation;Assert-Phase8StackTable $rows $table
 foreach($fault in 'value','order','columns'){
  $copy=@($rows|ForEach-Object {$_.PSObject.Copy()});switch($fault){value{$copy[0].delta++}order{$copy=@($copy[1],$copy[0])+$copy[2..($copy.Count-1)]}columns{$copy=@($copy|Select-Object fixture,group,route,cycle,metric,baseline,candidate,delta,percent)}}
  $copy|Export-Csv $table -NoTypeInformation;$bad=$false;try{Assert-Phase8StackTable $rows $table}catch{$bad=$true};if(-not$bad){throw "Accepted metadata published $fault"}
 }
 $verdictPath=Join-Path $scratch verdict.json
 foreach($fault in 'decision','type','duplicate'){
  $text=$r.verdict|ConvertTo-Json -Depth 8
  switch($fault){decision{$text=$text.Replace(('"candidate_accepted": '+$r.verdict.candidate_accepted.ToString().ToLowerInvariant()),('"candidate_accepted": '+(-not$r.verdict.candidate_accepted).ToString().ToLowerInvariant()))}type{$text=$text.Replace('"valid": 193','"valid": "193"')}duplicate{$text=$text.Replace('"schema": 1','"schema": 1, "schema": 1')}}
  [IO.File]::WriteAllText($verdictPath,$text);$bad=$false;try{Assert-Phase8StackVerdict $r.verdict $verdictPath}catch{$bad=$true};if(-not$bad){throw "Accepted metadata verdict $fault"}
 }
}
$relocated=Join-Path $repo ('target/phase-08-metadata-cpu/tests/relocation-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($relocated)|Out-Null
foreach($key in @($p.files.Keys)+@('raw.manifest.json')){
 $to=Join-Path $relocated $key;[IO.Directory]::CreateDirectory((Split-Path $to -Parent))|Out-Null
 [IO.File]::WriteAllBytes($to,[IO.File]::ReadAllBytes((Join-Path $archive $key)))
}
$copy=Read-Phase8MetadataArchive $relocated $repo
if(($copy.verdict|ConvertTo-Json -Depth 8 -Compress)-cne($r.verdict|ConvertTo-Json -Depth 8 -Compress)){throw 'Metadata relocated verdict differs'};$cases++
$original=Join-Path $relocated diagnosis-ordinary/diagnosis-ordinary-01-baseline-mixed-1mb-parse
Assert-Phase8MetadataOriginalValidationFailure $original $repo 'Metadata successful workload has stderr';$cases++
$vPath=Join-Path $original verification.json;$bytes=[IO.File]::ReadAllBytes($vPath)
$v=Get-Content -LiteralPath $vPath -Raw|ConvertFrom-Json -AsHashtable;$v.valid=$true;$v|ConvertTo-Json|Set-Content -LiteralPath $vPath
$bad=$false;try{Assert-Phase8MetadataOriginalValidationFailure $original $repo 'Metadata successful workload has stderr'}catch{$bad=$true};if(-not$bad){throw 'Original failed attempt became valid'};$cases++
[IO.File]::WriteAllBytes($vPath,$bytes)
[IO.File]::AppendAllText((Join-Path $original stdout.log),'tamper')
$bad=$false;try{$null=Assert-Phase8MetadataInventory $relocated $repo}catch{$bad=$true};if(-not$bad){throw 'Relocated raw-byte tamper admitted'};$cases++
"PASS: $($cases+6) metadata history/build/feature/raw/table/verdict/relocation regressions; all originals unchanged"
