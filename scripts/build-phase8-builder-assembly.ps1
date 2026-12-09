#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$DiagnosticBaseline,
 [string]$CandidateCommit='',[ValidateSet('baseline','candidate')][string[]]$Variants=@('baseline','candidate'),
 [ValidateSet('cpu','native','native-control','builder-requests','parse-allocation','constructor-growth')][string[]]$Kinds=@('cpu','native','builder-requests','parse-allocation','constructor-growth'))
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-builder-assembly.ps1)
$lease=Enter-Phase8GrowthCopyCapture $repo
try{
 if(-not $IsWindows-or [IntPtr]::Size-ne 8-or @(git -C $repo status --porcelain -uno).Count){throw 'Build/drop build requires clean Windows64'}
 $out=Assert-Phase8BuilderAssemblyOutput $repo $Directory;$null=Get-Phase8StackFreshRecipe $repo $false
 $controller=(git -C $repo rev-parse HEAD).Trim();$lock=Join-Path $repo Cargo.lock
 if((Get-FileHash -LiteralPath $lock).Hash-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Build/drop lock differs'}
 foreach($variant in $Variants){foreach($kind in $Kinds){$null=Get-Phase8BuilderAssemblyRuntime $variant $kind $DiagnosticBaseline $CandidateCommit}}
 New-Item -ItemType Directory $out|Out-Null;$sourceRoot=Join-Path $out source-current;New-Item -ItemType Directory $sourceRoot|Out-Null
 $last=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lastOverlays=@()
 foreach($variant in $Variants){
  $dest=Join-Path $out $variant;New-Item -ItemType Directory $dest|Out-Null
  foreach($kind in $Kinds){
   foreach($old in $lastOverlays){Remove-Item -LiteralPath (Join-Path $sourceRoot $old) -Force};$lastOverlays=@()
   $commit=Get-Phase8BuilderAssemblyRuntime $variant $kind $DiagnosticBaseline $CandidateCommit
   $archive=Get-Phase8StackSourceArchive $repo $commit;$reader=[System.Formats.Tar.TarReader]::new([IO.MemoryStream]::new($archive,$false),$false)
   $pins=[ordered]@{};$next=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
   try{while($null-ne ($entry=$reader.GetNextEntry())){
    if($entry.EntryType-notin @([System.Formats.Tar.TarEntryType]::RegularFile,[System.Formats.Tar.TarEntryType]::V7RegularFile)){continue}
    $path=[IO.Path]::GetFullPath((Join-Path $sourceRoot $entry.Name));if(-not $path.StartsWith($sourceRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Build/drop source archive escaped'}
    New-Item -ItemType Directory (Split-Path $path -Parent) -Force|Out-Null;$buffer=[IO.MemoryStream]::new();if($null-ne $entry.DataStream){$entry.DataStream.CopyTo($buffer)};$bytes=$buffer.ToArray();$buffer.Dispose()
    [IO.File]::WriteAllBytes($path,$bytes);$pins[$entry.Name]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes));$null=$next.Add($entry.Name)
   }}finally{$reader.Dispose()}
   foreach($old in $last){if(-not $next.Contains($old)-and (Test-Path -LiteralPath (Join-Path $sourceRoot $old))){Remove-Item -LiteralPath (Join-Path $sourceRoot $old) -Force}};$last=$next
   Copy-Item -LiteralPath $lock -Destination (Join-Path $sourceRoot Cargo.lock) -Force
   $overlays=[ordered]@{};$lastOverlays=@(Get-Phase8BuilderAssemblyOverlays $kind)
   foreach($key in $lastOverlays){$bytes=Read-Phase8GitBytes $repo @('show',($controller+':'+$key)) 'Build/drop build overlay unavailable';[IO.File]::WriteAllBytes((Join-Path $sourceRoot $key),$bytes);$overlays[$key]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))}
   $features=@(Get-Phase8BuilderAssemblyFeatures $kind);$example=Get-Phase8BuilderAssemblyExample $kind;$symbol=$kind-cin @('native','native-control')
   $recipe=Get-Phase8StackFreshRecipe $sourceRoot $symbol
   $arguments=@('build','--release','--offline','--locked','--message-format=json-render-diagnostics','--manifest-path',(Join-Path $sourceRoot Cargo.toml),'--target-dir',(Join-Path $out rust-cache),'-p','mdedit-markdown','--example',$example,'--no-default-features')
   if($features.Count){$arguments+=@('--features',($features-join ','))}
   $arguments+=@('--target',$recipe.target,'--config',('build.rustc='+($recipe.compiler_executable.Replace('\','/')|ConvertTo-Json -Compress)))
   foreach($key in $recipe.settings.Keys){$arguments+=@('--config',('profile.release.'+$key.Replace('_','-')+'='+($recipe.settings[$key]|ConvertTo-Json -Compress)))}
   Push-Location $sourceRoot
   try{& $recipe.cargo_executable @arguments 1>(Join-Path $dest ($kind+'-cargo.jsonl')) 2>(Join-Path $dest ($kind+'-build.log'));if($LASTEXITCODE){throw "Build/drop build failed $variant/$kind"}}finally{Pop-Location}
   $executable=Get-Phase8BuilderAssemblyArtifact ([IO.File]::ReadAllLines((Join-Path $dest ($kind+'-cargo.jsonl')))) $kind @{cargo_arguments=$arguments;recipe=$recipe}
   $binary=Join-Path $dest ($kind+'.exe');Copy-Item -LiteralPath $executable -Destination $binary
   if($symbol){Copy-Item -LiteralPath (Join-Path (Split-Path $executable -Parent) ($example+'.pdb')) -Destination (Join-Path $dest ($kind+'.pdb'))}
   @{schema=2;recipe=$recipe;cargo_arguments=$arguments;variant=$variant;kind=$kind;controller_commit=$controller;runtime_commit=$commit;features=($features-join ',');debug=[int]$symbol;source_sha256=$pins;overlay_sha256=$overlays;lock_sha256=(Get-FileHash $lock).Hash;binary_sha256=(Get-FileHash $binary).Hash;pdb_sha256=$(if($symbol){(Get-FileHash (Join-Path $dest ($kind+'.pdb'))).Hash}else{''})}|ConvertTo-Json -Depth 8|Set-Content (Join-Path $dest ($kind+'-build.json'))
   "Built $variant/$kind at $commit"
  }
 }
}finally{$lease.Dispose()}
