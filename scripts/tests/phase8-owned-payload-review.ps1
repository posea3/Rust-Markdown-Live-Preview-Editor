#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-owned-payload-audit.ps1)
$id='0123456789abcdef0123456789abcdef';$digest='13394546266712931192'
$m=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=42;fixture='mixed-10kb';route='parse';policy='baseline';iterations=16;mode='cpu'}
$p=@{schema=1;run_id=$id;status='completed';exit_code=0;done=$true;pid=42;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;observed_peak_working_set_bytes=10000000;stopwatch_frequency=10000000;process_creation_100ns='100';process_exit_100ns='1000100';elapsed_ms=200;logical_processors=4}
$cpu=@(@{point='READY';run_id=$id;user_100ns=0;kernel_100ns=0;observer_tick=100},@{point='END';run_id=$id;user_100ns=100000;kernel_100ns=56250;observer_tick=10100})
$wire=@("PAYLOAD,1,$id,42,mixed-10kb,parse,baseline,16,1,10000,$digest,0,0","READY,1,$id","END,1,$id,16,1000000,0,0,0,0,0,0,$digest","PROOF,1,$id,$digest,123456789,10000","DONE,1,$id")
$a=Read-Phase8OwnedPayload $wire $m $cpu $p
if($a.user_ns-ne 10000000-or $a.kernel_ns-ne 5625000-or $a.collector_elapsed_ns-ne 200000000){throw 'Owned payload lost CPU components/collector elapsed'};$cases=1
$cpu[1].user_100ns=56250;$cpu[1].kernel_100ns=100000;$p.elapsed_ms=201
$b=Read-Phase8OwnedPayload $wire $m $cpu $p
if($a.process_ns-ne $b.process_ns-or $b.kernel_ns-le $a.kernel_ns){throw 'Flat-total component regression scenario differs'};$cases++
$obs=@();foreach($side in 'baseline','candidate-a','optimized'){$r=if($side-ceq 'baseline'){$a}else{$b};foreach($metric in 'user_ns','kernel_ns','process_ns','collector_elapsed_ns'){$obs+=[pscustomobject]@{policy=$side;kind='parse-cpu';fixture='mixed-10kb';scope='batch16';metric=$metric;value=$r.$metric}}}
$costs=@(Get-Phase8OwnedPayloadRegressions @(Get-Phase8OwnedPayloadDeltas $obs))
if($costs.Count-ne 4-or @($costs|Where-Object metric -CEQ kernel_ns).Count-ne 2-or @($costs|Where-Object metric -CEQ collector_elapsed_ns).Count-ne 2-or @($costs|Where-Object metric -CEQ process_ns).Count){throw 'Flat total hid component/collector elapsed increases'};$cases++
'PASS: '+$cases+' review CPU component/collector elapsed cases'
