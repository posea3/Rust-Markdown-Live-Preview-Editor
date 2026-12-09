#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-build-drop-evidence.ps1)
function Model {
 $s=@(Get-Phase8BuildDropSchedule native);$r=@{}
 foreach($x in $s){$v=if($x.variant-ceq 'baseline'){100}else{90};$r[$x.directory]=[pscustomobject]@{fixture=$x.fixture;variant=$x.variant;route=$x.route;batch_size=$x.iterations;source_digest='123';syntax_digest='456';event_proof='36254,100,30,789';user_ns=$v;kernel_ns=0;process_ns=$v;work_wall_ns=200;collector_elapsed_ns=300;observed_peak_working_set_bytes=1000;samples=100;duration_seconds=3;total_seconds=3;tagged_seconds=1;other_seconds=2;growth_seconds=0;heap_seconds=0;copy_seconds=0;unresolved_seconds=0}}
 @{schedule=$s;results=$r}
}
$m=Model;$v=@(Get-Phase8BuildDropNativeComparison $m.schedule $m.results)
if($v.Count-ne 60-or @($v|Where-Object metric -CEQ process_ns|Where-Object percent -NE -10).Count){throw 'Native comparison arithmetic differs'};$cases=1
foreach($fault in 'order','missing','route','batch','proof','events','source','sum','negative','extra'){
 $m=Model;$s=$m.schedule;$r=$m.results;$x=$r[$s[0].directory]
 switch($fault){order{$s[0].sequence=2}missing{$r.Remove($s[0].directory)}route{$x.route='parse'}batch{$x.batch_size=15}proof{$x.syntax_digest='457'}events{$x.event_proof='36254,100,30,790'}source{$x.source_digest='124'}sum{$x.process_ns=99}negative{$x.user_ns=-1}extra{$r.extra=$x}}
 $failed=$false;try{$null=Get-Phase8BuildDropNativeComparison $s $r}catch{$failed=$true};if(-not $failed){throw "Accepted native $fault"};$cases++
}
foreach($fault in 'overlap','phase','unknown'){
 $rows=@([pscustomobject]@{group='diagnosis';start=1;end=2},[pscustomobject]@{group='native';start=3;end=4})
 switch($fault){overlap{$rows[1].start=1}phase{$rows[0].group='native';$rows[1].group='cpu'}unknown{$rows[1].group='other'}}
 $failed=$false;try{Assert-Phase8BuildDropChronology $rows}catch{$failed=$true};if(-not $failed){throw "Accepted chronology $fault"};$cases++
}
"PASS: $cases native comparison/chronology cases"
