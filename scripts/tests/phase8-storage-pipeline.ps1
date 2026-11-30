#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-11-30-canonical-metadata/detail-before-warmed'
$root=Join-Path $repo ('target/phase-08-canonical-metadata/pipeline-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $root|Out-Null
$trace=[IO.File]::ReadAllText((Join-Path $source 'mixed-10kb.stages.log'))
$start=$trace.IndexOf('storage-begin,2,',[StringComparison]::Ordinal)
$begin=$trace.IndexOf('alloc-begin,2,streaming',[StringComparison]::Ordinal)
if($start-lt 0-or $begin-lt 0){throw 'Real capture missing second call'}
$stdout=@();foreach($row in (Import-Csv (Join-Path $source 'mixed-10kb.csv'))){$stdout+=@($row);if($row.kind-ceq 'warmup'-and $row.phase-ceq 'edit'-and $row.stage-ceq 'snapshot'){break}}
$cases=0
foreach($case in @(@('s','s',$false),@('st','st',$false),@('cr',"s`r",$false),@('nested','begin',$true),@('outer-prefix','be',$true),@('early-s','s',$true))){
 $dir=Join-Path $root $case[0];New-Item -ItemType Directory $dir|Out-Null
 $process=Import-Csv (Join-Path $source 'processes.csv')|Where-Object fixture -eq 'mixed-10kb'|Select-Object *
 $process.status='timeout';$process.exit_code='-1';$process|Export-Csv (Join-Path $dir 'processes.csv') -NoTypeInformation
 $stdout|Export-Csv (Join-Path $dir 'mixed-10kb.csv') -NoTypeInformation
 $cut=if($case[0]-eq 'early-s'){$trace.Substring(0,$begin+'alloc-begin,2,streaming'.Length)+"`n"+$case[1]}else{$trace.Substring(0,$start)+$case[1]}
 [IO.File]::WriteAllText((Join-Path $dir 'mixed-10kb.stages.log'),$cut)
 $failure=$null;try{& (Join-Path $repo 'scripts/extract-phase8-storage-pipeline.ps1') -Directory $dir|Out-Null}catch{$failure=$_.Exception.Message}
 if(($null-ne $failure)-ne $case[2]){throw "Unexpected $($case[0]): $failure"}
 if(-not $case[2]){
  $frames=@(Import-Csv (Join-Path $dir 'storage-frames.csv'));$censors=@(Import-Csv (Join-Path $dir 'storage-censored.csv'))
  if(@($frames|Where-Object{$_.call-ceq '1'-and $_.complete-ceq 'True'}).Count-ne 1-or @($frames|Where-Object{$_.call-ceq '2'-and $_.complete-ceq 'True'}).Count-or $censors.Count-ne 1-or $censors[0].call-cne '2'){throw 'Pipeline lost completed call or invented second completion'}
 }
 $cases++
}
Write-Output "PASS: $cases storage pipeline cuts/nested-record cases ($root)"
