#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-growth-copy-evidence.ps1)
$rows=@([pscustomobject]@{fixture='mixed-1mb';cycle=0;metric='requests';baseline=1D;candidate=2D;delta=1D;percent=100D;group='allocation';route='parse'},[pscustomobject]@{group='cpu';fixture='mixed-1mb';route='parse';cycle=1;metric='process_ns';baseline=0D;candidate=0D;delta=0D;percent=$null})
$normalized=@(ConvertTo-Phase8GrowthCopyDeltas $rows)
foreach($r in $normalized){if(($r.PSObject.Properties.Name-join ',')-cne 'group,fixture,route,cycle,metric,baseline,candidate,delta,percent'){throw 'Mixed producer column order differs'}}
if($normalized[0].delta-ne 1D-or $null-ne $normalized[1].percent){throw 'Delta value/null changed'};$cases=1
foreach($fault in 'missing','extra'){$bad=$rows[0].PSObject.Copy();if($fault-eq 'missing'){$bad.PSObject.Properties.Remove('metric')}else{$bad|Add-Member unexpected 1};$failed=$false;try{ConvertTo-Phase8GrowthCopyDeltas @($bad)|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Delta schema drift accepted'};$cases++}
"PASS: $cases mixed CPU/resource/native table schema cases"
