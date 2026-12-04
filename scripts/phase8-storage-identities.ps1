function Get-Phase8StorageToolFiles {
 @('scripts/extract-phase8-builder-parents.ps1','scripts/extract-phase8-builder-pipeline.ps1','scripts/extract-phase8-ownership.ps1','scripts/extract-phase8-builder.ps1','scripts/extract-phase8-storage.ps1','scripts/extract-phase8-storage-pipeline.ps1','scripts/phase8-csv-records.ps1','scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1','scripts/phase8-evidence-identities.ps1','scripts/phase8-storage-identities.ps1','scripts/phase8-storage-models.ps1','scripts/tests/phase8-storage-extraction.ps1','scripts/tests/phase8-storage-eol.ps1','scripts/tests/phase8-storage-pipeline.ps1','scripts/tests/phase8-storage-models.ps1','scripts/tests/phase8-storage-audit.ps1','docs/performance/2026-11-30-canonical-metadata/audit-evidence.ps1')
}
. (Join-Path $PSScriptRoot 'phase8-evidence-identities.ps1')
function Test-Phase8StorageIdentities([string]$Directory,[string]$Repository,$Environment){
 $sourceFiles=@(
  'Cargo.lock','examples/ime-lab/examples/phase8_profile.rs',
  'crates/mdedit-markdown/examples/support/phase8_fixture.rs','scripts/profile-phase8.ps1',
  'scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1','scripts/extract-phase8-ownership.ps1',
  'scripts/phase8-csv-records.ps1','crates/mdedit-core/src/document.rs',
  'vendor/pulldown-cmark/src/firstpass.rs','vendor/pulldown-cmark/src/tree.rs',
  'vendor/pulldown-cmark/src/parse.rs','vendor/pulldown-cmark/src/mdedit_allocations.rs',
  'crates/mdedit-markdown/src/pulldown/allocation.rs','crates/mdedit-markdown/src/pulldown.rs','crates/mdedit-markdown/src/pulldown/ownership.rs','crates/mdedit-markdown/src/syntax.rs','crates/mdedit-markdown/src/pulldown/builder.rs','scripts/extract-phase8-builder.ps1'
 )
 $tools=@(Get-Phase8StorageToolFiles)
 $sourceFiles+=@('crates/mdedit-markdown/src/pulldown/storage.rs','scripts/extract-phase8-storage.ps1','scripts/extract-phase8-storage-pipeline.ps1','scripts/extract-phase8-builder-parents.ps1','scripts/extract-phase8-builder-pipeline.ps1')
 $sourceCount=0;$toolCount=0
 if(@($Environment.variants.Keys).Count-ne 2-or (Compare-Object @($Environment.variants.Keys|Sort-Object) @('after','before'))){throw 'Captured source identity differs: variant inventory'}
 foreach($variant in @('before','after')){
  $files=@($sourceFiles);if($variant-eq 'after'){$files+=@('crates/mdedit-markdown/src/syntax/metadata_storage.rs')}
  $identity=$Environment.variants[$variant];$revision=[string]$identity.source_commit
  if($revision-cnotmatch '^[a-f0-9]{40}$'){throw 'Captured source identity differs: revision'}
  $null=Read-Phase8GitBytes $Repository @('cat-file','-e',($revision+'^{commit}')) ("Historical source commit unavailable: $revision; fetch full history (CI fetch-depth:0)")
  if(@($identity.source_sha256.Keys).Count-ne $files.Count-or (Compare-Object @($identity.source_sha256.Keys|Sort-Object) @($files|Sort-Object))){throw 'Captured source identity differs: file inventory'}
  foreach($file in $files){
   # Root lock is intentionally untracked; its exact snapshot is committed
   # at both measured revisions. No package version may silently change.
   $blob=if($file-eq 'Cargo.lock'){'docs/performance/2026-11-30-canonical-metadata/Cargo.lock.snapshot'}else{$file}
   $bytes=Read-Phase8GitBytes $Repository @('cat-file','blob',($revision+':'+$blob)) ("Historical source blob unavailable: $revision/$blob")
   Assert-Phase8Identity $identity.source_sha256[$file] $bytes ("Captured source identity differs: $variant/$file")
   $sourceCount++
  }
 }
 $validation=Get-Content (Join-Path $Directory 'validation.json') -Raw|ConvertFrom-Json -AsHashtable
 if(@($validation.tool_sha256.Keys).Count-ne $tools.Count-or (Compare-Object @($validation.tool_sha256.Keys|Sort-Object) @($tools|Sort-Object))){throw 'Validation tool identity differs: file inventory'}
 foreach($file in $tools){
  $path=Join-Path $Repository $file
  if(-not (Test-Path -LiteralPath $path -PathType Leaf)){throw ("Validation tool identity differs: missing $file")}
  Assert-Phase8Identity $validation.tool_sha256[$file] ([IO.File]::ReadAllBytes($path)) ("Validation tool identity differs: $file")
  $toolCount++
 }
 [pscustomobject]@{sources=$sourceCount;tools=$toolCount}
}
