#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-metadata-cpu.ps1)
$want=[ordered]@{'diagnosis-cpu'=16;'diagnosis-requests'=9;'diagnosis-ordinary'=4;cpu=48;controls=14;diagnostics=36;requests=18;direct=48}
$passed=0
foreach($group in $want.Keys){
 $rows=@(Get-Phase8MetadataSchedule $group)
 if($rows.Count-ne$want[$group]-or @($rows.directory|Sort-Object -Unique).Count-ne$rows.Count){throw 'Metadata schedule count/identity differs: '+$group}
 for($i=0;$i-lt$rows.Count;$i++){
  $r=$rows[$i];if($r.sequence-ne$i+1){throw 'Metadata schedule is not contiguous'}
  $mode=Assert-Phase8MetadataWork $r.kind $r.fixture $r.route $r.iterations
  if($mode-cnotin@('cpu','allocation','growth')){throw 'Metadata schedule work mode differs'}
  if((Get-Phase8MetadataWarmups $r.kind)-ne$r.warmups){throw 'Metadata producer/schedule warmup count differs'}
 }
 if($group-cin@('cpu','direct')){for($i=0;$i-lt$rows.Count;$i+=4){if(($rows[$i..($i+3)].variant-join',')-cne'baseline,candidate,candidate,baseline'){throw 'Metadata paired order differs'}}}
 $passed++
}
foreach($case in @(@('cpu','mixed-1mb','constructor',16),@('cpu','mixed-1mb','parse',32),@('metadata-cpu','mixed-1mb','assemble',128),@('metadata-cpu','single-line','assemble',1),@('metadata-requests','mixed-1mb','all',2),@('parse-allocation','mixed-1mb','constructor',1),@('constructor-growth','mixed-1mb','growth',2))){
 $caught=$false;try{$null=Assert-Phase8MetadataWork $case[0] $case[1] $case[2] $case[3]}catch{$caught=$true};if(-not$caught){throw 'Wrong producer/work admitted: '+($case-join'/')};$passed++
}
if((Assert-Phase8MetadataWork metadata-requests single-line all 1)-cne'allocation'){throw 'Empty request scope was not admitted'}
$tail=@(Get-Phase8MetadataRemainingSchedule direct 47)
if($tail.Count-ne2-or $tail[0].sequence-ne47-or $tail[1].sequence-ne48){throw 'Metadata resume suffix differs'}
$passed+=2
foreach($start in @(0,-1,49,[int]::MaxValue)){$caught=$false;try{$null=Get-Phase8MetadataRemainingSchedule direct $start}catch{$caught=$true};if(-not$caught){throw 'Out-of-range metadata start admitted'};$passed++}
"Metadata schedule/work models: $($passed+1) passed"
