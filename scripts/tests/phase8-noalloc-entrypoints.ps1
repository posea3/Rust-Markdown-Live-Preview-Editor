#Requires -Version 7.3
$ErrorActionPreference='Stop';$scripts=Split-Path $PSScriptRoot -Parent;$repo=Split-Path $scripts -Parent
. (Join-Path $scripts phase8-noalloc.ps1)
$output=Join-Path $repo target/phase-08-noalloc-editor/invalid-entry-output
if(Test-Path -LiteralPath $output){throw 'Fresh invalid-entry path required'}
$cases=0
foreach($group in 'diagnosis-requests','diagnosis-cpu','diagnosis-editor','cpu','controls','diagnostics','requests','editor-total','editor-controls','editor-stages'){
 $count=@(Get-Phase8NoallocSchedule $group).Count
 foreach($start in 0,($count+1)){
  $bad=$false
  try{& (Join-Path $scripts capture-phase8-noalloc.ps1) -BuildDirectory unavailable -Directory $output -DiagnosticBaseline ('a'*40) -Group $group -StartSequence $start}catch{$bad=$_.Exception.Message-ceq "StartSequence must be between 1 and $count"}
  if(-not $bad-or (Test-Path -LiteralPath $output)){throw "Sequence bounds did not precede I/O:$group/$start"};$cases++
 }
}
foreach($case in 'builder-kind','profile-route','native-variant'){
 $bad=$false
 try{
  if($case-ceq 'builder-kind'){& (Join-Path $scripts build-phase8-noalloc.ps1) -Directory $output -DiagnosticBaseline ('a'*40) -Kinds native}
  elseif($case-ceq 'profile-route'){& (Join-Path $scripts profile-phase8-noalloc.ps1) -BuildManifest unavailable -Directory $output -DiagnosticBaseline ('a'*40) -Route string}
  else{& (Join-Path $scripts build-phase8-editor-memory.ps1) -Directory $output -DiagnosticBaseline ('a'*40) -Variants all}
 }catch{$bad=$_.Exception.Message.Contains('ValidateSet')-or $_.Exception.Message.Contains('does not belong to the set')}
 if(-not $bad-or (Test-Path -LiteralPath $output)){throw "Unplanned entrypoint argument accepted:$case"};$cases++
}
"PASS:$cases noalloc entrypoint sequence/kind/route admission-before-I/O cases"
