#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory,
 [string[]]$Kinds=@('parse-cpu','parse-allocation','constructor-cpu','symbol-parse','symbol-constructor'))
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-stack-cpu.ps1)
if(-not $IsWindows-or [IntPtr]::Size-ne 8-or $env:RUSTFLAGS-or $env:CARGO_ENCODED_RUSTFLAGS-or @(git -C $repo status --porcelain -uno).Count){throw 'Stack CPU requires clean Windows64 normal flags'}
$own=Join-Path $repo target/phase-08-stack-cpu-costs;$out=[IO.Path]::GetFullPath($Directory)
if(-not $out.StartsWith($own+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)-or (Test-Path $out)){throw 'Stack build needs fresh owned output'}
if(@($Kinds|Where-Object {$_-cnotin @('parse-cpu','parse-allocation','constructor-cpu','symbol-parse','symbol-constructor')}).Count){throw 'Stack build kind differs'}
New-Item -ItemType Directory $out|Out-Null
$controller=(git -C $repo rev-parse HEAD).Trim();$lock=Join-Path $repo Cargo.lock
if((Get-FileHash $lock).Hash-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Stack build lock differs'}
$sourceRoot=Join-Path $out source-current;New-Item -ItemType Directory $sourceRoot|Out-Null
$last=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($variant in 'pre42','pr42'){
 $overlayPath=Join-Path $sourceRoot crates/mdedit-markdown/examples/stack_cpu_profile.rs
 if(Test-Path -LiteralPath $overlayPath){Remove-Item -LiteralPath $overlayPath -Force}
 $commit=if($variant-ceq 'pre42'){'f0d77895f7180d4babab8b58004e70ea565a90c8'}else{'5fc1d2781f4ec4de957caa97497dd0b3caba33d8'}
 $archive=Get-Phase8StackSourceArchive $repo $commit
 $reader=[System.Formats.Tar.TarReader]::new([IO.MemoryStream]::new($archive,$false),$false);$pins=[ordered]@{};$next=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 try{while($null-ne ($entry=$reader.GetNextEntry())){
  if($entry.EntryType-notin @([System.Formats.Tar.TarEntryType]::RegularFile,[System.Formats.Tar.TarEntryType]::V7RegularFile)){continue}
  $path=[IO.Path]::GetFullPath((Join-Path $sourceRoot $entry.Name));if(-not $path.StartsWith($sourceRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Source archive escaped'}
  New-Item -ItemType Directory (Split-Path $path -Parent) -Force|Out-Null;$buffer=[IO.MemoryStream]::new();if($null-ne $entry.DataStream){$entry.DataStream.CopyTo($buffer)};$bytes=$buffer.ToArray();$buffer.Dispose()
  [IO.File]::WriteAllBytes($path,$bytes);$pins[$entry.Name]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes));$null=$next.Add($entry.Name)
 }}finally{$reader.Dispose()}
 foreach($old in $last){if(-not $next.Contains($old)){Remove-Item -LiteralPath (Join-Path $sourceRoot $old) -Force}}
 $last=$next;Copy-Item -LiteralPath $lock -Destination (Join-Path $sourceRoot Cargo.lock) -Force
 $dest=Join-Path $out $variant;New-Item -ItemType Directory $dest|Out-Null
 $pins|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dest source.json)
 foreach($kind in $Kinds){
  $symbol=$kind.StartsWith('symbol-',[StringComparison]::Ordinal)
  $features=if($kind-cin @('constructor-cpu','symbol-constructor')){@('constructor-profiling')}elseif($kind-ceq 'parse-allocation'){@('payload-diagnostics','request-profiling')}else{@()}
  $example=if($symbol){'stack_cpu_profile'}else{'owned_payload_profile'}
  if($symbol){Copy-Item -LiteralPath (Join-Path $repo crates/mdedit-markdown/examples/stack_cpu_profile.rs) -Destination (Join-Path $sourceRoot crates/mdedit-markdown/examples/stack_cpu_profile.rs) -Force}
  $arguments=@('build','--release','--offline','--locked','--message-format=json-render-diagnostics','--manifest-path',(Join-Path $sourceRoot Cargo.toml),'--target-dir',(Join-Path $out rust-cache),'-p','mdedit-markdown','--example',$example,'--no-default-features')
  if($features.Count){$arguments+=@('--features',($features-join ','))}
  $oldDebug=$env:CARGO_PROFILE_RELEASE_DEBUG;$env:CARGO_PROFILE_RELEASE_DEBUG=if($symbol){'1'}else{'0'}
  try{& cargo @arguments 1>(Join-Path $dest ($kind+'-cargo.jsonl')) 2>(Join-Path $dest ($kind+'-build.log'));if($LASTEXITCODE){throw "Stack build failed $variant/$kind"}}finally{$env:CARGO_PROFILE_RELEASE_DEBUG=$oldDebug}
  $rows=@([IO.File]::ReadAllLines((Join-Path $dest ($kind+'-cargo.jsonl')))|ForEach-Object {$_|ConvertFrom-Json})
  $artifact=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq $example})
  if($artifact.Count-ne 1-or $rows[-1].reason-cne 'build-finished'-or -not $rows[-1].success-or $artifact[0].profile.opt_level-cne '3'-or $artifact[0].profile.test-or $artifact[0].profile.debug_assertions-or [int]$artifact[0].profile.debuginfo-ne [int]$symbol){throw 'Stack Cargo artifact membership/profile differs'}
  $binary=Join-Path $dest ($kind+'.exe');Copy-Item -LiteralPath $artifact[0].executable -Destination $binary
  $pdb=Join-Path (Split-Path $artifact[0].executable -Parent) ($example+'.pdb')
  if($symbol){Copy-Item -LiteralPath $pdb -Destination (Join-Path $dest ($kind+'.pdb'))}
  @{schema=1;variant=$variant;kind=$kind;controller_commit=$controller;runtime_commit=$commit;features=($features-join ',');debug=$(if($symbol){1}else{0});source_sha256=$pins;lock_sha256=(Get-FileHash $lock).Hash;binary_sha256=(Get-FileHash $binary).Hash;pdb_sha256=$(if($symbol){(Get-FileHash (Join-Path $dest ($kind+'.pdb'))).Hash}else{''});stack_overlay_sha256=$(if($symbol){(Get-FileHash (Join-Path $repo crates/mdedit-markdown/examples/stack_cpu_profile.rs)).Hash}else{''})}|ConvertTo-Json -Depth 6|Set-Content (Join-Path $dest ($kind+'-build.json'))
  "Built $variant/$kind"
 }
}
