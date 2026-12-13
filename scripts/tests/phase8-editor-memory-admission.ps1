#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-editor-memory-run.ps1)
$source=Join-Path $repo docs/performance/2026-12-03-first-refresh-edit/native-0-total-optimized
$bad=$false
try{$null=Read-Phase8EditorMemoryRun -Directory $source -Repository $repo}catch{$bad=$_.Exception.Message-ceq 'Editor memory capture version/identity differs'}
if(-not $bad){throw 'Historical CPU-only capture acquired invented memory proof'}
'PASS:historical CPU-only capture cannot inherit the new memory certificate'
