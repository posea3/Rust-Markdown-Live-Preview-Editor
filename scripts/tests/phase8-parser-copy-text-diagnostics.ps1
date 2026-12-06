#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-parser-copy-text-diagnostics.ps1)
$source=Join-Path $repo docs/performance/2026-12-06-parser-copy-text-diagnostics
$null=Test-Phase8ParserCopyTextDiagnostics $source $repo
$cases=1
foreach($v in @(@(3,$false,128,0,0),@(275841,$false,393216,23,917184),@(275841,$true,524288,12,524160),@(750005,$false,786432,25,1834688))){
 $m=Get-Phase8ParserCopyGrowthModel $v[0] -Pr39:$v[1]
 if($m.capacity-ne $v[2]-or $m.calls-ne $v[3]-or $m.live_nodes-ne $v[4]){throw 'Parser copy literal growth model differs'};$cases++
}
$own=Join-Path $repo ('target/phase-08-parser-copy-text-costs/diagnostic-tests-'+[guid]::NewGuid().ToString('N'))
foreach($fault in 'missing','outcome','rehash'){
 $dir=Join-Path $own $fault;New-Item -ItemType Directory $dir -Force|Out-Null
 Copy-Item -Path (Join-Path $source '*') -Destination $dir -Recurse
 $path=Join-Path $dir raw.manifest.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 if($fault-ceq 'missing'){Remove-Item -LiteralPath (Join-Path $dir baseline-probes.log)}
 elseif($fault-ceq 'outcome'){$m.attempts[0].status='timeout'}
 else{Add-Content (Join-Path $dir baseline-probes.log) altered;$m.files['baseline-probes.log']=(Get-FileHash (Join-Path $dir baseline-probes.log)).Hash}
 $m|ConvertTo-Json -Depth 8|Set-Content $path
 $failure=$null;try{Assert-Phase8ParserCopyTextInventory $dir $repo|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Parser copy*'){throw "Parser copy diagnostic mutation accepted: $fault / $failure"};$cases++
}
$expected=@(Get-Phase8ParserCopyTextKernels $source)
$table=Join-Path $repo docs/performance/2026-12-06-parser-copy-text-kernels.csv
Assert-Phase8ParserCopyTextTable $expected $table;$cases++
$changed=Join-Path $own changed.csv;$rows=@(Import-Csv $table);$rows[0].process_ns=[string]([long]$rows[0].process_ns+1);$rows|Export-Csv $changed -NoTypeInformation
$failure=$null;try{Assert-Phase8ParserCopyTextTable $expected $changed}catch{$failure=$_.Exception.Message}
if(-not $failure){throw 'Parser copy altered observation table accepted'};$cases++
"PASS: $cases parser copy diagnostic inventory/growth/derived-table cases"
