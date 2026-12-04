#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-evidence.ps1)
$proofs=@(foreach($fixture in @('mixed-10kb','mixed-100kb','mixed-1mb')){foreach($kind in @('cpu','allocation')){foreach($policy in @('baseline','optimized')){foreach($point in @('before','edit','reset')){
 [pscustomobject]@{fixture=$fixture;measurement=$kind;policy=$policy;point=$point;source_bytes=$(if($point-ceq 'edit'){10001}else{10000});source_digest=$(if($point-ceq 'edit'){'2'}else{'1'});display_bytes=5000;display_digest='3';projection_digest='4';caret_digest='5';stops=4000;widgets=20;stop_capacity=8192}
}}}})
Assert-Phase8EditCostProofAgreement $proofs
$cases=1
foreach($field in @('source_bytes','source_digest','display_bytes','display_digest','projection_digest','caret_digest','stops','widgets')){
 $bad=($proofs|ConvertTo-Json -Depth 5)|ConvertFrom-Json -AsHashtable;$bad[0][$field]='9999';$failure=$null
 try{Assert-Phase8EditCostProofAgreement $bad}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Cross-run original-state mismatch accepted: $field"};$cases++
}
$bad=($proofs|ConvertTo-Json -Depth 5)|ConvertFrom-Json -AsHashtable;$bad[0].stop_capacity=9999
Assert-Phase8EditCostProofAgreement $bad;$cases++
Write-Output "PASS: $cases cross-run logical proof-state agreement cases"
