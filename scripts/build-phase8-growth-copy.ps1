#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory,
 [string[]]$Kinds=@('parse-cpu','parse-allocation','constructor-cpu','constructor-growth','symbol-parse','symbol-constructor'),
 [ValidateSet('baseline','candidate')][string[]]$Variants=@('baseline','candidate'),[string]$CandidateCommit='')
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-growth-copy.ps1)
$lease=Enter-Phase8GrowthCopyCapture $repo
try{
if(-not $IsWindows-or [IntPtr]::Size-ne 8-or $env:RUSTFLAGS-or $env:CARGO_ENCODED_RUSTFLAGS-or @(git -C $repo status --porcelain -uno).Count){throw 'Stack CPU requires clean Windows64 normal flags'}
$out=Assert-Phase8GrowthCopyOutput $repo $Directory
$null=Get-Phase8StackFreshRecipe $repo $false
if(@($Kinds|Where-Object {$_-cnotin @('parse-cpu','parse-allocation','constructor-cpu','symbol-parse','symbol-constructor','constructor-growth')}).Count){throw 'Stack build kind differs'}
New-Item -ItemType Directory $out|Out-Null
$controller=(git -C $repo rev-parse HEAD).Trim();$lock=Join-Path $repo Cargo.lock
if((Get-FileHash $lock).Hash-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Stack build lock differs'}
$sourceRoot=Join-Path $out source-current;New-Item -ItemType Directory $sourceRoot|Out-Null
$last=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($variant in $Variants){
 $overlayPath=Join-Path $sourceRoot crates/mdedit-markdown/examples/stack_cpu_profile.rs
 if(Test-Path -LiteralPath $overlayPath){Remove-Item -LiteralPath $overlayPath -Force}
 $commit=Get-Phase8GrowthCopyRuntime $variant $CandidateCommit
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
  $features=if($kind-cin @('constructor-cpu','symbol-constructor')){@('constructor-profiling')}elseif($kind-ceq 'constructor-growth'){@('copy-diagnostics','cost-profiling')}elseif($kind-ceq 'parse-allocation'){@('payload-diagnostics','request-profiling')}else{@()}
  $example=if($symbol){'stack_cpu_profile'}else{'owned_payload_profile'}
  if($symbol){Copy-Item -LiteralPath (Join-Path $repo crates/mdedit-markdown/examples/stack_cpu_profile.rs) -Destination (Join-Path $sourceRoot crates/mdedit-markdown/examples/stack_cpu_profile.rs) -Force}
  $arguments=@('build','--release','--offline','--locked','--message-format=json-render-diagnostics','--manifest-path',(Join-Path $sourceRoot Cargo.toml),'--target-dir',(Join-Path $out rust-cache),'-p','mdedit-markdown','--example',$example,'--no-default-features')
  if($features.Count){$arguments+=@('--features',($features-join ','))}
  $recipe=Get-Phase8StackFreshRecipe $sourceRoot $symbol
  $arguments+=@('--target',$recipe.target,'--config',('build.rustc='+($recipe.compiler_executable.Replace('\','/')|ConvertTo-Json -Compress)))
  foreach($key in $recipe.settings.Keys){$value=$recipe.settings[$key]|ConvertTo-Json -Compress;$arguments+=@('--config',('profile.release.'+$key.Replace('_','-')+'='+$value))}
  Push-Location $sourceRoot
  try{& $recipe.cargo_executable @arguments 1>(Join-Path $dest ($kind+'-cargo.jsonl')) 2>(Join-Path $dest ($kind+'-build.log'));if($LASTEXITCODE){throw "Stack build failed $variant/$kind"}}finally{Pop-Location}
  $executable=Get-Phase8GrowthCopyArtifact ([IO.File]::ReadAllLines((Join-Path $dest ($kind+'-cargo.jsonl')))) $kind
  $binary=Join-Path $dest ($kind+'.exe');Copy-Item -LiteralPath $executable -Destination $binary
  $pdb=Join-Path (Split-Path $executable -Parent) ($example+'.pdb')
  if($symbol){Copy-Item -LiteralPath $pdb -Destination (Join-Path $dest ($kind+'.pdb'))}
  @{schema=2;recipe=$recipe;cargo_arguments=$arguments;variant=$variant;kind=$kind;controller_commit=$controller;runtime_commit=$commit;features=($features-join ',');debug=$(if($symbol){1}else{0});source_sha256=$pins;lock_sha256=(Get-FileHash $lock).Hash;binary_sha256=(Get-FileHash $binary).Hash;pdb_sha256=$(if($symbol){(Get-FileHash (Join-Path $dest ($kind+'.pdb'))).Hash}else{''});stack_overlay_sha256=$(if($symbol){(Get-FileHash (Join-Path $repo crates/mdedit-markdown/examples/stack_cpu_profile.rs)).Hash}else{''})}|ConvertTo-Json -Depth 8|Set-Content (Join-Path $dest ($kind+'-build.json'))
  "Built $variant/$kind"
 }
}
}finally{$lease.Dispose()}
