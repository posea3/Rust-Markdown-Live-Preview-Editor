#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-editor-memory-replay.ps1)
$source=Join-Path $repo docs/performance/2026-12-03-first-refresh-edit/native-0-total-optimized
$before=@{};foreach($f in Get-ChildItem -LiteralPath $source -Force -File){$before[$f.Name]=(Get-FileHash -LiteralPath $f.FullName).Hash}
$r=Invoke-Phase8EditorCpuReplay -Directory $source -Repository $repo -VerifyExisting
if($r.verification.protocol-ne 6-or $r.verification.samples-ne 1-or $r.verification.resets-ne 1-or @($r.intervals|Where-Object stage -CEQ edit_total).Count-ne 1){throw 'Existing native CPU/frame/reset proof lost in replay'}
foreach($name in $before.Keys){if((Get-FileHash -LiteralPath (Join-Path $source $name)).Hash-cne $before[$name]){throw 'Original native archive bytes changed'}}
'PASS:original protocol6 CPU/present/reset proof replayed in owned copy;all original bytes preserved'
