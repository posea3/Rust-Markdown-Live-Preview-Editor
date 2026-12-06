$ErrorActionPreference='Stop';$own='target/phase-08-parser-copy-text-costs';$frozen=Join-Path $own frozen-candidate
. ./scripts/phase8-edit-costs-audit.ps1
$outcomes=[Collections.Generic.List[object]]::new()
foreach($kind in 'cpu','allocation'){
 $root=Join-Path $own ('primary-'+$kind)
 foreach($s in @(Get-Phase8EditCostSchedule)){
  $dir=Join-Path $root $s.cohort;$errorMessage=''
  if(-not (Test-Path $dir)){
   try{& ./scripts/profile-phase8-edit-costs.ps1 -Binary (Join-Path $frozen ($kind+'.exe')) -BuildManifest (Join-Path $frozen ($kind+'-build.json')) -Directory $dir -Fixture $s.fixture -Role $s.role -Policy $s.policy -Measurement $kind -Samples $s.samples -Warmups $s.warmups -Protocol 5}catch{$errorMessage=$_.Exception.Message}
  }
  $capture=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable;$process=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
  $valid=$true
  try{$null=Read-Phase8EditCostRecords -Lines ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) -Cpu @(Import-Csv (Join-Path $dir cpu.csv)) -Capture $capture -Process $process -Protocol 5}catch{$valid=$false;$errorMessage=$_.Exception.Message}
  $outcomes.Add([pscustomobject]@{measurement=$kind;cohort=$s.cohort;run_id=$capture.run_id;process_status=$process.status;exit_code=$process.exit_code;validated=$valid;error=$errorMessage})
  "Retained attemptA $kind/$($s.cohort): validated=$valid"
 }
 $pins=[ordered]@{};foreach($file in Get-Phase8EditCostRawFiles|Sort-Object){$pins[$file]=(Get-FileHash (Join-Path $root $file)).Hash}
 @{schema=1;measurement=$kind;files=$pins}|ConvertTo-Json -Depth 5|Set-Content (Join-Path $root raw.manifest.json)
}
$outcomes|Export-Csv (Join-Path $own attempt-a-outcomes.csv) -NoTypeInformation
if($outcomes.Count-ne 24){throw 'AttemptA full schedule membership differs'}
if(-not @($outcomes|Where-Object {-not $_.validated}).Count){throw 'AttemptA rejection unexpectedly absent'}
foreach($action in 'edit','selection'){foreach($role in 'total','stages'){
 & ./scripts/profile-phase8-native.ps1 -Binary (Join-Path $own frozen-native/native-host.exe) -BuildManifest (Join-Path $own frozen-native/environment.json) -Directory (Join-Path $own ('native-'+$action+'-'+$role)) -Fixture mixed-10kb -Role $role -FirstRefresh optimized -Action $action -Samples 1 -Warmups 0 *> (Join-Path $own ('native-'+$action+'-'+$role+'.log'))
}}
'PASS attemptA full24retained as rejected; four original-candidate native smokes complete'
