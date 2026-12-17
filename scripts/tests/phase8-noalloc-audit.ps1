#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-noalloc-evidence.ps1)
$archive=Join-Path $repo docs/performance/2026-12-13-noalloc-editor
$p=Assert-Phase8NoallocInventory $archive $repo;$r=Read-Phase8NoallocArchive $archive $repo
if($r.observations.Count-ne 169-or $r.editor.Count-ne 40-or $r.cpu_gates.Count-ne 4-or $r.native_gates.Count-ne 72-or $r.requests.Count-ne 432-or $r.verdict.comparisons-ne 152){throw 'Noalloc canonical coverage differs'};$cases=1
$raw=@($p.files.Keys)
foreach($fault in 'missing','extra','case','hash','manifest'){
 $files=@($raw);$hashes=@{};foreach($key in $raw){$hashes[$key]=$p.files[$key]};$m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $archive raw.manifest.json)));$key=$raw[0]
 switch($fault){missing{$files=$files[1..($files.Count-1)]}extra{$files+=@('unregistered.log')}case{$files[0]=$files[0].ToUpperInvariant()}hash{$hashes[$key]='0'*64}manifest{$m.files.Remove($key)}}
 $bad=$false;try{Assert-Phase8SecondpassFileIdentity $files $m $p $hashes}catch{$bad=$true};if(-not $bad){throw "Accepted raw $fault"};$cases++
}
Invoke-Phase8DiagnosticScratch $repo (Join-Path $repo target/phase-08-noalloc-editor/audit-models) {param($scratch)
 $table=Join-Path $scratch table.csv;$rows=@($r.deltas);$rows|Export-Csv $table -NoTypeInformation;Assert-Phase8StackTable $rows $table
 foreach($fault in 'value','order','columns'){
  $copy=@($rows|ForEach-Object {$_.PSObject.Copy()});switch($fault){value{$copy[0].delta++}order{$copy=@($copy[1],$copy[0])+$copy[2..($copy.Count-1)]}columns{$copy=@($copy|Select-Object fixture,group,route,cycle,metric,baseline,candidate,delta,percent)}}
  $copy|Export-Csv $table -NoTypeInformation;$bad=$false;try{Assert-Phase8StackTable $rows $table}catch{$bad=$true};if(-not $bad){throw "Accepted published $fault"}
 }
 $verdictPath=Join-Path $scratch verdict.json;$r.verdict|ConvertTo-Json -Depth 8|Set-Content $verdictPath;Assert-Phase8StackVerdict $r.verdict $verdictPath
 foreach($fault in 'decision','type','duplicate'){
  $text=$r.verdict|ConvertTo-Json -Depth 8
  switch($fault){decision{$text=$text.Replace(('"candidate_accepted": '+$r.verdict.candidate_accepted.ToString().ToLowerInvariant()),('"candidate_accepted": '+(-not $r.verdict.candidate_accepted).ToString().ToLowerInvariant()))}type{$text=$text.Replace('"valid": 169','"valid": "169"')}duplicate{$text=$text.Replace('"schema": 1','"schema": 1, "schema": 1')}}
  [IO.File]::WriteAllText($verdictPath,$text);$bad=$false;try{Assert-Phase8StackVerdict $r.verdict $verdictPath}catch{$bad=$true};if(-not $bad){throw "Accepted verdict $fault"}
 }
}
'PASS:12 noalloc raw membership/table/verdict regressions;original archives unchanged'
