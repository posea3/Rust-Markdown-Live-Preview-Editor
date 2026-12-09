#Requires -Version 7.3
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-consumer.ps1)
$id='a'*32;$f=Get-Phase8OwnedPayloadFixture mixed-1mb
$c=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=12;fixture='mixed-1mb';route='build';iterations=2;kind='consumer';mode='cpu';variant='baseline';controller_commit='a0410a31c4a66db6b51a0c90c640239965c6a5ed'}
$p=@{status='completed';run_id=$id;pid=12;process_creation_100ns='100';process_exit_100ns='200';exit_available=$true;exit_code=0;stderr_complete=$true;cleanup_error='';done=$true;stopwatch_frequency=10000000;elapsed_ms=100;observed_peak_working_set_bytes=1000;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;logical_processors=1;error=''}
$lines=@("CONSUMER,1,$id,12,mixed-1mb,build,2,$($f[0]),$($f[1]),36254,100,30,123,456","READY,1,$id,1","END,1,$id,1,100","PROOF,1,$id,1,456","READY,1,$id,2","END,1,$id,2,100","PROOF,1,$id,2,456","DONE,1,$id")
$cpu=@(0..3|ForEach-Object {[pscustomobject]@{point=$(if($_%2){'END'}else{'READY'});iteration=[int]($_/2-0.25)+1;run_id=$id;user_100ns=(10+10*$_);kernel_100ns=0;observer_tick=(10+10*$_)}})
$cpu[0].iteration=1;$cpu[1].iteration=1;$cpu[2].iteration=2;$cpu[3].iteration=2
$r=Read-Phase8ConsumerProtocol $lines $c $cpu $p
if($r.process_ns-ne 2000-or $r.work_wall_ns-ne 200-or $r.window_count-ne 2){throw 'Disjoint windows were not summed'};$cases=1
foreach($fault in 'missing','reorder','duplicate','proof','source','options','count','backwards','cpu-id','cpu-window','cross-window','pid','lifetime','cleanup','exit','mode','route','empty-id','duration','peak'){
 $l=@($lines);$cc=$c.Clone();$pp=$p.Clone();$rows=@($cpu|ForEach-Object {$_.PSObject.Copy()})
 switch($fault){missing{$l=$l[0..6]}reorder{$l[1]=$lines[4]}duplicate{$l+=@($lines[1])}proof{$l[3]=$lines[3].Replace('456','457')}source{$l[0]=$lines[0].Replace($f[1],'0')}options{$l[0]=$lines[0].Replace('36254','0')}count{$cc.iterations=1}backwards{$rows[1].user_100ns=0}'cpu-id'{$rows[0].run_id='b'*32}'cpu-window'{$rows[2].iteration=1}'cross-window'{$rows[2].observer_tick=15}pid{$pp.pid=13}lifetime{$pp.process_creation_100ns='0'}cleanup{$pp.stderr_complete=$false}exit{$pp.exit_code=1}mode{$cc.mode='allocation'}route{$cc.route='parse'}'empty-id'{$cc.run_id=''}duration{$l[2]="END,1,$id,1,0"}peak{$pp.observed_peak_working_set_bytes=0}}
 $failed=$false;try{$null=Read-Phase8ConsumerProtocol $l $cc $rows $pp}catch{$failed=$true};if(-not $failed){throw "Accepted consumer $fault"};$cases++
}
"PASS: $cases consumer window/proof/provenance cases"
foreach($fault in 'peak-limit','guard','elapsed','error','processors'){
 $pp=$p.Clone();switch($fault){'peak-limit'{$pp.observed_peak_working_set_bytes=1500000001}guard{$pp.max_working_set_bytes=2000000000}elapsed{$pp.elapsed_ms=200000}error{$pp.error='late failure'}processors{$pp.logical_processors=0}}
 $failed=$false;try{$null=Read-Phase8ConsumerProtocol $lines $c $cpu $pp}catch{$failed=$true};if(-not $failed){throw "Accepted consumer envelope $fault"};$cases++
}
"PASS: $cases consumer total provenance/envelope cases"
$shifted=@($cpu|ForEach-Object {$_.PSObject.Copy()})
foreach($row in $shifted[2..3]){$row.observer_tick+=3600L*$p.stopwatch_frequency}
$failed=$false;try{$null=Read-Phase8ConsumerProtocol $lines $c $shifted $p}catch{$failed=$true}
if(-not $failed){throw 'Accepted a one-hour gap between disjoint windows in a short process'}
'PASS: inter-window span is bounded by collector and process lifetime'
