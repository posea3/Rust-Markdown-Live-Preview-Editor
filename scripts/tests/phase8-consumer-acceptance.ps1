#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-consumer-comparison.ps1)
function Model {
 $s=@(Get-Phase8ConsumerSchedule stages);$r=@{}
 foreach($x in $s){$v=if($x.variant-ceq 'baseline'){100}else{90};$r[$x.directory]=[pscustomobject]@{fixture=$x.fixture;variant=$x.variant;route=$x.route;mode='cpu';iterations=16;window_count=16;warmups=1;source_digest='123';syntax_digest='456';event_proof='36254,100,30,789';user_ns=$v;kernel_ns=0;process_ns=$v;work_wall_ns=200;collector_elapsed_ns=300;observed_peak_working_set_bytes=1000}}
 @{schedule=$s;results=$r}
}
$m=Model;$v=Get-Phase8ConsumerStageComparison $m.schedule $m.results
if(-not $v.diagnostic_only-or $v.deltas.Count-ne 72-or @($v.deltas|Where-Object metric -CEQ process_ns|Where-Object percent -NE -10).Count){throw 'Stage comparison arithmetic differs'};$cases=1
foreach($fault in 'order','missing','route','window','proof','source','sum','negative','extra'){
 $m=Model;$s=$m.schedule;$r=$m.results;$x=$r[$s[0].directory]
 switch($fault){order{$s[0].cycle=2}missing{$r.Remove($s[0].directory)}route{$x.route='drop'}window{$x.window_count=15}proof{$x.event_proof='36254,100,30,790'}source{$x.source_digest='124'}sum{$x.process_ns=99}negative{$x.user_ns=-1}extra{$r.extra=$x}}
 $failed=$false;try{$null=Get-Phase8ConsumerStageComparison $s $r}catch{$failed=$true};if(-not $failed){throw "Accepted stage $fault"};$cases++
}
foreach($g in 'diagnosis','cpu','stages','controls','diagnostics'){$s=@(Get-Phase8ConsumerSchedule $g);$n=@{diagnosis=12;cpu=48;stages=48;controls=14;diagnostics=36}[$g];if($s.Count-ne $n-or @($s.directory|Sort-Object -Unique).Count-ne $n){throw 'Consumer schedule coverage differs'};$cases++}
"PASS: $cases consumer stage comparison/schedule cases"
