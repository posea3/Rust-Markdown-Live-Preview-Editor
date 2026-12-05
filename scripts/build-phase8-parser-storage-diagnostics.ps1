#Requires -Version 7.3
param([string]$Directory='target/phase-08-parser-storage-costs/frozen-diagnostics')
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-edit-costs-provenance.ps1)
if(@(git -C $repo status --porcelain -uno).Count-or $env:RUSTFLAGS-or $env:CARGO_ENCODED_RUSTFLAGS){throw 'Parser storage diagnostics require clean committed sources/normal recipe'}
$output=[IO.Path]::GetFullPath((Join-Path $repo $Directory))
if(Test-Path -LiteralPath $output){throw 'Parser storage diagnostic build requires fresh output'}
New-Item -ItemType Directory $output|Out-Null
$head=(git -C $repo rev-parse HEAD).Trim();$lock=(Get-FileHash (Join-Path $repo Cargo.lock)).Hash
$sources=Get-Phase8EditCostSourcePins $repo $head
$recipe='scripts/build-phase8-parser-storage-diagnostics.ps1'
$recipeBytes=Read-Phase8GitBytes $repo @('show',($head+':'+$recipe)) 'Parser storage diagnostic recipe not committed'
$recipeHash=@(Get-Phase8IdentityHashes $recipeBytes)[0]
Assert-Phase8Identity $recipeHash ([IO.File]::ReadAllBytes($PSCommandPath)) 'Parser storage diagnostic recipe differs'
Copy-Item -LiteralPath (Join-Path $repo Cargo.lock) -Destination (Join-Path $output Cargo.lock.snapshot)
@{schema=1;source_commit=$head;source_sha256=$sources;recipe_path=$recipe;recipe_sha256=$recipeHash;lock_sha256=$lock;rustc=(& rustc -Vv)-join "`n";os=[Environment]::OSVersion.VersionString;cpu=(Get-ItemPropertyValue -LiteralPath 'HKLM:/HARDWARE/DESCRIPTION/System/CentralProcessor/0' -Name ProcessorNameString);logical_processors=[Environment]::ProcessorCount;created_utc=[DateTimeOffset]::UtcNow.ToString('o')}|ConvertTo-Json -Depth 8|Set-Content (Join-Path $output environment.json)
foreach($mode in 'normal','detail'){
 $arguments=@('build','--manifest-path',(Join-Path $repo Cargo.toml),'--offline','--locked','--release','--message-format=json-render-diagnostics','-p','mdedit-ime-lab','--example','phase8_profile')
 if($mode-ceq 'detail'){$arguments+=@('--features','parse-allocation-profiling')}
 Push-Location -LiteralPath $repo
 try{
  & cargo @arguments 1>(Join-Path $output ($mode+'-cargo.jsonl')) 2>(Join-Path $output ($mode+'-build.log'))
  if($LASTEXITCODE-ne 0){throw "Parser storage diagnostic $mode build failed"}
 }finally{Pop-Location}
 $rows=@([IO.File]::ReadAllLines((Join-Path $output ($mode+'-cargo.jsonl')))|ForEach-Object {$_|ConvertFrom-Json})
 $done=@($rows|Where-Object reason -CEQ build-finished)
 if($done.Count-ne 1-or $rows[-1].reason-cne 'build-finished'-or $done[0].success-isnot [bool]-or -not $done[0].success){throw 'Parser storage diagnostic Cargo completion differs'}
 $artifacts=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'phase8_profile'-and 'example'-cin $_.target.kind-and $_.executable})
 if($artifacts.Count-ne 1){throw 'Parser storage diagnostic example artifact differs'}
 $expected=@{ 'phase8_profile'=@();mdedit_core=@();mdedit_markdown=@();pulldown_cmark=@() }
 if($mode-ceq 'detail'){$expected.phase8_profile=@('allocation-profiling','parse-allocation-profiling');$expected.mdedit_markdown=@('parse-allocation-profiling');$expected.pulldown_cmark=@('mdedit-allocation-profiling')}
 foreach($name in $expected.Keys){
  $matches=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq $name})
  if($matches.Count-ne 1-or $matches[0].profile.opt_level-cne '3'-or $matches[0].profile.test-isnot [bool]-or $matches[0].profile.test-or $matches[0].profile.debug_assertions-isnot [bool]-or $matches[0].profile.debug_assertions-or (@($matches[0].features|Sort-Object)-join ',')-cne (@($expected[$name]|Sort-Object)-join ',')){throw "Parser storage diagnostic dependency recipe/features differ: $name"}
 }
 $binary=Join-Path $output ($mode+'.exe');Copy-Item -LiteralPath $artifacts[0].executable -Destination $binary
 if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count-or (Get-FileHash (Join-Path $repo Cargo.lock)).Hash-cne $lock){throw 'Parser storage diagnostic sources changed during build'}
 @{schema=1;mode=$mode;source_commit=$head;source_sha256=$sources;recipe_path=$recipe;recipe_sha256=$recipeHash;lock_sha256=$lock;binary_sha256=(Get-FileHash $binary).Hash;features=(@($expected.phase8_profile|Sort-Object)-join ',')}|ConvertTo-Json -Depth 8|Set-Content (Join-Path $output ($mode+'-build.json'))
}
"Frozen normal/detail parser-storage diagnostics from $head"
