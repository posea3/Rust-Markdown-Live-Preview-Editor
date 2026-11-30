#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-11-30-builder-allocations/detail-after-warmed'
$root=Join-Path $repo ('target/phase-08-builder-allocations/pipeline-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $root|Out-Null
function Pipeline($dir){& (Join-Path $repo 'scripts/extract-phase8-builder-pipeline.ps1') -Directory $dir|Out-Null}
$trace=[IO.File]::ReadAllText((Join-Path $source 'mixed-10kb.stages.log'))
$start=$trace.IndexOf('builder-metric,2,children,',[StringComparison]::Ordinal)
$begin=$trace.IndexOf('alloc-begin,2,streaming',[StringComparison]::Ordinal)
if($start-lt 0-or $begin-lt 0){throw 'Real capture missing second call'}
$stdout=@();foreach($row in (Import-Csv (Join-Path $source 'mixed-10kb.csv'))){$stdout+=@($row);if($row.kind-ceq 'warmup'-and $row.sample-ceq '0'-and $row.phase-ceq 'edit'-and $row.stage-ceq 'snapshot'){break}}
$cases=0;$errors=@()
foreach($case in @(@('b','b',$false),@('bu','bu',$false),@('cr',"b`r",$false),@('nested','begin',$true),@('outer-prefix','be',$true),@('early-b','b',$true))){
 $dir=Join-Path $root $case[0];New-Item -ItemType Directory $dir|Out-Null
 $process=Import-Csv (Join-Path $source 'processes.csv')|Where-Object fixture -eq 'mixed-10kb'|Select-Object *
 $process.status='timeout';$process.exit_code='-1';$process|Export-Csv (Join-Path $dir 'processes.csv') -NoTypeInformation
 $stdout|Export-Csv (Join-Path $dir 'mixed-10kb.csv') -NoTypeInformation
 $cut=if($case[0]-eq 'early-b'){$trace.Substring(0,$begin+'alloc-begin,2,streaming'.Length)+"`n"+$case[1]}else{$trace.Substring(0,$start)+$case[1]}
 [IO.File]::WriteAllText((Join-Path $dir 'mixed-10kb.stages.log'),$cut)
 $failure=$null;try{Pipeline $dir}catch{$failure=$_.Exception.Message}
 if(($null-ne $failure)-ne $case[2]){$errors+="Unexpected $($case[0]): $failure";continue}
 if(-not $case[2]){
  $rows=@(Import-Csv (Join-Path $dir 'builder-allocations.csv'));$censor=@(Import-Csv (Join-Path $dir 'builder-censored.csv'))
  if(@($rows|Where-Object{$_.call-ceq '1'-and $_.complete-ceq 'True'}).Count-ne 6-or @($rows|Where-Object{$_.call-ceq '2'-and $_.complete-ceq 'True'}).Count-or $censor.Count-ne 1-or $censor[0].call-cne '2'){throw 'Pipeline lost completed call or invented second completion'}
 }
 $cases++
}
if($errors.Count){throw ($errors-join "`n")}
Write-Output "PASS: $cases builder pipeline cuts/nested-record cases ($root)"
