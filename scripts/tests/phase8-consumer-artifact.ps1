#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-consumer.ps1)
function Records([string]$Kind){
 $example=Get-Phase8ConsumerExample $Kind;$features=@(Get-Phase8ConsumerFeatures $Kind);$records=@()
 foreach($name in @($example,'mdedit_markdown','mdedit_core','pulldown_cmark')){
  $f=if($name-cin @($example,'mdedit_markdown')){$features}else{@()}
  $records+=@{reason='compiler-artifact';package_id=$(if($name-cin @($example,'mdedit_markdown')){'path+file:///C:/frozen/source-current/crates/mdedit-markdown#0.1.0'}else{'path+file:///repo/vendor/pulldown-cmark#0.13.6'});target=@{name=$name;src_path=('C:/frozen/source-current/crates/mdedit-markdown/'+$(if($name-ceq $example){'examples/'+$example+'.rs'}else{'src/lib.rs'}));kind=@($(if($name-ceq $example){'example'}else{'lib'}))};profile=@{opt_level='3';test=$false;debug_assertions=$false;overflow_checks=$false;debuginfo=[int]($Kind-ceq 'never')};features=@($f);executable=('C:/frozen/rust-cache/x86_64-pc-windows-msvc/release/examples/'+$example+'.exe')}
 }
 $ref=$records[-1]|ConvertTo-Json -Depth 8|ConvertFrom-Json -AsHashtable;$ref.package_id='registry+https://github.com/rust-lang/crates.io-index#pulldown-cmark@0.13.6';$ref.features=@();$records+=$ref;$records+=@{reason='build-finished';success=$true};$records
}
$build=@{cargo_arguments=@('--manifest-path','C:/frozen/source-current/Cargo.toml','--target-dir','C:/frozen/rust-cache');recipe=@{target='x86_64-pc-windows-msvc'}}
$cases=0
foreach($kind in 'cpu','consumer'){
 $r=@(Records $kind);$null=Get-Phase8ConsumerArtifact @($r|ForEach-Object {$_|ConvertTo-Json -Depth 8 -Compress}) $kind $build;$cases++
 foreach($fault in 'extra-feature','missing-feature','reference-feature','debug','overflow','duplicate','missing-vendor','failed','legacy-producer','wrong-executable','wrong-package'){
  if($fault-ceq 'missing-feature'-and $kind-cne 'consumer'){continue}
  $r=@(Records $kind)
  switch($fault){extra-feature{$r[1].features+=@('constructor-profiling')}'missing-feature'{$r[1].features=@()}'reference-feature'{$r[4].features=@('simd')}debug{$r[0].profile.debuginfo=1-[int]($kind-ceq 'never')}overflow{$r[3].profile.overflow_checks=$true}duplicate{$r=@($r[0..4])+$r[0]+$r[5]}'missing-vendor'{$r=@($r[0..2])+$r[4..5]}failed{$r[-1].success=$false}}
  if($fault-ceq 'legacy-producer'){$r[0].target.name='owned_payload_profile';$r[0].executable='C:\frozen\owned_payload_profile.exe';$r[0].features=@()}
  if($fault-ceq 'wrong-executable'){$r[0].executable='C:\frozen\owned_payload_profile.exe'}
  if($fault-ceq 'wrong-package'){$r[0].package_id='path+file:///repo/other#0.1.0'}
  $failed=$false;try{Get-Phase8ConsumerArtifact @($r|ForEach-Object {$_|ConvertTo-Json -Depth 8 -Compress}) $kind $build|Out-Null}catch{$failed=$true};if(-not $failed){throw "Artifact admitted $kind/$fault"};$cases++
 }
}
"PASS: $cases consumer exact artifact feature/recipe cases"
