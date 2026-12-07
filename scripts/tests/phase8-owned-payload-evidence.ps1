#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-owned-payload-audit.ps1)
$rows=@();foreach($policy in 'baseline','optimized'){foreach($fixture in @(Get-Phase8OwnedPayloadFixtures)){
 $target=$fixture-cin @('metadata-scalars','deep-wide','deep-single');$n=if($policy-ceq 'optimized'-and $target){90}else{100}
 $head=@('CENSUS','1','a',10,2,176,48,88,3,0,1,0,4,0)
 $c=[pscustomobject]@{head=$head;strings=,@('STRING','1','a',0,1,1,4,4);children=,@('CHILD','1','a',0,10,9,$n,1,1)}
 $rows+=[pscustomobject]@{fixture=$fixture;policy=$policy;kind='parse-allocation';mode='allocation';iterations=1;requests=$n;bytes_allocated=$n*100;syntax_digest='123';census=$c}
}}
$result=Get-Phase8OwnedPayloadComparison $rows;if(-not $result.accepted-or $result.cpu_speedup_claim){throw 'Valid owned payload allocation gates rejected'};$cases=1
foreach($fault in 'control-requests','control-bytes','metadata-requests','deep-wide-bytes','deep-single-requests','strings','metadata-retention','children','semantics','missing','duplicate'){
 $bad=($rows|ConvertTo-Json -Depth 12)|ConvertFrom-Json
 $r=$bad|Where-Object {$_.fixture-ceq 'mixed-10kb'-and $_.policy-ceq 'optimized'}
 switch($fault){
 'control-requests'{$r.requests=101}'control-bytes'{$r.bytes_allocated=10001}
 'metadata-requests'{($bad|Where-Object {$_.fixture-ceq 'metadata-scalars'-and $_.policy-ceq 'optimized'}).requests=100}
 'deep-wide-bytes'{($bad|Where-Object {$_.fixture-ceq 'deep-wide'-and $_.policy-ceq 'optimized'}).bytes_allocated=10000}
 'deep-single-requests'{($bad|Where-Object {$_.fixture-ceq 'deep-single'-and $_.policy-ceq 'optimized'}).requests=101}
 strings{$r.census.strings[0][6]=5} 'metadata-retention'{$r.census.head[5]=177}
 children{$r.census.children[0][6]=101}semantics{$r.syntax_digest='456'}missing{$bad=$bad[0..16]}duplicate{$bad+=@($bad[0])}
 }
 $failed=$false;try{$result=Get-Phase8OwnedPayloadComparison $bad;$failed=-not $result.accepted}catch{$failed=$true}
 if(-not $failed){throw "Owned payload model accepted $fault"};$cases++
}
$time='2026-12-06T07:56:45.2290527+00:00'
$parsed=ConvertFrom-Phase8OwnedPayloadInventory ('{"schema":1,"attempts":[{"started_utc":"'+$time+'","finished_utc":"'+$time+'"}]}')
if($parsed.attempts[0].started_utc-isnot [string]-or $parsed.attempts[0].started_utc-cne $time){throw 'Inventory JSON lost exact timestamp text'};$cases++
if((Get-Phase8OwnedPayloadJsonString ('{"started_utc":"'+$time+'"}') started_utc)-cne $time){throw 'Capture JSON lost exact timestamp text'};$cases++
$samples=@();foreach($phase in 'load','edit'){foreach($stage in $(if($phase-ceq 'load'){@('document','snapshot','parse','scan','blocks','delimiters','projection')}else{@('transaction','snapshot','parse','scan','blocks','delimiters','projection','caret_stops')})){$samples+=[pscustomobject]@{fixture='mixed-10kb';kind='sample';sample='0';phase=$phase;stage=$stage;ns='100'}}}
Assert-Phase8OwnedPayloadLegacySamples $samples mixed-10kb;$cases++
foreach($fault in 'missing','duplicate','negative','fixture','sample'){
 $bad=($samples|ConvertTo-Json)|ConvertFrom-Json
 switch($fault){missing{$bad=$bad[0..13]}duplicate{$bad[1]=$bad[0]}negative{$bad[0].ns='-1'}fixture{$bad[0].fixture='mixed-1mb'}sample{$bad[0].sample='1'}}
 $failed=$false;try{Assert-Phase8OwnedPayloadLegacySamples $bad mixed-10kb}catch{$failed=$true};if(-not $failed){throw "Legacy stages accepted $fault"};$cases++
}
"PASS: $cases owned payload admission/ownership/retention/membership/timestamp cases"
