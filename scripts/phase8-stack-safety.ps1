#Requires -Version 7.3
function Assert-Phase8StackOutput {
 param([string]$Repository,[string]$Directory)
 $repo=[IO.Path]::GetFullPath($Repository);$path=Assert-Phase8DiagnosticScratchRoot $repo $Directory
 $own=Join-Path $repo target/phase-08-stack-cpu-costs
 if(-not $path.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))-or (Test-Path -LiteralPath $path)){throw 'Stack output requires a fresh directory inside owned scratch'}
 $path
}
function Complete-Phase8StackProcesses {
 param($Sampler,[bool]$SamplerStarted,$Child,[Threading.Tasks.Task]$StderrTask,[string]$OriginalFailure,[bool]$StopRequested,[ValidateRange(1,5000)][int]$GraceMilliseconds=5000)
 $clock=[Diagnostics.Stopwatch]::StartNew();$errors=[Collections.Generic.List[string]]::new()
 $sample=[pscustomobject]@{exit_available=$false;exit_code=$null;exit_100ns=$null;cleanup_error=''};$target=$null
 try{
  if($SamplerStarted){
   try{if(-not $Sampler.HasExited){try{$Sampler.Kill($true)}catch{$errors.Add('sampler kill: '+$_.Exception.Message)}}
    $remaining=[Math]::Max(0,$GraceMilliseconds-[int][Math]::Ceiling($clock.Elapsed.TotalMilliseconds))
    if(-not $Sampler.HasExited){$null=$Sampler.WaitForExit($remaining)}
    if($Sampler.HasExited){$sample.exit_available=$true;$sample.exit_code=$Sampler.ExitCode;$sample.exit_100ns=[string]$Sampler.ExitTime.ToUniversalTime().ToFileTimeUtc()}else{$errors.Add('sampler exit unavailable after cleanup deadline')}
   }catch{$errors.Add('sampler status: '+$_.Exception.Message)}
  }
 }finally{
  try{if($null-ne $Sampler){try{$Sampler.Dispose()}catch{$errors.Add('sampler dispose: '+$_.Exception.Message)}}}
  finally{
   # Target cleanup runs even when sampler launch/status/kill/disposal fails.
   $remaining=[Math]::Max(1,$GraceMilliseconds-[int][Math]::Ceiling($clock.Elapsed.TotalMilliseconds))
   $target=Complete-Phase8OwnedPayloadChild $Child $StderrTask $OriginalFailure $StopRequested $remaining
  }
 }
 $sample.cleanup_error=$errors-join '; '
 [pscustomobject]@{sampler=$sample;child=$target;cleanup_error=(@($sample.cleanup_error,$target.cleanup_error)|Where-Object {$_})-join '; ';elapsed_ms=$clock.Elapsed.TotalMilliseconds}
}
function Assert-Phase8StackToolFiles {
 param([string]$Directory,[System.Collections.IDictionary]$Pins)
 $files=@(Get-ChildItem -LiteralPath $Directory -File|Where-Object {$_.Extension.ToLowerInvariant()-in @('.dll','.exe')})
 if((Compare-Object @($files.Name|Sort-Object) @($Pins.Keys|Sort-Object))){throw 'Profiler executable/DLL membership differs'}
 foreach($file in $files){if($file.Attributes-band [IO.FileAttributes]::ReparsePoint-or (Get-FileHash -LiteralPath $file.FullName).Hash-cne $Pins[$file.Name]){throw 'Profiler executable/DLL bytes differ'}}
}
function Assert-Phase8StackProfiler {
 param([string]$Profiler)
 $repo=Split-Path $PSScriptRoot -Parent;$manifest=Join-Path $repo docs/performance/2026-12-07-stack-cpu/native-tools.json
 if((Get-FileHash $manifest).Hash-cne 'BFA331F7D6A8B4D9795096009CE9EA849318D9F06FCA73CE75571717C59E6954'){throw 'Pinned native tool manifest differs'}
 $p=Get-Content $manifest -Raw|ConvertFrom-Json -AsHashtable;$pins=@{}
 foreach($key in $p.files.Keys){if($key-cmatch '^sleepy/app/([^/]+\.(exe|dll))$'){$pins[$Matches[1]]=$p.files[$key]}}
 $file=Get-Item -LiteralPath $Profiler
 if(-not [string]::Equals($file.Name,'sleepy.exe',[StringComparison]::OrdinalIgnoreCase)){throw 'Use the verified x64 sleepy.exe'}
 Assert-Phase8StackToolFiles $file.DirectoryName $pins
 [pscustomobject]@{path=$file.FullName;binary_sha256=$pins['sleepy.exe'];files=$pins;manifest_sha256=(Get-FileHash $manifest).Hash}
}
function New-Phase8StackRecipe {
 param([string[]]$Rustc,[string[]]$Cargo,[bool]$Symbol,[hashtable]$Environment,[string[]]$Configurations)
 foreach($pair in @(@($Rustc,'1159e78c4747b02ef996e55082b704c09b970588'),@($Cargo,'840b83a10fb0e039a83f4d70ad032892c287570a'))){
  foreach($required in @('release: 1.90.0',('commit-hash: '+$pair[1]),'host: x86_64-pc-windows-msvc')){if(@($pair[0]|Where-Object {$_-ceq $required}).Count-ne 1){throw 'Fresh producer requires pinned Rust/Cargo1.90 Windows64 toolchain'}}
 }
 foreach($key in $Environment.Keys){if([string]$Environment[$key]-and $key-cmatch '^(RUSTFLAGS|CARGO_ENCODED_RUSTFLAGS|RUSTC.*|CARGO_PROFILE_.*|CARGO_BUILD_(TARGET|RUSTFLAGS|RUSTC.*)|CARGO_TARGET_.*_(RUSTFLAGS|LINKER|RUNNER))$'){throw ('Noncanonical compiler environment: '+$key)}}
 if($Configurations.Count){throw 'Fresh producer requires no ambient Cargo config or manifest profile overrides'}
 [pscustomobject]@{schema=1;target='x86_64-pc-windows-msvc';rustc=$Rustc;cargo=$Cargo;settings=[ordered]@{opt_level=3;debug=[int]$Symbol;debug_assertions=$false;overflow_checks=$false;lto=$false;panic='unwind';incremental=$false;codegen_units=16;rpath=$false;strip='none';split_debuginfo='packed'}}
}
function Get-Phase8StackCargoConfigs {
 param([string]$Directory,[string]$CargoDirectory)
 for($item=[IO.DirectoryInfo]::new([IO.Path]::GetFullPath($Directory));$null-ne $item;$item=$item.Parent){foreach($name in '.cargo/config','.cargo/config.toml'){$path=Join-Path $item.FullName $name;if(Test-Path -LiteralPath $path){$path}}}
 foreach($name in 'config','config.toml'){$path=Join-Path $CargoDirectory $name;if(Test-Path -LiteralPath $path){$path}}
}
function Get-Phase8StackFreshRecipe {
 param([string]$Directory,[bool]$Symbol)
 $envs=@{};foreach($item in Get-ChildItem Env:){if($item.Name-cmatch '^(RUST|CARGO_(PROFILE_|BUILD_|TARGET_|ENCODED_RUSTFLAGS))'){$envs[$item.Name]=$item.Value}}
 $cargoDirectory=if($env:CARGO_HOME){[IO.Path]::GetFullPath($env:CARGO_HOME)}else{Join-Path ([Environment]::GetFolderPath('UserProfile')) .cargo}
 $configs=@(Get-Phase8StackCargoConfigs $Directory $cargoDirectory)
 $manifest=Join-Path $Directory Cargo.toml;if((Test-Path $manifest)-and [IO.File]::ReadAllText($manifest)-cmatch '(?m)^\s*\[profile\.'){$configs+=@('frozen manifest profile overrides')}
 $rustcPath=(& rustup which rustc).Trim();if($LASTEXITCODE){throw 'Actual rustc unavailable'};$cargoPath=(& rustup which cargo).Trim();if($LASTEXITCODE){throw 'Actual cargo unavailable'}
 $rustc=@(& $rustcPath -Vv);if($LASTEXITCODE){throw 'Actual rustc identity unavailable'};$cargo=@(& $cargoPath -Vv);if($LASTEXITCODE){throw 'Actual cargo identity unavailable'}
 $r=New-Phase8StackRecipe $rustc $cargo $Symbol $envs $configs
 foreach($entry in @(@('compiler_executable',$rustcPath),@('cargo_executable',$cargoPath),@('compiler_sha256',(Get-FileHash $rustcPath).Hash),@('cargo_sha256',(Get-FileHash $cargoPath).Hash))){$r|Add-Member $entry[0] $entry[1]}
 $r
}
function Assert-Phase8StackFreshBuild {
 param($Build)
 if($Build.schema-ne 2-or $Build.recipe.schema-ne 1){throw 'Fresh capture requires schema2 compiler recipe'}
 $expected=New-Phase8StackRecipe $Build.recipe.rustc $Build.recipe.cargo ([bool]$Build.debug) @{} @()
 if($Build.recipe.target-cne $expected.target-or $Build.recipe.compiler_sha256-cnotmatch '^[A-F0-9]{64}$'-or $Build.recipe.cargo_sha256-cnotmatch '^[A-F0-9]{64}$'){throw 'Fresh compiler/target identity differs'}
 $settings=$Build.recipe.settings
 if((Compare-Object @($settings.Keys|Sort-Object) @($expected.settings.Keys|Sort-Object))){throw 'Fresh release setting membership differs'}
 foreach($key in $expected.settings.Keys){if([string]$settings[$key]-cne [string]$expected.settings[$key]-or ($expected.settings[$key]-is [bool]-and $settings[$key]-isnot [bool])){throw 'Fresh release recipe differs'}}
}
