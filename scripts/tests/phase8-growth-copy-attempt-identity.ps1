#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-growth-copy.ps1)
function NewSets { @([Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal),[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)) }
$ids,$lives=NewSets
Register-Phase8GrowthCopyAttemptIdentity ('a'*32) 0 0 $true $ids $lives
Register-Phase8GrowthCopyAttemptIdentity ('b'*32) 0 0 $true $ids $lives
if($ids.Count-ne 2-or $lives.Count-ne 0){throw 'Uncreated failures acquired a lifetime identity'};$cases=1
foreach($invalid in @($null,'',' ',('z'*32),('A'*32),('a'*31),('a'*33),"$('a'*32)`n")){
 $ids,$lives=NewSets;$failed=$false
 try{Register-Phase8GrowthCopyAttemptIdentity $invalid 0 0 $true $ids $lives}catch{$failed=$true}
 if(-not $failed-or $ids.Count-or $lives.Count){throw 'Malformed failed-start run ID accepted or mutated identity sets'};$cases++
}
foreach($fault in 'run','lifetime','zero-success','negative-pid','negative-creation'){
 $ids,$lives=NewSets;$failed=$false
 Register-Phase8GrowthCopyAttemptIdentity ('a'*32) 12 100 $false $ids $lives
 try{switch($fault){
  run{Register-Phase8GrowthCopyAttemptIdentity ('a'*32) 0 0 $true $ids $lives}
  lifetime{Register-Phase8GrowthCopyAttemptIdentity ('b'*32) 12 100 $false $ids $lives}
  zero-success{Register-Phase8GrowthCopyAttemptIdentity ('b'*32) 0 0 $false $ids $lives}
  negative-pid{Register-Phase8GrowthCopyAttemptIdentity ('b'*32) -1 0 $true $ids $lives}
  negative-creation{Register-Phase8GrowthCopyAttemptIdentity ('b'*32) 12 -1 $true $ids $lives}
 }}catch{$failed=$true};if(-not $failed){throw "Accepted identity $fault"};$cases++
}
$ids,$lives=NewSets
Register-Phase8GrowthCopyAttemptIdentity ('a'*32) 12 100 $false $ids $lives
Register-Phase8GrowthCopyAttemptIdentity ('b'*32) 12 200 $false $ids $lives
if($lives.Count-ne 2){throw 'Reused PID with a new lifetime was rejected'};$cases++
$ids,$lives=NewSets
Register-Phase8GrowthCopyAttemptIdentity ('a'*32) 12 0 $true $ids $lives
Register-Phase8GrowthCopyAttemptIdentity ('b'*32) 12 0 $true $ids $lives
if($lives.Count-ne 0-or $ids.Count-ne 2){throw 'Partial failed-start provenance was lost'};$cases++
"PASS: $cases failed-start/run/PID/lifetime identity cases"
