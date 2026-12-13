#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-leaf-string.ps1)
$cases=0
foreach($g in 'diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu','leaf-cpu','cpu','controls','diagnostics','requests','native'){
 $n=@(Get-Phase8LeafStringSchedule $g).Count
 foreach($bad in 0,-1,($n+1)){
  $output=Join-Path $repo ('target/phase-08-leaf-string/rejected-'+[guid]::NewGuid().ToString('N'))
  $failed=$false
  try{& (Join-Path $repo scripts/capture-phase8-leaf-string.ps1) -BuildDirectory nonexistent -Directory $output -DiagnosticBaseline ('a'*40) -CandidateCommit ('b'*40) -Group $g -StartSequence $bad|Out-Null}catch{$failed=$_.Exception.Message-ceq "StartSequence must be between 1 and $n"}
  if(-not $failed-or (Test-Path -LiteralPath $output)){throw "Build/drop admission touched I/O for $g/$bad"};$cases++
 }
}
"PASS: $cases actual build/drop entrypoint sequence bounds before path/lease I/O"
