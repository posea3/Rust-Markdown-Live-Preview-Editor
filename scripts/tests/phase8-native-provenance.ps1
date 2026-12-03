#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo 'scripts/phase8-native-provenance.ps1'
if(Test-Path $helper){. $helper}
$path=[IO.Path]::GetFullPath((Join-Path $repo 'target/alternate-native-target/release/mdedit-ime-lab.exe'))
$artifact=@{reason='compiler-artifact';target=@{name='mdedit-ime-lab';kind=@('bin')};executable=$path}|ConvertTo-Json -Compress
if((Get-Phase8NativeArtifact @('{"reason":"build-finished","success":true}',$artifact))-cne $path){throw 'Native Cargo executable path was not used'}
$cases=1
foreach($bad in @(@(),@($artifact,$artifact),@($artifact.Replace('"bin"','"lib"')),@($artifact.Replace('mdedit-ime-lab','unrelated')))){
 $failed=$false;try{Get-Phase8NativeArtifact $bad|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Native artifact ambiguity accepted'};$cases++
}
# A binary from a different build must never inherit the current checkout HEAD.
$root=Join-Path $repo ('target/phase-08-native-cpu-wait/provenance-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $root|Out-Null
$binary=Join-Path $root 'native.exe';[IO.File]::WriteAllText($binary,'owned test artifact')
$manifest=Join-Path $root 'environment.json'
@{schema=2;source_commit=('a'*40);features='native-host-profiling';binary_sha256=('B'*64);source_sha256=@{'scripts/phase8-native-provenance.ps1'=(Get-FileHash $helper).Hash}}|ConvertTo-Json -Depth 8|Set-Content $manifest
$failed=$false;try{Read-Phase8NativeBuild $manifest $binary $repo|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Native mismatched binary provenance accepted'};$cases++
foreach($pair in @(@('2026-12-02-native-cpu-wait',1),@('2026-12-02-native-cpu-wait-v2',2),@('2026-12-02-render-preparation',3),@('2026-12-03-anchor-layout',4))){
 $build=Get-Content (Join-Path $repo ('docs/performance/'+$pair[0]+'/environment.json')) -Raw|ConvertFrom-Json
 Assert-Phase8NativeProducerProtocol -Build $build -Protocol $pair[1] -Repository $repo;$cases++
}
foreach($case in @('wrong-protocol','wrong-source-pin')){
 $build=Get-Content (Join-Path $repo 'docs/performance/2026-12-03-anchor-layout/environment.json') -Raw|ConvertFrom-Json
 $version=4;if($case-ceq 'wrong-protocol'){$version=3}else{$build.source_sha256.'examples/ime-lab/src/native_profile.rs'='0'*64}
 $failure=$null;try{Assert-Phase8NativeProducerProtocol -Build $build -Protocol $version -Repository $repo}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*protocol*'){throw "Native producer protocol false acceptance: $case/$failure"};$cases++
}
$producer='0fc425de855e73ed8b532ad4361377ea6d485b3e'
$sourceFile='examples/ime-lab/src/native_profile.rs'
. (Join-Path $repo 'scripts/phase8-evidence-identities.ps1')
$sourceBytes=Read-Phase8GitBytes $repo @('show',($producer+':'+$sourceFile)) 'Pinned protocol5 probe source unavailable'
$build=[pscustomobject]@{source_commit=$producer;source_sha256=[pscustomobject]@{$sourceFile=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($sourceBytes))}}
Assert-Phase8NativeProducerProtocol -Build $build -Protocol 5 -Repository $repo;$cases++
foreach($version in @(1,2,3,4)){
 $failure=$null;try{Assert-Phase8NativeProducerProtocol -Build $build -Protocol $version -Repository $repo}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*protocol*'){throw "Native protocol5 producer mislabeled as $version"};$cases++
}
$producer='624c96781fc565e824662c481733ab48ad7ef553'
$sourceBytes=Read-Phase8GitBytes $repo @('show',($producer+':'+$sourceFile)) 'Pinned protocol6 probe source unavailable'
$build=[pscustomobject]@{source_commit=$producer;source_sha256=[pscustomobject]@{$sourceFile=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($sourceBytes))}}
Assert-Phase8NativeProducerProtocol -Build $build -Protocol 6 -Repository $repo;$cases++
foreach($version in @(1,2,3,4,5)){
 $failure=$null;try{Assert-Phase8NativeProducerProtocol -Build $build -Protocol $version -Repository $repo}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*protocol*'){throw "Native protocol6 producer mislabeled as $version"};$cases++
}
Write-Output "PASS: $cases native artifact/provenance cases"
