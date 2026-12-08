#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-secondpass.ps1)
function Records([string]$Kind){
 $example=Get-Phase8SecondpassExample $Kind;$features=@(Get-Phase8SecondpassFeatures $Kind);$records=@()
 foreach($name in @($example,'mdedit_markdown','mdedit_core','pulldown_cmark')){
  $f=if($name-cin @($example,'mdedit_markdown')){$features}elseif($name-ceq 'pulldown_cmark'-and $Kind-ceq 'access'){@('mdedit-node-access-profiling')}else{@()}
  $records+=@{reason='compiler-artifact';package_id='path+file:///repo/vendor/pulldown-cmark#0.13.6';target=@{name=$name;kind=@($(if($name-ceq $example){'example'}else{'lib'}))};profile=@{opt_level='3';test=$false;debug_assertions=$false;overflow_checks=$false;debuginfo=[int]($Kind-ceq 'symbol')};features=@($f);executable=('C:\frozen\'+$example+'.exe')}
 }
 $ref=$records[-1]|ConvertTo-Json -Depth 8|ConvertFrom-Json -AsHashtable;$ref.package_id='registry+https://github.com/rust-lang/crates.io-index#pulldown-cmark@0.13.6';$ref.features=@();$records+=$ref;$records+=@{reason='build-finished';success=$true};$records
}
$cases=0
foreach($kind in 'cpu','symbol','access'){
 $r=@(Records $kind);$null=Get-Phase8SecondpassArtifact @($r|ForEach-Object {$_|ConvertTo-Json -Depth 8 -Compress}) $kind;$cases++
 foreach($fault in 'extra-feature','missing-feature','reference-feature','debug','overflow','duplicate','missing-vendor','failed','legacy-producer','wrong-executable','wrong-package'){
  if($fault-ceq 'missing-feature'-and $kind-cne 'access'){continue}
  $r=@(Records $kind)
  switch($fault){extra-feature{$r[1].features+=@('constructor-profiling')}'missing-feature'{$r[3].features=@()}'reference-feature'{$r[4].features=@('simd')}debug{$r[0].profile.debuginfo=1-[int]($kind-ceq 'symbol')}overflow{$r[3].profile.overflow_checks=$true}duplicate{$r=@($r[0..4])+$r[0]+$r[5]}'missing-vendor'{$r=@($r[0..2])+$r[4..5]}failed{$r[-1].success=$false}}
  if($fault-ceq 'legacy-producer'){$r[0].target.name='owned_payload_profile';$r[0].executable='C:\frozen\owned_payload_profile.exe';$r[0].features=@()}
  if($fault-ceq 'wrong-executable'){$r[0].executable='C:\frozen\owned_payload_profile.exe'}
  if($fault-ceq 'wrong-package'){$r[0].package_id='path+file:///repo/other#0.1.0'}
  $failed=$false;try{Get-Phase8SecondpassArtifact @($r|ForEach-Object {$_|ConvertTo-Json -Depth 8 -Compress}) $kind|Out-Null}catch{$failed=$true};if(-not $failed){throw "Artifact admitted $kind/$fault"};$cases++
 }
}
"PASS: $cases second-pass exact artifact feature/recipe cases"
