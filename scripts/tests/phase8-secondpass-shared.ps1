#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-evidence.ps1)
$id='0123456789abcdef0123456789abcdef';$digest='13394546266712931192'
$capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=42;fixture='mixed-10kb';route='events';policy='optimized';iterations=16;mode='cpu'}
$process=@{schema=1;run_id=$id;status='completed';exit_code=0;done=$true;pid=42;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;observed_peak_working_set_bytes=10000000;stopwatch_frequency=10000000;process_creation_100ns='100';process_exit_100ns='1000100';elapsed_ms=200;logical_processors=4}
$cpu=@(@{point='READY';run_id=$id;user_100ns=0;kernel_100ns=0;observer_tick=100},@{point='END';run_id=$id;user_100ns=156250;kernel_100ns=0;observer_tick=10100})
$lines=@("PAYLOAD,1,$id,42,mixed-10kb,events,optimized,16,1,10000,$digest,0,0","READY,1,$id","END,1,$id,16,1000000,0,0,0,0,0,0,$digest","PROOF,1,$id,$digest,123456789,10000","DONE,1,$id")
$failed=$false;try{Read-Phase8OwnedPayload $lines $capture $cpu $process|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Legacy reader implicitly admitted new route'};$cases=1
$result=Read-Phase8OwnedPayload $lines $capture $cpu $process -AllowEvents $true
if($result.route-cne 'events'-or $result.mode-cne 'cpu'){throw 'Explicit events route lost identity'};$cases++
foreach($mode in 'allocation','growth'){$bad=$capture.Clone();$bad.mode=$mode;$failed=$false;try{Read-Phase8OwnedPayload $lines $bad $cpu $process -AllowEvents $true|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Non-CPU events accepted'};$cases++}
$symbols=@('0x10 "secondpass_cpu" "secondpass_cpu::mdedit_stack_events_work" "work.rs" 1','0x20 "secondpass_cpu" "pulldown_cmark::parse::OffsetIter::next" "parse.rs" 4')
$r=Read-Phase8StackSamples $symbols @('1','0x20 1') @('1 0x20 0x10') events secondpass_cpu
if($r.work_weight-ne 1){throw 'Events tag did not resolve'};$cases++
$failed=$false;try{Read-Phase8StackSamples $symbols @('1','0x20 1') @('1 0x20 0x10') parse secondpass_cpu|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Events tag was treated as parse tag'};$cases++
foreach($name in 'stack_cpu_profile','secondpass_cpu'){
 $target="C:/owned/producer/$name.exe";$output='/o:C:/owned/profile.sleepy'
 Assert-Phase8StackNativeProducerPaths $target $output $name;$cases++
 foreach($fault in 'foreign','suffix','traversal','output'){
  $t=$target;$o=$output;$n=$name
  switch($fault){foreign{$n='owned_payload_profile'}suffix{$t+='x'}traversal{$n='../'+$name}output{$o='/o:C:/foreign/profile.sleepy'}}
  $failed=$false;try{Assert-Phase8StackNativeProducerPaths $t $o $n}catch{$failed=$true};if(-not $failed){throw "Producer paths accepted $fault"};$cases++
 }
}
"PASS: $cases second-pass explicit wire/tag/producer cases"
