#Requires -Version 7.3
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot phase8-build-drop-protocol.ps1) -Case artifact
. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-builder-assembly.ps1)
function AssemblyRecords([string]$Kind){
 $example=Get-Phase8BuilderAssemblyExample $Kind;$features=@(Get-Phase8BuilderAssemblyFeatures $Kind);$rows=@(Records)
 foreach($r in $rows|Where-Object reason -CEQ compiler-artifact){
  $r.profile.debuginfo=[int]($Kind-cne 'builder-requests')
  if($r.target.name-cin @('consumer_native','mdedit_markdown')){$r.features=@($features)}
  if($r.target.name-ceq 'consumer_native'){$r.target.name=$example;$r.target.src_path=$r.target.src_path.Replace('consumer_native.rs',$example+'.rs');$r.executable=$r.executable.Replace('consumer_native.exe',$example+'.exe')}
 };$rows
}
$cases=0
foreach($kind in 'native','native-control','builder-requests'){
 $recipe=Get-Content (Join-Path $PSScriptRoot ../../docs/performance/2026-12-09-builder-assembly/builds/diagnosis/baseline/native-build.json) -Raw|ConvertFrom-Json -AsHashtable
 $recipe=$recipe.recipe;$recipe.settings.debug=[int]($kind-cne 'builder-requests')
 $build=@{cargo_arguments=@(Get-Phase8BuilderAssemblyCargoArguments $recipe $kind 'C:/native-source/Cargo.toml' 'C:/native-cache');recipe=$recipe}
 $rows=@(AssemblyRecords $kind);$null=Get-Phase8BuilderAssemblyArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 10 -Compress}) $kind $build;$cases++
 foreach($fault in 'counter-mix','debug','foreign','target','argument','duplicate'){
  $rows=@(AssemblyRecords $kind);$bb=$build|ConvertTo-Json -Depth 5|ConvertFrom-Json -AsHashtable
  switch($fault){counter-mix{$rows[1].features+=@('parse-allocation-profiling')}debug{$rows[1].profile.debuginfo=2}foreign{$rows[0].package_id='path+file:///C:/foreign/crates/mdedit-markdown#0.1.0'}target{$rows[0].executable='C:/foreign/producer.exe'}argument{$bb.cargo_arguments[-1]='consumer-kernel,request-profiling'}duplicate{$rows+=@($rows[0])}}
  $failed=$false;try{$null=Get-Phase8BuilderAssemblyArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 10 -Compress}) $kind $bb}catch{$failed=$true};if(-not $failed){throw "Accepted assembly artifact $kind/$fault"};$cases++
 }
}
"PASS: $cases assembly origin/debug/feature-counter separation cases"
