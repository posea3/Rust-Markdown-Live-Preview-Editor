#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-growth-copy.ps1)
$cases=0;$faults=@()
foreach($group in 'cpu','controls','diagnostics','native'){
 $count=@(Get-Phase8GrowthCopySchedule $group).Count
 foreach($start in 0,-1,($count+1)){
  $out=Join-Path $repo ('target/phase-08-contiguous-secondpass/invalid-start-'+[guid]::NewGuid().ToString('N'))
  $failed=$false
  try{& (Join-Path $repo scripts/capture-phase8-growth-copy.ps1) -BuildDirectory missing -Directory $out -CandidateCommit ('a'*40) -Group $group -StartSequence $start|Out-Null}catch{$failed=$_.Exception.Message.Contains('StartSequence')}
  if(-not $failed-or (Test-Path -LiteralPath $out)){$faults+=@("$group/$start was not rejected before output/input access")};$cases++
 }
}
if($faults.Count){throw ($faults-join '; ')}
foreach($group in 'cpu','controls','diagnostics','native'){
 $count=@(Get-Phase8GrowthCopySchedule $group).Count
 foreach($start in 1,$count){$s=@(Get-Phase8GrowthCopyAdmittedSchedule $group $start);if($s.Count-ne $count){throw 'Admitted schedule coverage differs'};$cases++}
}
"PASS: $cases group-specific StartSequence admission/boundary cases"
