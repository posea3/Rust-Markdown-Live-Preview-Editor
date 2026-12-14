#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-editor-memory-run.ps1)
if(-not (Get-Command Read-Phase8EditorMemoryRun).Parameters.ContainsKey('SourceCertificates')){throw 'Immutable Git certificate reuse is missing'}
$source=Join-Path $repo target/phase-08-noalloc-editor/diagnosis-editor-retry1/diagnosis-editor-01-baseline-mixed-1mb-edit-total
if(-not(Test-Path $source)){$source=Join-Path $repo docs/performance/2026-12-13-noalloc-editor/diagnosis-editor-retry1/diagnosis-editor-01-baseline-mixed-1mb-edit-total}
$before=@{};foreach($f in Get-ChildItem -LiteralPath $source -File -Force){$before[$f.Name]=(Get-FileHash -LiteralPath $f.FullName).Hash}
$sources=@{};$tools=@{};$a=Read-Phase8EditorMemoryRun -Directory $source -Repository $repo -SourceCertificates $sources -OriginalTools $tools
$n=$tools.Count;if($sources.Count-ne 1-or $n-ne @(Get-Phase8EditorMemoryTools).Count){throw 'Original Git certificate coverage differs'}
$b=Read-Phase8EditorMemoryRun -Directory $source -Repository $repo -SourceCertificates $sources -OriginalTools $tools
if($sources.Count-ne 1-or $tools.Count-ne $n-or ($a|ConvertTo-Json -Depth 12 -Compress)-cne ($b|ConvertTo-Json -Depth 12 -Compress)){throw 'Certificate reuse changed decoded measurement'}
foreach($f in Get-ChildItem -LiteralPath $source -File -Force){if($before[$f.Name]-cne (Get-FileHash -LiteralPath $f.FullName).Hash){throw 'Certificate replay modified original files'}}
'PASS:immutable Git certificate reuse preserves all decoded values and original files'
