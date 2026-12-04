#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repository=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$source=Join-Path $repository 'docs/performance/2026-11-29-parse-allocations'
$root=Join-Path $repository ('target/allocation-audit-regressions-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force|Out-Null
function Expect-Rejected($directory,$message){
 $rejected=$false
 try{& (Join-Path $source 'audit-evidence.ps1') -Directory $directory -Repository $repository|Out-Null}catch{
  if($_.Exception.Message-notlike $message){throw ('Wrong audit rejection: '+$_.Exception.Message)}
  $rejected=$true
 }
 if(-not $rejected){throw 'Invalid evidence accepted by audit'}
}
$cases=@('omitted-cohort','recorded-guard','extra-sample-correct-summary')
$failures=@()
foreach($case in $cases){
 try{
  $dir=Join-Path $root $case
  if($case-eq 'extra-sample-correct-summary'){
   Copy-Item -LiteralPath $source -Destination $dir -Recurse
   $csv=Join-Path $dir 'confirm-a1/mixed-1mb.csv'
   $rows=@(Import-Csv $csv)
   $rows+=[pscustomobject]@{fixture='mixed-1mb';kind='sample';sample=5;phase='edit';stage='parse';ns=1000000;items=0}
   $rows|Export-Csv $csv -NoTypeInformation
   $values=@($rows|Where-Object{$_.kind-eq 'sample'-and $_.phase-eq 'edit'-and $_.stage-eq 'parse'}|ForEach-Object{[double]$_.ns/1e6}|Sort-Object)
   if($values.Count-ne 6){throw 'Extra-sample setup failed'}
   $summaryPath=Join-Path $dir 'confirm-a1/summary.csv';$summary=@(Import-Csv $summaryPath)
   $entry=@($summary|Where-Object{$_.phase-eq 'edit'-and $_.stage-eq 'parse'})[0]
   $entry.completed_samples=6;$entry.min_ms=$values[0];$entry.max_ms=$values[-1];$entry.median_ms=($values[2]+$values[3])/2
   $summary|Export-Csv $summaryPath -NoTypeInformation
   Expect-Rejected $dir '*timed*membership*'
  }else{
   New-Item -ItemType Directory -Path $dir -Force|Out-Null
   $manifest=@(Import-Csv (Join-Path $source 'cohorts.csv'))
   if($case-eq 'omitted-cohort'){
    $manifest|Select-Object -Skip 1|Export-Csv (Join-Path $dir 'cohorts.csv') -NoTypeInformation
    Expect-Rejected $dir '*cohort manifest*'
   }else{
    $manifest|Export-Csv (Join-Path $dir 'cohorts.csv') -NoTypeInformation
    $first=$manifest[0].cohort;New-Item -ItemType Directory -Path (Join-Path $dir $first) -Force|Out-Null
    $processes=@(Import-Csv (Join-Path $source ($first+'/processes.csv')));$processes[0].timeout_seconds=89
    $processes|Export-Csv (Join-Path $dir ($first+'/processes.csv')) -NoTypeInformation
    Expect-Rejected $dir '*guard/protocol mismatch*'
   }
  }
  'PASS: '+$case
 }catch{$failures+=$case+': '+$_.Exception.Message;'FAIL: '+$failures[-1]}
}
if($failures.Count){throw ($failures-join "`n")}
'Allocation audit regressions passed; evidence: '+$root
