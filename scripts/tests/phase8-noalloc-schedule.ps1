#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-noalloc.ps1)
$sizes=[ordered]@{'diagnosis-requests'=9;'diagnosis-cpu'=4;'diagnosis-editor'=4;cpu=48;controls=14;diagnostics=36;requests=18;'editor-total'=24;'editor-controls'=8;'editor-stages'=4}
$total=0
foreach($g in $sizes.Keys){
 $s=@(Get-Phase8NoallocSchedule $g)
 if($s.Count-ne $sizes[$g]-or @($s.directory|Sort-Object -Unique).Count-ne $s.Count){throw "Schedule coverage differs:$g"}
 for($i=0;$i-lt $s.Count;$i++){if($s[$i].sequence-ne $i+1){throw 'Schedule sequence differs'}}
 $total+=$s.Count
}
if($total-ne 169){throw 'Frozen study total differs'}
$cpu=@(Get-Phase8NoallocSchedule cpu)
for($i=0;$i-lt 48;$i+=4){if(($cpu[$i..($i+3)].variant-join ',')-cne 'baseline,candidate,candidate,baseline'){throw 'CPU ABBA differs'}}
$native=@(Get-Phase8NoallocSchedule editor-total)
for($i=0;$i-lt 24;$i+=4){if(($native[$i..($i+3)].variant-join ',')-cne 'baseline,candidate,candidate,baseline'){throw 'Editor ABBA differs'}}
foreach($s in @($native)+@(Get-Phase8NoallocSchedule editor-stages)+@(Get-Phase8NoallocSchedule diagnosis-editor)){
 if($s.fixture-cne 'mixed-1mb'-or $s.kind-cne 'native-editor'-or $s.route-cnotin @('edit','selection')-or $s.iterations-ne 1-or $s.warmups-ne 0-or $s.role-cnotin @('total','stages')){throw 'Native1MB work differs'}
}
foreach($s in Get-Phase8NoallocSchedule editor-controls){if($s.fixture-cnotin @('mixed-10kb','mixed-100kb')-or $s.role-cne 'total'-or $s.iterations-ne 3-or $s.warmups-ne 1){throw 'Native small control differs'}}
foreach($kind in 'cpu','parse-allocation','constructor-growth','child-requests'){$null=Get-Phase8NoallocFeatures $kind;$null=Get-Phase8NoallocExample $kind}
$bad=$false;try{$null=Get-Phase8NoallocFeatures native}catch{$bad=$true};if(-not $bad){throw 'Accepted unplanned sampler kind'}
foreach($wrong in 'CPU','Editor-total','unknown'){$bad=$false;try{$null=Get-Phase8NoallocSchedule $wrong}catch{$bad=$true};if(-not $bad){throw 'Accepted noncanonical schedule group'}}
'PASS:10 groups/17 diagnoses/152 comparisons,ABBA,roles/actions/work/features'
