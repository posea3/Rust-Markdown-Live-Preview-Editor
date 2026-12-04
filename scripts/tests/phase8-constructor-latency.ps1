#Requires -Version 7.0
param([ValidateSet('All','Runtime','Constructor')][string]$Section='All')
$ErrorActionPreference='Stop'
$scripts=Split-Path $PSScriptRoot -Parent
. (Join-Path $scripts 'phase8-parse-latency-identities.ps1')
$helper=Join-Path $scripts 'phase8-constructor-latency.ps1'
if(Test-Path -LiteralPath $helper){. $helper}
function Reject($work,$pattern){$failure=$null;try{& $work|Out-Null}catch{$failure=$_.Exception.Message};if($null-eq $failure-or $failure-notlike $pattern){throw "Expected $pattern; observed $failure"}}
$cases=0
if($Section-in @('All','Runtime')){
 Reject {Assert-Phase8LatencyRuntime -PowerShellVersion ([version]'7.2.9') -TarReaderAvailable $true} '*PowerShell 7.3*';$cases++
 Assert-Phase8LatencyRuntime -PowerShellVersion ([version]'7.3.0') -TarReaderAvailable $true;$cases++
 Assert-Phase8LatencyRuntime -PowerShellVersion ([version]'7.6.9') -TarReaderAvailable $true;$cases++
 Reject {Assert-Phase8LatencyRuntime -PowerShellVersion ([version]'7.3.0') -TarReaderAvailable $false} '*TarReader*.NET 7*';$cases++
 Assert-Phase8LatencyRuntime;$cases++
}
if($Section-in @('All','Constructor')){
 $repo=Split-Path $scripts -Parent
 $text=[IO.File]::ReadAllText((Join-Path $repo 'docs/performance/2026-12-01-parse-latency/constructor-kernel.log')).Replace("`r`n","`n")
 foreach($eol in @("`n","`r`n")){
  $result=Read-Phase8ConstructorLatency -Text ($text.Replace("`n",$eol))
  if($result.observations-ne 40-or $result.summary.Count-ne 4){throw 'Constructor membership differs'}
  $expected=@([decimal]'44.609',[decimal]'22.54625',[decimal]'22.9015',[decimal]'91.6705')
  for($case=0;$case-lt 4;$case++){if($result.summary[$case].case-ne $case-or $result.summary[$case].samples-ne 8-or $result.summary[$case].median_ns_per_call-ne $expected[$case]){throw 'Constructor median/units/warmup exclusion differ'}}
  $cases++
 }
 foreach($mutation in @('missing','duplicate','order','case','calls','zero','negative','nan','overflow','tail','completion','failed','debug','malformed','early-success','wrong-test','late-failure')){
  $bad=$text
  switch($mutation){
   missing{$bad=[regex]::Replace($bad,'(?m)^ctor,3,0,[^\n]*\n','')}
   duplicate{$bad=$bad.Replace("ctor,3,0,3,200000,18272900`n","ctor,3,0,3,200000,18272900`nctor,3,0,3,200000,18272900`n")}
   order{$a='ctor,1,0,1,200000,4467000';$b='ctor,1,1,2,200000,4428800';$bad=$bad.Replace($a,'swap-marker').Replace($b,$a).Replace('swap-marker',$b)}
   case{$bad=$bad.Replace('ctor,0,0,0,','ctor,0,0,1,')}
   calls{$bad=$bad.Replace('ctor,0,0,0,200000,','ctor,0,0,0,199999,')}
   zero{$bad=$bad.Replace('ctor,0,0,0,200000,9566000','ctor,0,0,0,200000,0')}
   negative{$bad=$bad.Replace('ctor,0,0,0,200000,9566000','ctor,0,0,0,200000,-1')}
   nan{$bad=$bad.Replace('ctor,0,0,0,200000,9566000','ctor,0,0,0,200000,NaN')}
   overflow{$bad=$bad.Replace('ctor,0,0,0,200000,9566000','ctor,0,0,0,200000,18446744073709551616')}
   tail{$bad=$bad.TrimEnd("`n")}
   completion{$bad=[regex]::Replace($bad,'(?m)^test result:[^\n]*\n','')}
   failed{$bad=$bad.Replace('1 passed; 0 failed','0 passed; 1 failed')}
   debug{$bad=$bad.Replace('`release` profile [optimized]','`dev` profile [unoptimized]')}
   malformed{$bad=$bad.Replace('ctor,1,0,1,200000,4467000','ctor,1,0,1,200000,4467000,extra')}
   early-success{$footer=[regex]::Match($bad,'(?m)^test result:[^\n]*\n').Value;$bad=$footer+[regex]::Replace($bad,'(?m)^test result:[^\n]*\n','')}
   wrong-test{$bad=$bad.Replace('test pulldown::latency_kernel_tests::tag_payload_latency_kernel ... ',"test unrelated::passing_test ...`n" )}
   late-failure{$bad+="test result: FAILED. 0 passed; 1 failed; 0 ignored; 0 measured; 65 filtered out; finished in 0.37s`n"}
  }
  if($bad-ceq $text){throw "Mutation did not apply: $mutation"}
  Reject {Read-Phase8ConstructorLatency -Text $bad} '*Constructor*';$cases++
 }
}
Write-Output "PASS: $cases runtime/constructor evidence cases"
