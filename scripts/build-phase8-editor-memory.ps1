#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$DiagnosticBaseline,[string]$CandidateCommit='',
 [ValidateSet('baseline','candidate')][string[]]$Variants=@('baseline','candidate'))
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-editor-memory-build.ps1)
$lease=Enter-Phase8GrowthCopyCapture $repo
try{
 if(-not $IsWindows-or [IntPtr]::Size-ne 8-or @(git -C $repo status --porcelain -uno).Count){throw 'Editor memory build requires clean Windows64'}
 $out=Assert-Phase8NoallocOutput $repo $Directory;$null=Get-Phase8StackFreshRecipe $repo $false
 $controller=(git -C $repo rev-parse HEAD).Trim();$lock=Join-Path $repo Cargo.lock
 if((Get-FileHash -LiteralPath $lock).Hash-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Editor memory lock differs'}
 foreach($variant in $Variants){$null=Get-Phase8NoallocRuntime $variant native-editor $DiagnosticBaseline $CandidateCommit}
 New-Item -ItemType Directory $out|Out-Null;$sourceRoot=Join-Path $out source-current;New-Item -ItemType Directory $sourceRoot|Out-Null
 $last=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($variant in $Variants){
  $dest=Join-Path $out $variant;New-Item -ItemType Directory $dest|Out-Null
  $commit=Get-Phase8NoallocRuntime $variant native-editor $DiagnosticBaseline $CandidateCommit
  $archive=Get-Phase8StackSourceArchive $repo $commit;$reader=[System.Formats.Tar.TarReader]::new([IO.MemoryStream]::new($archive,$false),$false)
  $pins=[ordered]@{};$next=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  try{while($null-ne ($entry=$reader.GetNextEntry())){
   if($entry.EntryType-notin @([System.Formats.Tar.TarEntryType]::RegularFile,[System.Formats.Tar.TarEntryType]::V7RegularFile)){continue}
   $path=[IO.Path]::GetFullPath((Join-Path $sourceRoot $entry.Name))
   if(-not $path.StartsWith($sourceRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Editor native source archive escaped'}
   New-Item -ItemType Directory (Split-Path $path -Parent) -Force|Out-Null
   $buffer=[IO.MemoryStream]::new();if($null-ne $entry.DataStream){$entry.DataStream.CopyTo($buffer)};$bytes=$buffer.ToArray();$buffer.Dispose()
   [IO.File]::WriteAllBytes($path,$bytes);$pins[$entry.Name]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes));$null=$next.Add($entry.Name)
  }}finally{$reader.Dispose()}
  foreach($old in $last){if(-not $next.Contains($old)-and (Test-Path -LiteralPath (Join-Path $sourceRoot $old))){Remove-Item -LiteralPath (Join-Path $sourceRoot $old) -Force}};$last=$next
  Copy-Item -LiteralPath $lock -Destination (Join-Path $sourceRoot Cargo.lock) -Force
  $recipe=Get-Phase8StackFreshRecipe $sourceRoot $false
  $arguments=@(Get-Phase8EditorMemoryCargoArguments $recipe (Join-Path $sourceRoot Cargo.toml) (Join-Path $out rust-cache))
  Push-Location $sourceRoot
  try{& $recipe.cargo_executable @arguments 1>(Join-Path $dest native-editor-cargo.jsonl) 2>(Join-Path $dest native-editor-build.log);if($LASTEXITCODE){throw "Editor native build failed:$variant"}}finally{Pop-Location}
  $executable=Get-Phase8EditorMemoryArtifact ([IO.File]::ReadAllLines((Join-Path $dest native-editor-cargo.jsonl))) @{schema=2;debug=0;recipe=$recipe;cargo_arguments=$arguments}
  $binary=Join-Path $dest native-editor.exe;Copy-Item -LiteralPath $executable -Destination $binary
  @{schema=2;recipe=$recipe;cargo_arguments=$arguments;variant=$variant;kind='native-editor';controller_commit=$controller;runtime_commit=$commit;source_commit=$commit;features='native-host-profiling';debug=0;source_sha256=$pins;overlay_sha256=@{};lock_sha256=(Get-FileHash -LiteralPath $lock).Hash;binary_sha256=(Get-FileHash -LiteralPath $binary).Hash}|ConvertTo-Json -Depth 8|Set-Content (Join-Path $dest native-editor-build.json)
  if((git -C $repo rev-parse HEAD).Trim()-cne $controller-or @(git -C $repo status --porcelain -uno).Count){throw 'Editor native source changed during build'}
  "Built $variant/native-editor at $commit"
 }
}finally{$lease.Dispose()}
