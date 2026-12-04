#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs.ps1)
$run='0123456789abcdef0123456789abcdef'
$request=@{Line="HELLO,2,$run,42,mixed-10kb,total,baseline,cpu,10000,13394546266712931192,1,0";RunId=$run;ProcessId=42;Fixture='mixed-10kb';Role='total';Policy='baseline';Measurement='cpu';Samples=1;Warmups=0;SourceBytes=10000;SourceDigest='13394546266712931192';Protocol=2}
Assert-Phase8EditCostHello @request
$cases=1
foreach($version in @(1,3)){
 $bad=$request.Clone();$bad.Line=$bad.Line.Replace('HELLO,2,',"HELLO,$version,")
 $failed=$false;try{Assert-Phase8EditCostHello @bad}catch{$failed=$true};if(-not $failed){throw 'Wrong protocol accepted'};$cases++
}
foreach($protocol in @(1,2)){
 $state=New-Phase8EditCostScopeState
 foreach($edge in @(@(1,0,'edit_total'),@(2,1,'projection'),@(3,2,'projection.reveal_grouping'))){Assert-Phase8EditCostBoundary -State $state -Kind begin -Seq $edge[0] -Parent $edge[1] -Stage $edge[2] -Protocol $protocol}
 $failed=$false;try{Assert-Phase8EditCostBoundary -State $state -Kind begin -Seq 4 -Parent 3 -Stage reveal.btree -Protocol $protocol}catch{$failed=$true}
 if($failed-ne ($protocol-eq 1)){throw 'Versioned detail graph differs'};$cases++
}
Write-Output "PASS: $cases grapheme reveal protocol identity/depth cases"
