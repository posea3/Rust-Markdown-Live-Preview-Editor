#Requires -Version 7.3
param([string]$CpuEvidence,[string]$AllocationEvidence)
$ErrorActionPreference='Stop'
if(-not $CpuEvidence-or -not $AllocationEvidence){throw 'Parser copy real evidence required'}
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
& (Join-Path $PSScriptRoot phase8-group-parse-scan-audit.ps1) -CpuEvidence $CpuEvidence -AllocationEvidence $AllocationEvidence -Protocol 5 -ScratchRoot target/phase-08-parser-copy-text-costs
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
$own=Join-Path $repo ('target/phase-08-parser-copy-text-costs/archive-parser-'+[guid]::NewGuid().ToString('N'));$cases=0
foreach($fault in @('baseline-budget','old-parser-dependency','warmup-work')){
 $dir=Join-Path $own $fault;New-Item -ItemType Directory $dir -Force|Out-Null
 Copy-Item -LiteralPath (Resolve-Path $CpuEvidence).ProviderPath -Destination (Join-Path $dir cpu) -Recurse
 Copy-Item -LiteralPath (Resolve-Path $AllocationEvidence).ProviderPath -Destination (Join-Path $dir allocation) -Recurse
 $left=Join-Path $dir cpu;$right=Join-Path $dir allocation
 $target=if($fault-ceq 'baseline-budget'){$right}else{$left}
 $relative=switch($fault){baseline-budget{'edit-0-total-baseline/stdout.log'}old-parser-dependency{'cpu-cargo.jsonl'}warmup-work{'control-10kb-baseline/stdout.log'}}
 $path=Join-Path $target $relative;$lines=[IO.File]::ReadAllLines($path)
 $lines=@(foreach($line in $lines){
  if($fault-ceq 'old-parser-dependency'){$r=$line|ConvertFrom-Json -AsHashtable;if($r.reason-ceq 'compiler-artifact'-and $r.target.name-ceq 'pulldown_cmark'){$r.features=@();$line=$r|ConvertTo-Json -Depth 20 -Compress}}
  else{$p=$line-split ',';if($p[0]-ceq 'ROW'-and $p[7]-ceq 'edit_total'){if($fault-ceq 'baseline-budget'){$p[9]=[string]([long]$p[9]+1)}elseif($p[5]-ceq 'warmup'){$p[31]=[string]([long]$p[31]+17)}};$line=$p-join ','}
  $line
 })
 [IO.File]::WriteAllLines($path,$lines)
 $manifest=Join-Path $target raw.manifest.json;$m=Get-Content $manifest -Raw|ConvertFrom-Json -AsHashtable;$m.files[$relative]=(Get-FileHash $path).Hash;$m|ConvertTo-Json -Depth 5|Set-Content $manifest
 $failure=$null;try{Invoke-Phase8EditCostAudit $left $right $repo -Protocol 5|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'-or (Test-Path (Join-Path $left pair-complete.json))){throw "Parser copy malformed archive certified: $fault / $failure"};$cases++
}
Write-Output "PASS: $cases parser copy text baseline/dependency/warmup real archive mutations"
