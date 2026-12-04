#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo scripts/phase8-edit-costs-provenance.ps1
if(Test-Path -LiteralPath $helper){. $helper}
$cases=0
foreach($kind in @('cpu','allocation')){
 $features=if($kind-ceq 'cpu'){@('edit-cost-profiling')}else{@('allocation-profiling','edit-cost-allocation-profiling','edit-cost-profiling')}
 $path=[IO.Path]::GetFullPath((Join-Path $repo ('target/model-'+$kind+'.exe')))
 $row=@{reason='compiler-artifact';target=@{name='mdedit-ime-lab';kind=@('bin')};executable=$path;profile=@{opt_level='3';debug_assertions=$false;test=$false};features=$features}
 if((Get-Phase8EditCostArtifact -Lines @($row|ConvertTo-Json -Depth 6 -Compress) -Measurement $kind)-cne $path){throw 'Edit-cost artifact selection differs'};$cases++
 foreach($fault in @('missing','duplicate','relative','debug','test','feature','extra-feature')){
  $bad=($row|ConvertTo-Json -Depth 6)|ConvertFrom-Json -AsHashtable
  switch($fault){relative{$bad.executable='relative.exe'}debug{$bad.profile.opt_level='0'}test{$bad.profile.test=$true}feature{$bad.features=@('native-host-profiling')}extra-feature{$bad.features=@($bad.features)+@('projection-profiling')}}
  $lines=@($bad|ConvertTo-Json -Depth 6 -Compress);if($fault-ceq 'missing'){$lines=@()};if($fault-ceq 'duplicate'){$lines+=,$lines[0]}
  $failure=$null;try{Get-Phase8EditCostArtifact -Lines $lines -Measurement $kind|Out-Null}catch{$failure=$_.Exception.Message}
  if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Artifact mutation accepted: $kind/$fault"};$cases++
 }
}
Write-Output "PASS: $cases edit-cost build artifact provenance cases"
