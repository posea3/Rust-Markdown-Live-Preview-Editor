#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-stack-evidence.ps1)
Invoke-Phase8DiagnosticScratch -Repository $repo -Root (Join-Path $repo target/phase-08-stack-cpu-costs) -Work {
 param($directory)
 $path=Join-Path $directory verdict.json;$expected=[pscustomobject]@{accepted=$false;gates=@([pscustomobject]@{percent=-1.4925373134328358208955223900D;fixture='mixed-1mb'})}
 $json=$expected|ConvertTo-Json -Depth 5;$json|Set-Content $path;Assert-Phase8StackVerdict $expected $path;$cases=1
 foreach($fault in 'precision','boolean','duplicate','order'){
  $bad=switch($fault){precision{$json.Replace('1.4925373134328358208955223900','1.4925373134328358208955223901')}boolean{$json.Replace('false','"false"')}duplicate{$json.Replace('"accepted": false','"accepted": true, "accepted": false')}order{$json.Replace('mixed-1mb','mixed-10mb')}};$bad|Set-Content $path
  $failed=$false;try{Assert-Phase8StackVerdict $expected $path}catch{$failed=$true};if(-not $failed){throw "Accepted $fault"};$cases++
 }
 "PASS: $cases exact decimal/typed boolean/duplicate/identity verdict cases"
}
