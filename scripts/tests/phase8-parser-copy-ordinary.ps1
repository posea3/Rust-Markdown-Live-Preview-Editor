#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-parser-copy-text-diagnostics.ps1)
$source=Join-Path $repo docs/performance/2026-12-06-parser-copy-text-ordinary;$original=Join-Path $repo docs/performance/2026-12-06-parser-copy-text-diagnostics
$null=Test-Phase8ParserCopyOrdinaryArchive $source $repo $original;$cases=1
$rows=@(Get-Phase8ParserCopyOrdinaryRows $source)
if($rows.Count-ne 12-or @($rows|Group-Object fixture|Where-Object {$_.Count-ne 2-or @($_.Group.syntax_digest|Select-Object -Unique).Count-ne 1}).Count){throw 'Ordinary full-snapshot semantic pair coverage differs'};$cases++
Assert-Phase8ParserCopyTextTable $rows (Join-Path $repo docs/performance/2026-12-06-parser-copy-text-ordinary.csv);$cases++
$own=Join-Path $repo ('target/phase-08-parser-copy-text-costs/ordinary-tests-'+[guid]::NewGuid().ToString('N'))
foreach($fault in 'missing','outcome','rehash'){
 $dir=Join-Path $own $fault;New-Item -ItemType Directory $dir -Force|Out-Null;Copy-Item -Path (Join-Path $source '*') -Destination $dir -Recurse
 $path=Join-Path $dir raw.manifest.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 if($fault-ceq 'missing'){Remove-Item -LiteralPath (Join-Path $dir capture.log)}
 elseif($fault-ceq 'outcome'){$m.attempts[0].status='timeout'}
 else{Add-Content (Join-Path $dir capture.log) modified;$m.files['capture.log']=(Get-FileHash (Join-Path $dir capture.log)).Hash}
 $m|ConvertTo-Json -Depth 8|Set-Content $path
 $failure=$null;try{Test-Phase8ParserCopyOrdinaryArchive $dir $repo $original|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Parser copy*'){throw "Ordinary frozen evidence mutation accepted: $fault / $failure"};$cases++
}
"PASS: $cases ordinary parse source/feature/semantic/raw-inventory cases"
