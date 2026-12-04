#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo scripts/phase8-edit-costs.ps1
if(Test-Path -LiteralPath $helper){. $helper}
$cases=0
$request=@{Line='HELLO,1,0123456789abcdef0123456789abcdef,123,mixed-10kb,total,baseline,cpu,10000,13394546266712931192,1,0';RunId='0123456789abcdef0123456789abcdef';ProcessId=123;Fixture='mixed-10kb';Role='total';Policy='baseline';Measurement='cpu';Samples=1;Warmups=0;SourceBytes=10000;SourceDigest='13394546266712931192'}
Assert-Phase8EditCostHello @request
$cases++
foreach($field in 0..11){
 $bad=$request.Clone();$parts=$bad.Line-split ',';$parts[$field]='wrong';$bad.Line=$parts-join ','
 $failure=$null;try{Assert-Phase8EditCostHello @bad}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Bad HELLO field accepted: $field"};$cases++
}
foreach($line in @($request.Line+',extra',($request.Line-split ',')[0..10]-join ',')){
 $bad=$request.Clone();$bad.Line=$line;$failure=$null;try{Assert-Phase8EditCostHello @bad}catch{$failure=$_.Exception.Message}
 if(-not $failure){throw 'Partial/extra HELLO accepted'};$cases++
}
foreach($valid in @('0','1','9223372036854775807')){if([string](ConvertTo-Phase8EditCostNumber $valid)-cne $valid){throw 'Valid integer changed'};$cases++}
foreach($bad in @('-1','NaN','Infinity','1.0','1e3','+1','',' 1','9223372036854775808','18446744073709551616')){
 $failure=$null;try{ConvertTo-Phase8EditCostNumber $bad|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure){throw "Invalid integer accepted: $bad"};$cases++
}
$state=New-Phase8EditCostScopeState
Assert-Phase8EditCostBoundary -State $state -Kind begin -Seq 1 -Parent 0 -Stage edit_total
Assert-Phase8EditCostBoundary -State $state -Kind begin -Seq 2 -Parent 1 -Stage projection
$failure=$null;try{Assert-Phase8EditCostBoundary -State $state -Kind end -Seq 1 -Parent 0 -Stage edit_total}catch{$failure=$_.Exception.Message}
if(-not $failure){throw 'Parent closed before child'};$cases++
Assert-Phase8EditCostBoundary -State $state -Kind end -Seq 2 -Parent 1 -Stage projection
Assert-Phase8EditCostBoundary -State $state -Kind end -Seq 1 -Parent 0 -Stage edit_total
foreach($operation in @({Assert-Phase8EditCostBoundary -State $state -Kind begin -Seq 2 -Parent 0 -Stage edit_total},{Assert-Phase8EditCostBoundary -State $state -Kind begin -Seq 3 -Parent 9 -Stage parse},{Assert-Phase8EditCostBoundary -State $state -Kind begin -Seq 3 -Parent 0 -Stage unknown},{Assert-Phase8EditCostBoundary -State $state -Kind end -Seq 1 -Parent 0 -Stage edit_total})){
 $failure=$null;try{& $operation}catch{$failure=$_.Exception.Message};if(-not $failure){throw 'Invalid scope accepted'};$cases++
}
$nested=New-Phase8EditCostScopeState
Assert-Phase8EditCostBoundary -State $nested -Kind begin -Seq 1 -Parent 0 -Stage edit_total
Assert-Phase8EditCostBoundary -State $nested -Kind begin -Seq 2 -Parent 1 -Stage projection
Assert-Phase8EditCostBoundary -State $nested -Kind begin -Seq 3 -Parent 2 -Stage projection.source_text
Assert-Phase8EditCostBoundary -State $nested -Kind end -Seq 3 -Parent 2 -Stage projection.source_text
Assert-Phase8EditCostBoundary -State $nested -Kind end -Seq 2 -Parent 1 -Stage projection
Assert-Phase8EditCostBoundary -State $nested -Kind end -Seq 1 -Parent 0 -Stage edit_total
$cases++
$before=[pscustomobject]@{user_100ns='10';kernel_100ns='5'}
$after=[pscustomobject]@{user_100ns='30';kernel_100ns='10'}
$delta=Get-Phase8EditCostCpuDelta -Before $before -After $after -ObserverNs 3000 -LogicalProcessors 1
if($delta.user_ns-ne 2000-or $delta.kernel_ns-ne 500-or $delta.process_ns-ne 2500){throw 'CPU tick conversion differs'};$cases++
foreach($bad in @(@{user_100ns='9';kernel_100ns='10'},@{user_100ns='30';kernel_100ns='4'},@{user_100ns='NaN';kernel_100ns='10'},@{user_100ns='10000000';kernel_100ns='10'})){
 $failure=$null;try{Get-Phase8EditCostCpuDelta -Before $before -After $bad -ObserverNs 3000 -LogicalProcessors 1|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure){throw 'Invalid CPU interval accepted'};$cases++
}
Write-Output "PASS: $cases edit-cost protocol/identity/integer/scope/CPU cases"
