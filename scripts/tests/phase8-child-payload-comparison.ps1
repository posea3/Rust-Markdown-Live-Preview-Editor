#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-child-payload-comparison.ps1)
function NativeModel {
 $s=@(Get-Phase8ChildPayloadSchedule native);$r=@{}
 foreach($x in $s){$v=if($x.variant-ceq 'baseline'){100000000}else{90000000};$r[$x.directory]=[pscustomobject]@{fixture=$x.fixture;variant=$x.variant;route='build';batch_size=$x.iterations;syntax_digest='456';event_proof='36254,100,30,789';user_ns=$v;kernel_ns=0;process_ns=$v;work_wall_ns=1200000000;collector_elapsed_ns=4000000000;observed_peak_working_set_bytes=100000000;samples=100;duration_seconds=3;total_seconds=3;tagged_seconds=1;other_seconds=2;growth_seconds=0;heap_seconds=0;copy_seconds=0;unresolved_seconds=0;buckets=[pscustomobject]@{child_vec_allocate=0.4;child_vec_transfer=0;child_finish_other=0;child_push=0;leaf_string=0;leaf_metadata=0.4;metadata_other=0;leaf_other=0;other=0.2}}};@{schedule=$s;results=$r}
}
$m=NativeModel;$d=@(Get-Phase8ChildPayloadNativeComparison $m.schedule $m.results)
if($d.Count-ne 72-or @($d|Where-Object metric -CEQ process_ns|Where-Object percent -NE -10).Count){throw 'Native pair arithmetic differs'};$cases=1
foreach($fault in 'schedule','missing','proof','events','sum','negative','bucket','extra'){
 $m=NativeModel;$x=$m.results[$m.schedule[0].directory]
 switch($fault){schedule{$m.schedule[0].sequence=2}missing{$m.results.Remove($m.schedule[0].directory)}proof{$x.syntax_digest='457'}events{$x.event_proof='36254,100,30,790'}sum{$x.process_ns++}negative{$x.user_ns=-1}bucket{$x.buckets.other=0.3}extra{$m.results.extra=$x}}
 $failed=$false;try{$null=Get-Phase8ChildPayloadNativeComparison $m.schedule $m.results}catch{$failed=$true};if(-not $failed){throw "Accepted native pair $fault"};$cases++
}
function RequestModel {
 $s=@(Get-Phase8ChildPayloadSchedule requests);$r=@{};$names=@(Get-Phase8ChildPayloadScopes);$ops=@((Get-Phase8ChildPayloadScopes)|ForEach-Object {[long](Get-Phase8ChildPayloadOperationProfile mixed-1mb).$_})
 foreach($x in $s){$v=if($x.variant-ceq 'baseline'){10}else{9};$rows=@();for($i=0;$i-lt 16;$i++){$a=if($i-lt 14-and $ops[$i]-gt 0){$v}elseif($i-eq 15){(@($ops[0..13]|Where-Object {$_-gt 0}).Count)*$v}else{0};$rows+=@([pscustomobject]@{scope=$names[$i];operations=$ops[$i];allocations=$a;deallocations=0;reallocations=0;bytes_allocated=10*$a;bytes_deallocated=0;bytes_reallocated=0})};$r[$x.directory]=[pscustomobject]@{fixture=$x.fixture;variant=$x.variant;route='assembly';mode='allocation';iterations=1;warmups=1;syntax_digest='456';event_proof='36254,100,30,789';metrics=$rows}}
 @{schedule=$s;results=$r}
}
$m=RequestModel;$d=@(Get-Phase8ChildPayloadRequestComparison $m.schedule $m.results)
if($d.Count-ne 1152-or @($d|Where-Object metric -CEQ requests|Where-Object route -CEQ total|Where-Object percent -NE -10).Count){throw 'Request pair arithmetic differs'};$cases++
foreach($fault in 'schedule','missing','scope','proof','events','negative','extra'){
 $m=RequestModel;$x=$m.results[$m.schedule[0].directory]
 switch($fault){schedule{$m.schedule[0].sequence=2}missing{$m.results.Remove($m.schedule[0].directory)}scope{$x.metrics[0].scope='other'}proof{$x.syntax_digest='457'}events{$x.event_proof='36254,100,30,790'}negative{$x.metrics[0].allocations=-1}extra{$m.results.extra=$x}}
 $failed=$false;try{$null=Get-Phase8ChildPayloadRequestComparison $m.schedule $m.results}catch{$failed=$true};if(-not $failed){throw "Accepted request pair $fault"};$cases++
}
"PASS: $cases native/request comparison arithmetic/identity cases"
