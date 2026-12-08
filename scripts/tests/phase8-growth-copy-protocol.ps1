#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-growth-copy.ps1)
$s=@(Get-Phase8GrowthCopySchedule cpu)
if($s.Count-ne 48-or ($s.variant-join ',')-cne ((@('baseline','candidate','candidate','baseline')*12)-join ',')-or @($s|Where-Object {($_.route-ceq 'parse'-and $_.iterations-ne 16)-or ($_.route-ceq 'constructor'-and $_.iterations-ne 32)-or $_.warmups-ne 1}).Count){throw 'Fixed CPU schedule differs'};$n=1
foreach($pair in @(@('controls',14),@('diagnostics',36),@('native',8))){if(@(Get-Phase8GrowthCopySchedule $pair[0]).Count-ne $pair[1]){throw 'Fixed workload coverage differs'};$n++}
if((Get-Phase8GrowthCopyRuntime baseline '')-cne '07962559ade1c28fe1027c80a16e6ed9f266f57a'){throw 'Baseline source differs'};$n++
foreach($bad in @('HEAD',('a'*39),('A'*40),'')){$failed=$false;try{Get-Phase8GrowthCopyRuntime candidate $bad|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Unfrozen source accepted'};$n++}
"PASS: $n frozen growth/copy source/schedule cases"
