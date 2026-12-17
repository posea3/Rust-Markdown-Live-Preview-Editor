#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-noalloc-evidence.ps1)
$source=Join-Path $repo target/phase-08-noalloc-editor/diagnosis-editor/diagnosis-editor-01-baseline-mixed-1mb-edit-total
if(-not(Test-Path $source)){$source=Join-Path $repo docs/performance/2026-12-13-noalloc-editor/diagnosis-editor/diagnosis-editor-01-baseline-mixed-1mb-edit-total}
Assert-Phase8NoallocFailedEditor $source $repo 'Editor memory failed attempt retained: '
'PASS:original pre-handshake failure,exact error,closed runner lifetime and absent memory proof'
$c=Get-Content -LiteralPath (Join-Path $source capture.json) -Raw|ConvertFrom-Json -AsHashtable
$p=Get-Content -LiteralPath (Join-Path $source process.json) -Raw|ConvertFrom-Json -AsHashtable
$r=Get-Content -LiteralPath (Join-Path $source runner.json) -Raw|ConvertFrom-Json -AsHashtable
Assert-Phase8NoallocFailedEditorIdentity $c $p $r 'Editor memory failed attempt retained: ';$cases=1
foreach($fault in 'mode','policy','kind','run','source','variant','fixture','action','role','samples','warmups','features','first-refresh','dirty','formal','controller','error','pid','process-run','process-status','exit-code','done','deadline','shutdown','memory-guard','elapsed','peak','runner-run','runner-creation','runner-exit','stdout','stderr','stream-type'){
 $cc=$c.Clone();$pp=$p.Clone();$rr=$r.Clone();$e='Editor memory failed attempt retained: '
 switch($fault){mode{$cc.mode='cpu'}policy{$cc.policy='baseline'}kind{$cc.kind='cpu'}run{$cc.run_id=''}source{$cc.source_commit='a'*40}variant{$cc.variant='candidate'}fixture{$cc.fixture='mixed-10kb'}action{$cc.action='selection'}role{$cc.role='stages'}samples{$cc.samples=2}warmups{$cc.warmups=1}features{$cc.features='allocation-profiling'}'first-refresh'{$cc.first_refresh='baseline'}dirty{$cc.source_dirty=$true}formal{$cc.formal='true'}controller{$cc.controller_commit='a'*40}error{$e='Editor memory failed attempt retained:'}pid{$rr.pid=0}'process-run'{$pp.run_id='b'*32}'process-status'{$pp.status='completed'}'exit-code'{$pp.exit_code=0}done{$pp.done=$true}deadline{$pp.timeout_seconds=180}shutdown{$pp.shutdown_grace_seconds=6}'memory-guard'{$pp.max_working_set_bytes=1500000001}elapsed{$pp.elapsed_ms=90000}peak{$pp.observed_peak_working_set_bytes=1500000001}'runner-run'{$rr.run_id='b'*32}'runner-creation'{$rr.process_creation_100ns='0'}'runner-exit'{$rr.process_exit_100ns=$rr.process_creation_100ns}stdout{$rr.stdout_complete=$false}stderr{$rr.stderr_complete=$false}'stream-type'{$rr.stdout_complete='true'}}
 $bad=$false;try{Assert-Phase8NoallocFailedEditorIdentity $cc $pp $rr $e}catch{$bad=$true};if(-not $bad){throw "Accepted original failure $fault"};$cases++
}
"PASS:$cases frozen native failure identity/work/guard/closed-stream models"
