#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-noalloc-comparison.ps1)
function Model {
 $s=@(Get-Phase8NoallocSchedule editor-total);$r=@{}
 foreach($x in $s){$v=if($x.variant-ceq 'baseline'){100000000D}else{90000000D};$r[$x.directory]=[pscustomobject]@{fixture=$x.fixture;route=$x.route;role=$x.role;variant=$x.variant;iterations=$x.iterations;warmups=$x.warmups;source_digest='123';ui_cpu_ns=$v;process_ns=$v;work_wall_ns=$v;startup_ui_cpu_ns=$v;startup_process_ns=$v;startup_wall_ns=$v;lifetime_ui_cpu_ns=$v;lifetime_process_ns=$v;collector_elapsed_ns=$v;observed_peak_working_set_bytes=$v;sample_end_working_set_bytes=$v;sample_end_private_bytes=$v;startup_end_working_set_bytes=$v;startup_end_private_bytes=$v;memory=@();cpu=[pscustomobject]@{verification=[pscustomobject]@{viewport='960|680|4607182418800017408';display_digest='456';display_context_digest='789'};intervals=@()}}};@{schedule=$s;results=$r}
}
$m=Model;$v=Get-Phase8NoallocEditorComparison editor-total $m.schedule $m.results
if(-not $v.accepted-or $v.gates.Count-ne 72){throw 'Editor memory/CPU favorable gate differs'};$cases=1
foreach($fault in 'missing','extra','order','role','action','iterations','source','present','negative','ui-over','process-over','lifetime-over','memory-over','peak-over'){
 $m=Model;$s=$m.schedule[1];$x=$m.results[$s.directory]
 switch($fault){missing{$m.results.Remove($s.directory)}extra{$m.results.extra=$x}order{$s.sequence=3}role{$x.role='stages'}action{$x.route='selection'}iterations{$x.iterations=2}source{$x.source_digest='124'}present{$x.cpu.verification.display_digest='457'}negative{$x.process_ns=-1}'ui-over'{$x.ui_cpu_ns=200000000}'process-over'{$x.process_ns=200000000}'lifetime-over'{$x.lifetime_process_ns=200000000}'memory-over'{$x.sample_end_private_bytes=150000000}'peak-over'{$x.observed_peak_working_set_bytes=150000000}}
 $rejected=$false;try{$v=Get-Phase8NoallocEditorComparison editor-total $m.schedule $m.results;$rejected=-not $v.accepted}catch{$rejected=$true};if(-not $rejected){throw "Accepted editor comparison $fault"};$cases++
}
$m=Model;foreach($x in $m.results.Values){$x.process_ns=100000000;$x.ui_cpu_ns=100000000;$x.lifetime_process_ns=100000000;$x.lifetime_ui_cpu_ns=100000000;$x.sample_end_private_bytes=100000000}
foreach($s in $m.schedule|Where-Object variant -CEQ candidate){$x=$m.results[$s.directory];$x.process_ns+=31250000;$x.ui_cpu_ns+=31250000;$x.lifetime_process_ns+=31250000;$x.lifetime_ui_cpu_ns+=31250000;$x.sample_end_private_bytes+=5000000}
if(-not (Get-Phase8NoallocEditorComparison editor-total $m.schedule $m.results).accepted){throw 'Inclusive prospective boundaries failed'};$cases++
$g=Get-Phase8NoallocCpuGates @([pscustomobject]@{fixture='mixed-1mb';route='parse';median_paired_cpu_reduction_percent=0;favorable_cycles=0}) @((1..3|ForEach-Object {[pscustomobject]@{fixture='mixed-1mb';route='parse';metric='process_ns';cycle=$_;delta=0;percent=0}}))
if(-not $g[0].accepted-or $g[0].cpu_speedup_3_percent){throw 'Ties/memory-only gate acquired speedup'};$cases++
"PASS:$cases prospective memory/CPU bounded nonregression models"
$m=Model;$m.results[$m.schedule[0].directory].collector_elapsed_ns=([decimal]'6479.0826'*1000000)
if(-not (Get-Phase8NoallocEditorComparison editor-total $m.schedule $m.results).accepted){throw 'Integral summary decimal rejected'}
$m.results[$m.schedule[0].directory].collector_elapsed_ns=[decimal]'100000000.1'
$bad=$false;try{$null=Get-Phase8NoallocEditorComparison editor-total $m.schedule $m.results}catch{$bad=$true};if(-not $bad){throw 'Fractional summary nanosecond accepted'}
'PASS:2 exact integral-decimal summary cases;raw CSV remains canonical'
