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
Write-Output "PASS: $cases native artifact/provenance cases"
