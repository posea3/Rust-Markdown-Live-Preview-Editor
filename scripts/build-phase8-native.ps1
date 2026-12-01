#Requires -Version 7.3
param([string]$Directory='target/phase-08-native-cpu-wait/frozen')
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
if(@(git -C $repo status --porcelain -uno).Count){throw 'Committed clean sources required before native capture build'}
if($env:RUSTFLAGS-or $env:CARGO_ENCODED_RUSTFLAGS){throw 'Native capture recipe requires empty explicit Rust flags'}
$output=[IO.Path]::GetFullPath((Join-Path $repo $Directory));if(Test-Path -LiteralPath $output){throw 'Fresh frozen output required'}
New-Item -ItemType Directory -Path $output|Out-Null
$head=(git -C $repo rev-parse HEAD).Trim()
& cargo build --offline --locked --release --manifest-path (Join-Path $repo 'Cargo.toml') -p mdedit-ime-lab --features native-host-profiling *> (Join-Path $output 'build.log')
if($LASTEXITCODE-ne 0){throw 'Native capture build failed'}
$binary=Join-Path $output 'native-host.exe';Copy-Item -LiteralPath (Join-Path $repo 'target/release/mdedit-ime-lab.exe') -Destination $binary
$files=@(git -C $repo ls-files -- Cargo.toml rust-toolchain.toml examples/ime-lab crates vendor/pulldown-cmark vendor/winit scripts/build-phase8-native.ps1 scripts/profile-phase8-native.ps1 'scripts/phase8-native-*' scripts/extract-phase8-native.ps1 'scripts/tests/phase8-native*')
$hashes=@{};foreach($file in $files){$hashes[$file]=(Get-FileHash -LiteralPath (Join-Path $repo $file)).Hash}
$environment=@{source_commit=$head;source_path=$repo;source_sha256=$hashes;binary_sha256=(Get-FileHash $binary).Hash;lock_sha256=(Get-FileHash (Join-Path $repo 'Cargo.lock')).Hash;recipe_sha256=(Get-FileHash $PSCommandPath).Hash;features='native-host-profiling';rustc=(& rustc -Vv)-join "`n";os=[Environment]::OSVersion.VersionString;cpu=(Get-ItemPropertyValue -LiteralPath 'HKLM:/HARDWARE/DESCRIPTION/System/CentralProcessor/0' -Name ProcessorNameString);logical_processors=[Environment]::ProcessorCount;created_utc=[DateTimeOffset]::UtcNow.ToString('o')}
$environment|ConvertTo-Json -Depth 10|Set-Content -LiteralPath (Join-Path $output 'environment.json')
Copy-Item -LiteralPath (Join-Path $repo 'Cargo.lock') -Destination (Join-Path $output 'Cargo.lock.snapshot')
Write-Output "Frozen native host: $head / $($environment.binary_sha256)"
