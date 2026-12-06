#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-stack-evidence.ps1)
Invoke-Phase8DiagnosticScratch -Repository $repo -Root (Join-Path $repo target/phase-08-stack-cpu-costs) -Work {
 param($directory)
 $path=Join-Path $directory table.csv;$rows=@([pscustomobject]@{metric='kernel';delta=1;percent=$null},[pscustomobject]@{metric='user';delta=-2;percent=-1.5})
 $rows|Export-Csv $path -NoTypeInformation;Assert-Phase8StackTable $rows $path;$cases=1
 foreach($fault in 'order','value'){
  $bad=@(Import-Csv $path);if($fault-ceq 'order'){$bad=@($bad[1],$bad[0])}else{$bad[0].delta=0};$bad|Export-Csv $path -NoTypeInformation
  $failed=$false;try{Assert-Phase8StackTable $rows $path}catch{$failed=$true};if(-not $failed){throw "Accepted $fault"};$cases++
  $rows|Export-Csv $path -NoTypeInformation
 }
 "PASS: $cases null-percentage/row-order/value publication cases"
}
$native=@([pscustomobject]@{variant='pr42';fixture='mixed-1mb';route='parse';rows=@([pscustomobject]@{tagged=$true;top_name='B';weight=0.1D},[pscustomobject]@{tagged=$true;top_name='B';weight=0.2D},[pscustomobject]@{tagged=$true;top_name='A';weight=0.3D})})
$hot=@(Get-Phase8StackHotRows $native)
if($hot.Count-ne 2-or $hot[0].name-cne 'A'-or $hot[1].seconds-isnot [decimal]-or $hot[1].seconds-ne 0.3D){throw 'Decimal hot weights/ordinal tie order differ'}
'PASS: decimal weight conservation and deterministic hot-frame ties'
