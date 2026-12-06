#Requires -Version 7.3
param([string]$Directory='target/phase-08-parser-copy-text-costs/frozen-kernels')
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-parser-copy-kernels.ps1)
if(@(git -C $repo status --porcelain -uno).Count-or $env:RUSTFLAGS-or $env:CARGO_ENCODED_RUSTFLAGS){throw 'Parser copy kernels require clean committed sources/normal recipe'}
$output=[IO.Path]::GetFullPath((Join-Path $repo $Directory));if(Test-Path -LiteralPath $output){throw 'Parser copy kernels require fresh output'}
New-Item -ItemType Directory $output|Out-Null
$head=(git -C $repo rev-parse HEAD).Trim();$lock=(Get-FileHash (Join-Path $repo Cargo.lock)).Hash
$sources=Get-Phase8EditCostSourcePins $repo $head;$recipe='scripts/build-phase8-parser-copy-kernels.ps1'
$recipeHash=@(Get-Phase8IdentityHashes (Read-Phase8GitBytes $repo @('show',($head+':'+$recipe)) 'Parser copy recipe unavailable'))[0]
Assert-Phase8Identity $recipeHash ([IO.File]::ReadAllBytes($PSCommandPath)) 'Parser copy recipe changed'
Copy-Item -LiteralPath (Join-Path $repo Cargo.lock) -Destination (Join-Path $output Cargo.lock.snapshot)
@{schema=1;source_commit=$head;lock_sha256=$lock;rustc=(& rustc -Vv)-join "`n";os=[Environment]::OSVersion.VersionString;cpu=(Get-ItemPropertyValue -LiteralPath 'HKLM:/HARDWARE/DESCRIPTION/System/CentralProcessor/0' -Name ProcessorNameString);logical_processors=[Environment]::ProcessorCount;created_utc=[DateTimeOffset]::UtcNow.ToString('o')}|ConvertTo-Json|Set-Content (Join-Path $output environment.json)
foreach($mode in 'cpu','allocation','growth'){
 $features=@(Get-Phase8ParserCopyKernelFeatures $mode)-join ','
 Push-Location -LiteralPath $repo
 try{& cargo build --offline --locked --release --message-format=json-render-diagnostics --manifest-path (Join-Path $repo Cargo.toml) -p mdedit-ime-lab --example parser_copy_profile --features $features 1>(Join-Path $output ($mode+'-cargo.jsonl')) 2>(Join-Path $output ($mode+'-build.log'));if($LASTEXITCODE){throw "Parser copy $mode build failed"}}finally{Pop-Location}
 $artifact=Get-Phase8ParserCopyKernelArtifact ([IO.File]::ReadAllLines((Join-Path $output ($mode+'-cargo.jsonl')))) $mode
 $binary=Join-Path $output ($mode+'.exe');Copy-Item -LiteralPath $artifact -Destination $binary
 if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count-or (Get-FileHash (Join-Path $repo Cargo.lock)).Hash-cne $lock){throw 'Parser copy sources changed during build'}
 @{schema=1;mode=$mode;source_commit=$head;source_sha256=$sources;features=$features;recipe_path=$recipe;recipe_sha256=$recipeHash;lock_sha256=$lock;binary_sha256=(Get-FileHash $binary).Hash}|ConvertTo-Json -Depth 8|Set-Content (Join-Path $output ($mode+'-build.json'))
}
"Frozen parser copy kernels from $head"
