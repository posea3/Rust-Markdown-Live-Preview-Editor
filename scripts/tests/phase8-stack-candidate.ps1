#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-cpu.ps1)
$commit='a'*40
if((Get-Phase8StackRuntime candidate $commit)-cne $commit){throw 'Candidate source identity differs'}
if((Get-Phase8StackRuntime pr42 '')-cne '5fc1d2781f4ec4de957caa97497dd0b3caba33d8'){throw 'PR42 control differs'}
$cases=2
foreach($bad in @('','HEAD',('a'*39),('A'*40),'--all')){$failed=$false;try{Get-Phase8StackRuntime candidate $bad|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Unfrozen candidate accepted'};$cases++}
$s=@(Get-Phase8StackCpuSchedule -Baseline pr42 -Candidate candidate)
if($s.Count-ne 24-or ($s.variant-join ',')-cne ((@('pr42','candidate','candidate','pr42')*6)-join ',')){throw 'Candidate ABBA order differs'};$cases++
"PASS: $cases candidate/control frozen source/schedule cases"
$a=@(Get-Phase8StackAllocationSchedule)
if($a.Count-ne 18-or @($a|Where-Object {$_.iterations-ne 1-or $_.warmups-ne 1}).Count-or @($a.fixture|Sort-Object -Unique).Count-ne 9-or ($a.variant-join ',')-cne ((@('pr42','candidate')*9)-join ',')){throw 'Nine-fixture allocation schedule differs'}
'PASS: fixed nine-fixture/18-process allocation schedule'
