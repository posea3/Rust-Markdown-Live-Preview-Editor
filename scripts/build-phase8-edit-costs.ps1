#Requires -Version 7.3
param([string]$Directory='target/phase-08-group-parse-scan-costs/frozen')
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-edit-costs-provenance.ps1)
if(@(git -C $repo status --porcelain -uno).Count){throw 'Edit-cost clean committed sources required'}
$untracked=@(git -C $repo ls-files --others --exclude-standard -- .cargo crates examples/ime-lab vendor/pulldown-cmark vendor/winit 'scripts/*edit-costs*' 'scripts/tests/*edit-costs*')
if($untracked.Count-or $env:RUSTFLAGS-or $env:CARGO_ENCODED_RUSTFLAGS){throw 'Edit-cost clean source/explicit Rust flags recipe differs'}
$output=[IO.Path]::GetFullPath((Join-Path $repo $Directory))
if(Test-Path -LiteralPath $output){throw 'Edit-cost fresh frozen directory required'}
New-Item -ItemType Directory -Path $output|Out-Null
$head=(git -C $repo rev-parse HEAD).Trim();$lock=(Get-FileHash (Join-Path $repo Cargo.lock)).Hash
$hashes=Get-Phase8EditCostSourcePins $repo $head
Copy-Item -LiteralPath (Join-Path $repo Cargo.lock) -Destination (Join-Path $output Cargo.lock.snapshot)
$environment=@{schema=1;source_commit=$head;lock_sha256=$lock;rustc=(& rustc -Vv)-join "`n";os=[Environment]::OSVersion.VersionString;cpu=(Get-ItemPropertyValue -LiteralPath 'HKLM:/HARDWARE/DESCRIPTION/System/CentralProcessor/0' -Name ProcessorNameString);logical_processors=[Environment]::ProcessorCount;created_utc=[DateTimeOffset]::UtcNow.ToString('o')}
$environment|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $output environment.json)
foreach($kind in @('cpu','allocation')){
 $features=if($kind-ceq 'cpu'){'edit-cost-profiling'}else{'edit-cost-allocation-profiling'}
 & cargo build --offline --locked --release --message-format=json-render-diagnostics --manifest-path (Join-Path $repo Cargo.toml) -p mdedit-ime-lab --features $features 1> (Join-Path $output ($kind+'-cargo.jsonl')) 2> (Join-Path $output ($kind+'-build.log'))
 if($LASTEXITCODE-ne 0){throw "Edit-cost $kind release build failed"}
 $artifact=Get-Phase8EditCostArtifact -Lines ([IO.File]::ReadAllLines((Join-Path $output ($kind+'-cargo.jsonl')))) -Measurement $kind -Protocol 3
 if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count-or (Get-FileHash (Join-Path $repo Cargo.lock)).Hash-cne $lock){throw 'Edit-cost source/lock changed during frozen build'}
 $binary=Join-Path $output ($kind+'.exe');Copy-Item -LiteralPath $artifact -Destination $binary
 @{schema=1;protocol=3;source_commit=$head;source_sha256=$hashes;measurement=$kind;features=(@(Get-Phase8EditCostFeatures $kind)-join ',');binary_sha256=(Get-FileHash $binary).Hash;lock_sha256=$lock;recipe_sha256=$hashes['scripts/build-phase8-edit-costs.ps1']}|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $output ($kind+'-build.json'))
}
Write-Output "Frozen edit-cost ordinary/allocator builds from $head"
