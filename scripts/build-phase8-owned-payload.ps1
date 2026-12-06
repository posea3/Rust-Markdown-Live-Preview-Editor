#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-owned-payload.ps1)
if(-not $IsWindows-or [IntPtr]::Size-ne 8){throw 'Owned payload formal build requires Windows64'}
if(@(git -C $repo status --porcelain -uno).Count-or $env:RUSTFLAGS-or $env:CARGO_ENCODED_RUSTFLAGS){throw 'Owned payload build requires committed clean sources/normal flags'}
$output=if([IO.Path]::IsPathRooted($Directory)){[IO.Path]::GetFullPath($Directory)}else{[IO.Path]::GetFullPath((Join-Path $repo $Directory))}
$boundary=Join-Path $repo target/phase-08-owned-payload-costs
if(-not $output.StartsWith($boundary+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)-or (Test-Path $output)){throw 'Owned payload build needs fresh owned output'}
New-Item -ItemType Directory $output|Out-Null;$head=(git -C $repo rev-parse HEAD).Trim();$lock=(Get-FileHash (Join-Path $repo Cargo.lock)).Hash;$sources=Get-Phase8EditCostSourcePins $repo $head
if($lock-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Owned payload lock differs'}
$recipe='scripts/build-phase8-owned-payload.ps1';$recipeHash=@(Get-Phase8IdentityHashes (Read-Phase8GitBytes $repo @('show',($head+':'+$recipe)) 'Owned payload recipe unavailable'))[0]
Copy-Item -LiteralPath (Join-Path $repo Cargo.lock) -Destination (Join-Path $output Cargo.lock.snapshot)
$collectors=@{};foreach($path in @(Get-Phase8OwnedPayloadCollectors)){$collectors[$path]=(Get-FileHash -LiteralPath (Join-Path $repo $path)).Hash}
@{schema=1;source_commit=$head;lock_sha256=$lock;rustc=(& rustc -Vv)-join "`n";os=[Environment]::OSVersion.VersionString;cpu=(Get-ItemPropertyValue -LiteralPath 'HKLM:/HARDWARE/DESCRIPTION/System/CentralProcessor/0' -Name ProcessorNameString);logical_processors=[Environment]::ProcessorCount;created_utc=[DateTimeOffset]::UtcNow.ToString('o')}|ConvertTo-Json|Set-Content (Join-Path $output environment.json)
foreach($kind in 'parse-cpu','parse-allocation','constructor-cpu','constructor-growth','legacy-normal','legacy-detail'){
 $legacy=$kind.StartsWith('legacy-',[StringComparison]::Ordinal);$features=if($legacy){if($kind-ceq 'legacy-detail'){@('parse-allocation-profiling')}else{@()}}else{@(Get-Phase8OwnedPayloadFeatures $kind)}
 $package=if($legacy){'mdedit-ime-lab'}else{'mdedit-markdown'};$example=if($legacy){'phase8_profile'}else{'owned_payload_profile'}
 $arguments=@('build','--offline','--locked','--release','--message-format=json-render-diagnostics','--manifest-path',(Join-Path $repo Cargo.toml),'-p',$package,'--example',$example,'--no-default-features')
 if($features.Count){$arguments+=@('--features',($features-join ','))}
 Push-Location -LiteralPath $repo
 try{& cargo @arguments 1>(Join-Path $output ($kind+'-cargo.jsonl')) 2>(Join-Path $output ($kind+'-build.log'));if($LASTEXITCODE){throw "Owned payload build failed: $kind"}}finally{Pop-Location}
 $artifact=if($legacy){Get-Phase8ParserStorageArtifact ([IO.File]::ReadAllLines((Join-Path $output ($kind+'-cargo.jsonl')))) $(if($kind-ceq 'legacy-detail'){'detail'}else{'normal'})}else{Get-Phase8OwnedPayloadArtifact ([IO.File]::ReadAllLines((Join-Path $output ($kind+'-cargo.jsonl')))) $kind}
 $binary=Join-Path $output ($kind+'.exe');Copy-Item -LiteralPath $artifact -Destination $binary
 if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count-or (Get-FileHash (Join-Path $repo Cargo.lock)).Hash-cne $lock){throw 'Owned payload sources changed during freeze'}
 $mode=if($kind-ceq 'parse-allocation'){'allocation'}elseif($kind-ceq 'constructor-growth'){'growth'}elseif($legacy){$kind.Substring(7)}else{'cpu'}
 $route=if($kind-ceq 'constructor-cpu'){'constructor'}elseif($kind-ceq 'constructor-growth'){'growth'}elseif($legacy){'load-edit'}else{'parse'}
 @{schema=1;protocol=1;kind=$kind;mode=$mode;route=$route;features=($features-join ',');source_commit=$head;source_sha256=$sources;collector_sha256=$collectors;recipe_path=$recipe;recipe_sha256=$recipeHash;lock_sha256=$lock;binary_sha256=(Get-FileHash $binary).Hash}|ConvertTo-Json -Depth 8|Set-Content (Join-Path $output ($kind+'-build.json'))
}
"Frozen owned payload six producers from$head"
