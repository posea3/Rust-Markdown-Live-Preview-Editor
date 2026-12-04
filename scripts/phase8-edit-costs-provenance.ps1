#Requires -Version 7.3
function Get-Phase8EditCostFeatures {
 param([string]$Measurement)
 if($Measurement-ceq 'cpu'){@('edit-cost-profiling')}
 elseif($Measurement-ceq 'allocation'){@('allocation-profiling','edit-cost-allocation-profiling','edit-cost-profiling')}
 else{throw 'Edit-cost measurement kind differs'}
}
function Get-Phase8EditCostArtifact {
 param([AllowEmptyCollection()][string[]]$Lines,[string]$Measurement)
 $expected=@(Get-Phase8EditCostFeatures $Measurement)
 $artifacts=@(foreach($line in $Lines){
  $row=$line|ConvertFrom-Json
  if($row.reason-ceq 'compiler-artifact'-and $row.target.name-ceq 'mdedit-ime-lab'-and 'bin'-cin $row.target.kind-and $row.executable){$row}
 })
 if($artifacts.Count-ne 1){throw 'Edit-cost Cargo artifact membership differs'}
 $artifact=$artifacts[0]
 if(-not [IO.Path]::IsPathFullyQualified([string]$artifact.executable)-or $artifact.profile.opt_level-cne '3'-or $artifact.profile.test-isnot [bool]-or $artifact.profile.test-or $artifact.profile.debug_assertions-isnot [bool]-or $artifact.profile.debug_assertions-or (@($artifact.features|Sort-Object)-join ',')-cne (@($expected|Sort-Object)-join ',')){throw 'Edit-cost Cargo artifact recipe/features differ'}
 return [string]$artifact.executable
}
