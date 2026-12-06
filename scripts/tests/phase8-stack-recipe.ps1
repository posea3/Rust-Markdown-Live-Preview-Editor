#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-cpu.ps1)
$rust=@('rustc 1.90.0 (1159e78c4 2025-09-14)','release: 1.90.0','commit-hash: 1159e78c4747b02ef996e55082b704c09b970588','host: x86_64-pc-windows-msvc')
$cargo=@('cargo 1.90.0 (840b83a10 2025-07-30)','release: 1.90.0','commit-hash: 840b83a10fb0e039a83f4d70ad032892c287570a','host: x86_64-pc-windows-msvc')
$r=New-Phase8StackRecipe $rust $cargo $false @{} @();if($r.target-cne 'x86_64-pc-windows-msvc'-or $r.settings.overflow_checks-or $r.settings.codegen_units-ne 16){throw 'Canonical recipe differs'};$cases=1
foreach($fault in 'compiler','cargo','host','profile-env','target-env','flags-env','wrapper-env','config'){
 $a=@($rust);$b=@($cargo);$envs=@{};$configs=@()
 switch($fault){compiler{$a[1]='release: 1.91.0'}cargo{$b[2]='commit-hash: wrong'}host{$a[3]='host: aarch64-pc-windows-msvc'}'profile-env'{$envs.CARGO_PROFILE_RELEASE_OVERFLOW_CHECKS='true'}'target-env'{$envs.CARGO_BUILD_TARGET='aarch64-pc-windows-msvc'}'flags-env'{$envs.RUSTFLAGS='-C target-cpu=native'}'wrapper-env'{$envs.RUSTC_WRAPPER='other.exe'}config{$configs=@('external/config.toml')}}
 $failed=$false;try{New-Phase8StackRecipe $a $b $false $envs $configs|Out-Null}catch{$failed=$true};if(-not $failed){throw "Different compiler/recipe certified: $fault"};$cases++
}
"PASS: $cases compiler/target/release/environment/config recipe cases"
$build=@{schema=2;debug=0;recipe=($r|ConvertTo-Json -Depth 6|ConvertFrom-Json -AsHashtable)};$build.recipe.compiler_sha256='A'*64;$build.recipe.cargo_sha256='B'*64
Assert-Phase8StackFreshBuild $build;$n=1
foreach($fault in 'legacy','target','overflow','boolean','compiler-hash'){
 $bad=$build|ConvertTo-Json -Depth 8|ConvertFrom-Json -AsHashtable
 switch($fault){legacy{$bad.schema=1}target{$bad.recipe.target='aarch64-pc-windows-msvc'}overflow{$bad.recipe.settings.overflow_checks=$true}boolean{$bad.recipe.settings.debug_assertions='False'}'compiler-hash'{$bad.recipe.compiler_sha256=''}}
 $failed=$false;try{Assert-Phase8StackFreshBuild $bad}catch{$failed=$true};if(-not $failed){throw "Fresh capture accepted $fault"};$n++
}
"PASS: $n fresh manifest schema/target/typed recipe cases"
