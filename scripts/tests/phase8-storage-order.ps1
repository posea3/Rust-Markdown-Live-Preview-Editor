#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-11-30-canonical-metadata/detail-before-warmed'
$dir=Join-Path $repo ('target/phase-08-parse-latency/order-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $dir|Out-Null
$fixtures=@('single-line','mixed-10kb');$processes=@()
foreach($fixture in $fixtures){
 $process=Import-Csv (Join-Path $source 'processes.csv')|Where-Object fixture -CEQ $fixture|Select-Object *
 $trace=[IO.File]::ReadAllText((Join-Path $source "$fixture.stages.log"))
 $rows=@(Import-Csv (Join-Path $source "$fixture.csv"))
 if($fixture-ceq 'mixed-10kb'){
  $cut=$trace.IndexOf('storage-begin,12,',[StringComparison]::Ordinal);if($cut-lt 0){throw 'Missing real call12'}
  $trace=$trace.Substring(0,$cut)+'s';$process.status='timeout';$process.exit_code='-1'
  $prefix=@();foreach($row in $rows){$prefix+=@($row);if($row.kind-ceq 'sample'-and $row.sample-ceq '4'-and $row.phase-ceq 'edit'-and $row.stage-ceq 'snapshot'){break}};$rows=$prefix
 }
 $processes+=@($process);$rows|Export-Csv (Join-Path $dir "$fixture.csv") -NoTypeInformation
 [IO.File]::WriteAllText((Join-Path $dir "$fixture.stages.log"),$trace)
}
$processes|Export-Csv (Join-Path $dir 'processes.csv') -NoTypeInformation
& (Join-Path $repo 'scripts/extract-phase8-storage-pipeline.ps1') -Directory $dir|Out-Null
$expected=@(foreach($fixture in $fixtures){foreach($call in 1..12){"$fixture/$call"}})
$runtime=(Get-Command pwsh).Source;$previous=$null
foreach($iteration in 0..2){
 if($iteration){& $runtime -NoProfile -File (Join-Path $repo 'scripts/extract-phase8-storage.ps1') -Directory $dir *> (Join-Path $dir "process-$iteration.log");if($LASTEXITCODE-ne 0){throw 'Fresh extraction failed'}}
 $frames=@(Import-Csv (Join-Path $dir 'storage-frames.csv'))
 $actual=@($frames|ForEach-Object {"$($_.fixture)/$($_.call)"})
 if(($actual-join '|')-cne ($expected-join '|')){throw 'Storage frame order is not numeric within process order'}
 $pending=@($frames|Where-Object complete -CEQ False);$censored=@(Import-Csv (Join-Path $dir 'storage-censored.csv'))
 if($pending.Count-ne 1-or $pending[0].fixture-cne 'mixed-10kb'-or $pending[0].call-cne '12'-or $pending[0].meta_rows-cne ''-or $censored.Count-ne 1-or $censored[0].call-cne '12'){throw 'Ordering changed pending membership'}
 $bytes=[IO.File]::ReadAllText((Join-Path $dir 'storage-frames.csv'))
 if($null-ne $previous-and $bytes-cne $previous){throw 'Fresh-process frame bytes changed'};$previous=$bytes
}
Write-Output "PASS: numeric calls1..12,2fixtures,1pending,3processes ($dir)"
