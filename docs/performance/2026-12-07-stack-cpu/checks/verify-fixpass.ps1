$ErrorActionPreference='Stop';$repo=(Get-Location).ProviderPath;$own=Join-Path $repo target/phase-08-stack-cpu-costs
function Run-Cargo([string]$Name,[string[]]$ArgumentList){& cargo @ArgumentList *> (Join-Path $own ($Name+'.log'));if($LASTEXITCODE){throw "$Name failed"};"PASS: $Name"}
Run-Cargo fixpass-workspace-test @('test','--offline','--locked','--workspace','--all-targets')
Run-Cargo fixpass-markdown-test @('test','--offline','--locked','-p','mdedit-markdown','--all-targets','--all-features')
Run-Cargo fixpass-vendor-test @('test','--offline','--locked','--manifest-path','vendor/pulldown-cmark/Cargo.toml','--no-default-features','--features','mdedit-copy-profiling,mdedit-allocation-profiling,mdedit-storage-profiling','--lib')
Run-Cargo fixpass-workspace-clippy @('clippy','--offline','--locked','--workspace','--all-targets','--','-D','warnings')
Run-Cargo fixpass-markdown-clippy @('clippy','--offline','--locked','-p','mdedit-markdown','--all-targets','--all-features','--','-D','warnings')
& {foreach($name in 'phase8-stack-cpu','phase8-stack-pdb','phase8-stack-build','phase8-stack-candidate','phase8-stack-acceptance','phase8-stack-allocation','phase8-stack-native','phase8-stack-table','phase8-stack-verdict','phase8-stack-audit','phase8-stack-lifecycle','phase8-stack-output','phase8-stack-tools','phase8-stack-recipe','phase8-owned-payload-shutdown','phase8-diagnostic-case','phase8-diagnostic-scratch'){& (Join-Path $repo ('scripts/tests/'+$name+'.ps1'))}} *> (Join-Path $own fixpass-models.log)
'PASS: all160 Windows new/affected/shutdown models'
& {foreach($name in '2026-12-04-edit-source-cpu','2026-12-04-grapheme-reveal-cpu','2026-12-04-group-parse-scan-cpu','2026-12-06-parser-storage-cpu','2026-12-06-parser-copy-text-cpu','2026-12-06-owned-payload'){& (Join-Path $repo ('docs/performance/'+$name+'/audit-evidence.ps1'))}} *> (Join-Path $own fixpass-historical.log)
'PASS: six historical canonical audits'
& ./docs/performance/2026-12-07-stack-cpu/audit-evidence.ps1 *> (Join-Path $own fixpass-canonical-before-repin.log)
'PASS: native CPU canonical evidence audit'
& cargo fmt --all -- --check;if($LASTEXITCODE){throw 'Format failed'}
git diff --check;if($LASTEXITCODE){throw 'Diff check failed'}
if(@(git diff 057ca429330ead690cbc0bb4fd21f1faafda8a62 -- crates/*/src vendor).Count){throw 'Normal runtime differs from PR42'}
if((Get-FileHash Cargo.lock).Hash-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Root lock changed'}
Add-Content (Join-Path $own progress.md) 'Final single-fix-pass verification: restored runtime full workspace/all-featureMarkdown/vendor69 tests, normal/all-featureClippy,160Windows new/affected/shutdown models, six historical canonical audits and new native canonical GREEN. Normal runtime diff against057 empty; root lockA05 preserved.'
'Completed final pre-review verification'
