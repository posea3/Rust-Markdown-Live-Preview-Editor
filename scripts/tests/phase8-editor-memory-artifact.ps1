#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-editor-memory-build.ps1)
$rustc=@('release: 1.90.0','commit-hash: 1159e78c4747b02ef996e55082b704c09b970588','host: x86_64-pc-windows-msvc')
$cargo=@('release: 1.90.0','commit-hash: 840b83a10fb0e039a83f4d70ad032892c287570a','host: x86_64-pc-windows-msvc')
$recipe=New-Phase8StackRecipe $rustc $cargo $false @{} @()
$recipe|Add-Member compiler_executable 'C:/toolchain/rustc.exe';$recipe|Add-Member compiler_sha256 ('A'*64);$recipe|Add-Member cargo_sha256 ('B'*64)
$arguments=@(Get-Phase8EditorMemoryCargoArguments $recipe C:/owned/source/Cargo.toml C:/owned/cache)
$build=@{schema=2;debug=0;recipe=$recipe;cargo_arguments=$arguments}
$rows=@()
foreach($x in @(@('mdedit-ime-lab','examples/ime-lab','mdedit-ime-lab','bin','0.1.0'),@('mdedit-markdown','crates/mdedit-markdown','mdedit_markdown','lib','0.1.0'),@('mdedit-core','crates/mdedit-core','mdedit_core','lib','0.1.0'),@('pulldown-cmark','vendor/pulldown-cmark','pulldown_cmark','lib','0.13.6'))){
 $owner='C:/owned/source/'+$x[1];$native=$x[2]-ceq 'mdedit-ime-lab'
 $rows+=@(@{reason='compiler-artifact';package_id=('path+file:///'+$owner+'#'+$x[0]+'@'+$x[4]);manifest_path=$owner+'/Cargo.toml';target=@{name=$x[2];kind=@($x[3]);src_path=$owner+$(if($native){'/src/main.rs'}else{'/src/lib.rs'})};profile=@{opt_level='3';debuginfo=0;debug_assertions=$false;overflow_checks=$false;test=$false};features=$(if($native){@('native-host-profiling')}else{@()});executable=$(if($native){'C:/owned/cache/x86_64-pc-windows-msvc/release/mdedit-ime-lab.exe'}else{$null})})
}
$rows+=@(@{reason='build-finished';success=$true})
function Lines($r){@($r|ForEach-Object {$_|ConvertTo-Json -Depth 12 -Compress})}
$path=Get-Phase8EditorMemoryArtifact (Lines $rows) $build
if($path-cne 'C:/owned/cache/x86_64-pc-windows-msvc/release/mdedit-ime-lab.exe'){throw 'Native original executable path differs'};$cases=1
foreach($fault in 'features','counter','debug','overflow','assertions','test','owner','source','manifest','output','missing','duplicate','finished','finished-type','trailing','recipe','argument','extra-config','package-command','compiler-path'){
 $r=(Lines $rows)|ForEach-Object {$_|ConvertFrom-Json -AsHashtable};$b=@{schema=2;debug=0;recipe=$recipe;cargo_arguments=@($arguments)}
 switch($fault){
  features{$r[0].features=@()}counter{$r[1].features=@('parse-allocation-profiling')}debug{$r[0].profile.debuginfo=1}overflow{$r[0].profile.overflow_checks=$true}assertions{$r[0].profile.debug_assertions=$true}test{$r[0].profile.test=$true}owner{$r[0].package_id='path+file:///C:/foreign#mdedit-ime-lab@0.1.0'}source{$r[0].target.src_path='C:/foreign/main.rs'}manifest{$r[1].manifest_path='C:/foreign/Cargo.toml'}output{$r[0].executable='C:/foreign/app.exe'}missing{$r=@($r[1..4])}duplicate{$r=@($r[0])+$r}finished{$r[-1].success=$false}'finished-type'{$r[-1].success='true'}trailing{$r+=@(@{reason='compiler-message'})}recipe{$b.debug=1}argument{$b.cargo_arguments=@($arguments|ForEach-Object {if($_-ceq '--release'){'--debug'}else{$_}})}'extra-config'{$b.cargo_arguments+=@('--config','profile.release.codegen-units=32')}'package-command'{$a=@($arguments);$a[[Array]::IndexOf($a,'-p')+1]='mdedit-markdown';$b.cargo_arguments=$a}
  'compiler-path'{$b.recipe=($recipe|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable;$b.recipe.compiler_executable='relative-rustc.exe';$b.cargo_arguments=@(Get-Phase8EditorMemoryCargoArguments $b.recipe C:/owned/source/Cargo.toml C:/owned/cache)}
 }
 $bad=$false;try{$null=Get-Phase8EditorMemoryArtifact (Lines $r) $b}catch{$bad=$true};if(-not $bad){throw "Accepted native artifact $fault"};$cases++
}
"PASS:$cases native original-source/package/feature/recipe/command cases"
