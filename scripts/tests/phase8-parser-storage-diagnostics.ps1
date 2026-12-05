#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-parser-storage-diagnostics.ps1)
$source=Join-Path $repo docs/performance/2026-12-06-parser-storage-diagnostics
Test-Phase8ParserStorageDiagnostics $source $repo|Out-Null
$cases=1
$captures=@(foreach($variant in 'baseline','candidate'){foreach($mode in 'normal','detail'){foreach($fixture in 'mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense'){
 [pscustomobject]@{variant=$variant;mode=$mode;fixture=$fixture;rows=@(Import-Csv (Join-Path $source ($variant+'-parse-'+$mode+'/'+$fixture+'.csv')))}
}}})
Assert-Phase8ParserStorageSemantics $captures;$cases++
foreach($fault in 'digest','missing','duplicate'){
 $bad=($captures|ConvertTo-Json -Depth 7)|ConvertFrom-Json -AsHashtable
 $rows=$bad[0].rows
 switch($fault){digest{$target=@($rows|Where-Object {$_.kind-ceq 'meta-sample'-and $_.stage-ceq 'syntax_digest_hi'-and $_.phase-ceq 'edit'})[0];$target['items']='0'}missing{$bad=$bad[1..23]}duplicate{$bad[23]=$bad[0]}}
 $failed=$false;try{Assert-Phase8ParserStorageSemantics $bad}catch{if($_.Exception.Message-notlike '*Parser storage*'){throw};$failed=$true}
 if(-not $failed){throw "Parser storage semantic mutation accepted: $fault"};$cases++
}
foreach($r in @(@(2753,'baseline',4096),@(2753,'candidate',3072),@(27585,'candidate',32768),@(275841,'candidate',393216),@(750006,'candidate',786432),@(3,'candidate',128))){
 if((Get-Phase8ParserStorageCapacity $r[0] $r[1])-ne $r[2]){throw 'Literal parser storage capacity differs'};$cases++
}
foreach($kind in 'normal','detail'){
 $lines=[IO.File]::ReadAllLines((Join-Path $source ('builds/candidate-diagnostics/'+$kind+'-cargo.jsonl')))
 $null=Get-Phase8ParserStorageArtifact $lines $kind;$cases++
 foreach($fault in 'truncated','dependency-feature','dependency-kind'){
  $bad=if($fault-ceq 'truncated'){$lines[($lines.Count-2)..($lines.Count-1)]}else{@(foreach($line in $lines){$r=$line|ConvertFrom-Json -AsHashtable;if($r.reason-ceq 'compiler-artifact'-and $r.target.name-ceq 'mdedit_markdown'){if($fault-ceq 'dependency-feature'){$r.features+=@('streaming-parse-profiling')}else{$r.target.kind=@('bin')};$line=$r|ConvertTo-Json -Depth 20 -Compress};$line})}
  $failed=$false;try{Get-Phase8ParserStorageArtifact $bad $kind|Out-Null}catch{if($_.Exception.Message-notlike '*Parser storage*'){throw};$failed=$true}
  if(-not $failed){throw "Parser storage diagnostic provenance accepted: $kind/$fault"};$cases++
 }
}
$scratch=Join-Path $repo ('target/phase-08-parser-storage-costs/diagnostic-tests-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $scratch -Force|Out-Null
foreach($fault in 'missing','outcome','rehash'){
 $dir=Join-Path $scratch $fault;Copy-Item -LiteralPath $source -Destination $dir -Recurse
 $manifest=Join-Path $dir raw.manifest.json;$m=Get-Content $manifest -Raw|ConvertFrom-Json -AsHashtable
 if($fault-ceq 'missing'){Remove-Item -LiteralPath (Join-Path $dir baseline-probes.log)}
 elseif($fault-ceq 'outcome'){$m.attempts[0].status='timeout'}
 else{Add-Content -LiteralPath (Join-Path $dir baseline-probes.log) changed;$m.files['baseline-probes.log']=(Get-FileHash (Join-Path $dir baseline-probes.log)).Hash}
 $m|ConvertTo-Json -Depth 8|Set-Content $manifest
 $failed=$false;try{Test-Phase8ParserStorageDiagnostics $dir $repo|Out-Null}catch{if($_.Exception.Message-notlike '*Parser storage*'){throw};$failed=$true}
 if(-not $failed){throw "Parser storage diagnostic tamper accepted: $fault"};$cases++
}
$pair=Join-Path $scratch published-pair;New-Item -ItemType Directory $pair|Out-Null
Copy-Item -LiteralPath (Join-Path $repo docs/performance/2026-12-06-parser-storage-cpu) -Destination (Join-Path $pair cpu) -Recurse
Copy-Item -LiteralPath (Join-Path $repo docs/performance/2026-12-06-parser-storage-allocation) -Destination (Join-Path $pair allocation) -Recurse
$failed=$false;try{& (Join-Path $repo docs/performance/2026-12-06-parser-storage-cpu/audit-evidence.ps1) -CpuDirectory (Join-Path $pair cpu) -AllocationDirectory (Join-Path $pair allocation) -DiagnosticDirectory (Join-Path $scratch missing)|Out-Null}catch{if($_.Exception.Message-notlike '*Parser storage*'){throw};$failed=$true}
if(-not $failed-or (Test-Path (Join-Path $pair cpu/pair-complete.json))){throw 'Parser storage diagnostic failure left published pair authority'};$cases++
Write-Output "PASS: $cases parser storage diagnostic inventory/provenance/capacity cases"
