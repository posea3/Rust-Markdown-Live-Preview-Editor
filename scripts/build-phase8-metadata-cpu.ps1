#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$DiagnosticBaseline,
 [string]$CandidateCommit='',[ValidateSet('baseline','candidate')][string[]]$Variants=@('baseline','candidate'),
 [ValidateSet('cpu','metadata-cpu','metadata-requests','parse-allocation','constructor-growth')][string[]]$Kinds=@('cpu','metadata-cpu','metadata-requests','parse-allocation','constructor-growth'))
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-metadata-cpu.ps1)
$lease=Enter-Phase8GrowthCopyCapture $repo
try{
 if(-not$IsWindows-or [IntPtr]::Size-ne8-or @(git -C $repo status --porcelain -uno).Count){throw 'Metadata build requires clean Windows64'}
 $out=Assert-Phase8MetadataOutput $repo $Directory
 $controller=(git -C $repo rev-parse HEAD).Trim()
 Assert-Phase8MetadataController $repo $controller
 $null=Get-Phase8StackFreshRecipe $repo $false
 $lock=Join-Path $repo Cargo.lock
 if((Get-FileHash -LiteralPath $lock).Hash-cne'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Metadata build lock differs'}
 foreach($v in $Variants){foreach($kind in $Kinds){$null=Get-Phase8MetadataRuntime $v $kind $DiagnosticBaseline $CandidateCommit}}
 [IO.Directory]::CreateDirectory($out)|Out-Null
 $sourceRoot=Join-Path $out source-current;[IO.Directory]::CreateDirectory($sourceRoot)|Out-Null
 $last=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$manifests=@()
 foreach($v in $Variants){
  $dest=Join-Path $out $v;[IO.Directory]::CreateDirectory($dest)|Out-Null
  foreach($kind in $Kinds){
   $commit=Get-Phase8MetadataRuntime $v $kind $DiagnosticBaseline $CandidateCommit
   $bytes=Get-Phase8StackSourceArchive $repo $commit
   $pins=Expand-Phase8MetadataSource $bytes $sourceRoot
   $next=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
   foreach($key in $pins.Keys){$null=$next.Add($key)}
   foreach($key in $last){if(-not$next.Contains($key)){ $path=[IO.Path]::GetFullPath((Join-Path $sourceRoot $key));if(-not$path.StartsWith($sourceRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Metadata obsolete source escaped root'};Remove-Item -LiteralPath $path -Force }}
   $last=$next
   Copy-Item -LiteralPath $lock -Destination (Join-Path $sourceRoot Cargo.lock) -Force
   $recipe=Get-Phase8StackFreshRecipe $sourceRoot $false
   $arguments=@(Get-Phase8MetadataCargoArguments $recipe $kind (Join-Path $sourceRoot Cargo.toml) (Join-Path $out rust-cache))
   Push-Location $sourceRoot
   try{
    & $recipe.cargo_executable @arguments 1>(Join-Path $dest ($kind+'-cargo.jsonl')) 2>(Join-Path $dest ($kind+'-build.log'))
    if($LASTEXITCODE){throw ('Metadata build failed: '+$v+'/'+$kind)}
   }finally{Pop-Location}
   $record=[ordered]@{schema=2;recipe=$recipe;cargo_arguments=$arguments;variant=$v;kind=$kind;controller_commit=$controller;builder_sha256=(Get-FileHash -LiteralPath $PSCommandPath).Hash;runtime_commit=$commit;features=(@(Get-Phase8MetadataFeatures $kind)-join',');debug=0;source_sha256=$pins;overlay_sha256=@{};lock_sha256=(Get-FileHash -LiteralPath $lock).Hash;pdb_sha256=''}
   $executable=Get-Phase8MetadataArtifact ([IO.File]::ReadAllLines((Join-Path $dest ($kind+'-cargo.jsonl')))) $kind $record
   $binary=Join-Path $dest ($kind+'.exe');Copy-Item -LiteralPath $executable -Destination $binary
   $record.binary_sha256=(Get-FileHash -LiteralPath $binary).Hash
   $record|ConvertTo-Json -Depth 10|Set-Content -LiteralPath (Join-Path $dest ($kind+'-build.json'))
   $manifests+=@($record)
   "Built metadata $v/$kind at $commit"
  }
 }
 if($Variants.Count-eq2){Assert-Phase8MetadataBuildPair $manifests}
}finally{$lease.Dispose()}
