#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory,[ValidateSet('b263f6db7b7f84f200f526e9175b8f9a2e5a2ff3','990c6d87f217169762f51a061abe4400a8ee3942')][string]$ProductCommit)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-parser-storage-diagnostics.ps1)
. (Join-Path $PSScriptRoot phase8-parser-copy-kernels.ps1)
$head=(git -C $repo rev-parse HEAD).Trim();if(@(git -C $repo status --porcelain -uno).Count){throw 'Ordinary parser producer requires committed clean harness'}
$output=[IO.Path]::GetFullPath($Directory);$boundary=Join-Path $repo target/phase-08-parser-copy-text-costs
if(-not $output.StartsWith($boundary+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)-or (Test-Path -LiteralPath $output)){throw 'Ordinary parser build requires fresh owned directory'}
New-Item -ItemType Directory $output|Out-Null;$source=Join-Path $output source;New-Item -ItemType Directory $source|Out-Null
$paths=@(Get-Phase8EditCostSources $repo $ProductCommit)
$bytes=Read-Phase8GitBytes $repo (@('-c','core.autocrlf=false','-c','core.eol=lf','archive','--format=tar',$ProductCommit,'--')+$paths) 'Ordinary parser product source unavailable'
$stream=[IO.MemoryStream]::new($bytes,$false);$tar=[System.Formats.Tar.TarReader]::new($stream,$false)
try{while($null-ne ($entry=$tar.GetNextEntry())){
 if([IO.Path]::IsPathRooted($entry.Name)-or $entry.Name-match '(^|/)\.\.(/|$)'-or $entry.EntryType-in @([System.Formats.Tar.TarEntryType]::SymbolicLink,[System.Formats.Tar.TarEntryType]::HardLink)){throw 'Ordinary parser source path/link differs'}
 if($null-ne $entry.DataStream){$path=Join-Path $source $entry.Name;New-Item -ItemType Directory (Split-Path $path -Parent) -Force|Out-Null;$dest=[IO.File]::Create($path);try{$entry.DataStream.CopyTo($dest)}finally{$dest.Dispose()}}
}}finally{$tar.Dispose();$stream.Dispose()}
$pins=Get-Phase8EditCostSourcePins $repo $ProductCommit;$harness=[ordered]@{}
foreach($file in 'crates/mdedit-markdown/examples/parser_cpu_profile.rs','scripts/build-phase8-parser-copy-ordinary.ps1','scripts/phase8-parser-copy-ordinary.ps1','scripts/phase8-parser-copy-kernels.ps1','scripts/profile-phase8-parser-copy-kernels.ps1'){
 $data=Read-Phase8GitBytes $repo @('show',($head+':'+$file)) 'Ordinary parser harness unavailable';$harness[$file]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data))
 if($file-ceq 'crates/mdedit-markdown/examples/parser_cpu_profile.rs'){[IO.File]::WriteAllBytes((Join-Path $source $file),$data)}
}
Copy-Item -LiteralPath (Join-Path $repo Cargo.lock) -Destination (Join-Path $source Cargo.lock)
Copy-Item -LiteralPath (Join-Path $repo Cargo.lock) -Destination (Join-Path $output Cargo.lock.snapshot)
$oldLocation=Get-Location
try{Set-Location $source; & cargo build --manifest-path (Join-Path $source Cargo.toml) -p mdedit-markdown --example parser_cpu_profile --no-default-features --release --target-dir (Join-Path $boundary ordinary-cargo) --offline --locked --message-format=json 1> (Join-Path $output cpu-cargo.jsonl) 2> (Join-Path $output cpu-build.log);if($LASTEXITCODE){throw 'Ordinary parser build failed'}}finally{Set-Location $oldLocation}
$artifact=Get-Phase8ParserCopyOrdinaryArtifact ([IO.File]::ReadAllLines((Join-Path $output cpu-cargo.jsonl)));$binary=Join-Path $output cpu.exe;Copy-Item -LiteralPath $artifact -Destination $binary
$recipe='scripts/build-phase8-parser-copy-ordinary.ps1'
$build=@{schema=1;kernel_kind='ordinary-parse';mode='cpu';features='';source_commit=$ProductCommit;source_sha256=$pins;harness_commit=$head;harness_sha256=$harness;recipe_path=$recipe;recipe_sha256=$harness[$recipe];lock_sha256=(Get-FileHash (Join-Path $output Cargo.lock.snapshot)).Hash;binary_sha256=(Get-FileHash $binary).Hash}
Assert-Phase8ParserCopyOrdinaryBuild $build $repo
$build|ConvertTo-Json -Depth 8|Set-Content (Join-Path $output cpu-build.json)
@{schema=1;product_commit=$ProductCommit;harness_commit=$head;rustc=(& rustc --version);os=[Environment]::OSVersion.VersionString;logical_processors=[Environment]::ProcessorCount}|ConvertTo-Json|Set-Content (Join-Path $output environment.json)
if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count){throw 'Ordinary parser harness changed during build'}
"Frozen ordinary parser product$ProductCommit /harness$head"
