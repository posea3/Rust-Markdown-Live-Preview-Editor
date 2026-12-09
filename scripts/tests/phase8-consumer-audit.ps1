#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-consumer-evidence.ps1)
$archive=Join-Path $repo docs/performance/2026-12-09-consumer-build-drop
$p=Assert-Phase8ConsumerInventory $archive $repo
$r=Read-Phase8ConsumerArchive $archive $repo
$raw=@($p.files.Keys);if($raw.Count-lt 100-or $r.observations.Count-ne 158-or $r.verdict.direct_windows-ne 960){throw 'Consumer canonical coverage differs'};$cases=1
# Exercise the archive identity helper with its exact raw membership and hashes.
$m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $archive raw.manifest.json)))
foreach($fault in 'missing','extra','case','hash','manifest'){
 $files=@($raw);$hashes=@{};foreach($key in $p.files.Keys){$hashes[$key]=$p.files[$key]};$manifest=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $archive raw.manifest.json)));$key=$raw[0]
 switch($fault){missing{$files=$files[1..($files.Count-1)]}extra{$files+=@('unregistered.log')}case{$files[0]=$files[0].ToUpperInvariant()}hash{$hashes[$key]='0'*64}manifest{$manifest.files.Remove($key)}}
 $failed=$false;try{Assert-Phase8SecondpassFileIdentity $files $manifest $p $hashes}catch{$failed=$true};if(-not $failed){throw "Accepted raw $fault"};$cases++
}
Invoke-Phase8DiagnosticScratch $repo (Join-Path $repo target/phase-08-consumer-build-drop/audit-models) {param($scratch)
 $rows=@($r.deltas);$path=Join-Path $scratch table.csv;$rows|Export-Csv $path -NoTypeInformation
 Assert-Phase8StackTable $rows $path
 foreach($fault in 'value','order','columns'){
  $copy=@($rows|ForEach-Object {$_.PSObject.Copy()});switch($fault){value{$copy[0].delta++}order{$copy=@($copy[1],$copy[0])+$copy[2..($copy.Count-1)]}columns{$copy=@($copy|Select-Object fixture,group,route,cycle,metric,baseline,candidate,delta,percent)}}
  $copy|Export-Csv $path -NoTypeInformation;$failed=$false;try{Assert-Phase8StackTable $rows $path}catch{$failed=$true};if(-not $failed){throw "Accepted published $fault"}
 }
 $verdictPath=Join-Path $scratch verdict.json;$r.verdict|ConvertTo-Json -Depth 8|Set-Content $verdictPath;Assert-Phase8StackVerdict $r.verdict $verdictPath
 foreach($fault in 'decision','type','duplicate'){
  $text=$r.verdict|ConvertTo-Json -Depth 8
  switch($fault){decision{$text=$text.Replace('"candidate_accepted": false','"candidate_accepted": true')}type{$text=$text.Replace('"native_profiles": 0','"native_profiles": "0"')}duplicate{$text=$text.Replace('"schema": 1','"schema": 1, "schema": 1')}}
  [IO.File]::WriteAllText($verdictPath,$text);$failed=$false;try{Assert-Phase8StackVerdict $r.verdict $verdictPath}catch{$failed=$true};if(-not $failed){throw "Accepted verdict $fault"}
 }
}
'PASS: 12 consumer raw membership/table/verdict regressions; no archived bytes modified'
