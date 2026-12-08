#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-growth-copy.ps1)
$head=(git -C $repo rev-parse HEAD).Trim();$cases=0
$lock=(Get-FileHash (Join-Path $repo docs/performance/2026-12-08-growth-copy/Cargo.lock.snapshot)).Hash
foreach($variant in 'baseline','candidate'){
 $build=Get-Content (Join-Path $repo ('docs/performance/2026-12-08-growth-copy/builds/'+$variant+'/symbol-parse-build.json')) -Raw|ConvertFrom-Json -AsHashtable
 Assert-Phase8GrowthCopyNativeIdentity $repo $build $head $lock;$cases++
}
foreach($fault in 'lock','root-lock','unrelated','runtime-after-build'){
 $bad=($build|ConvertTo-Json -Depth 15)|ConvertFrom-Json -AsHashtable
 switch($fault){lock{$bad.lock_sha256='0'*64}unrelated{$bad.controller_commit='0'*40}runtime-after-build{$bad.controller_commit=Get-Phase8GrowthCopyRuntime baseline ''}}
 $givenLock=if($fault-ceq 'root-lock'){'0'*64}else{$lock}
 $failed=$false;try{Assert-Phase8GrowthCopyNativeIdentity $repo $bad $head $givenLock}catch{$failed=$true};if(-not $failed){throw "Native accepted $fault"};$cases++
}
"PASS: $cases native frozen ancestry/pinned-lock preflight cases"
