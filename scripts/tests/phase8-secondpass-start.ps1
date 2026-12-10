#Requires -Version 7.3
$ErrorActionPreference='Stop';$scripts=Split-Path $PSScriptRoot -Parent;. (Join-Path $scripts phase8-secondpass.ps1)
$cases=0
foreach($group in 'diagnosis-access','diagnosis-native','cpu','events','controls','diagnostics','access','native'){
 $count=@(Get-Phase8SecondpassSchedule $group).Count
 foreach($sequence in 0,-1,($count+1)){
  $message='';try{& (Join-Path $scripts capture-phase8-secondpass.ps1) -BuildDirectory missing -Directory foreign -DiagnosticBaseline invalid -Group $group -Profiler missing -StartSequence $sequence}catch{$message=$_.Exception.Message}
  if($message-cne "StartSequence must be between 1 and $count for group '$group'."){throw "Entrypoint accessed later inputs for $group/$sequence : $message"};$cases++
 }
}
"PASS: $cases actual second-pass entrypoint sequence-bound cases"
