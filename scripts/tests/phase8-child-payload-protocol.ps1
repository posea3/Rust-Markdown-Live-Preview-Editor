#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-child-payload.ps1)
$id='a'*32;$f=Get-Phase8OwnedPayloadFixture mixed-1mb
$c=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=12;fixture='mixed-1mb';route='assembly';iterations=1;kind='child-requests';mode='allocation';variant='baseline';policy='optimized'}
$p=@{schema=1;run_id=$id;pid=12;status='completed';exit_code=0;exit_available=$true;stderr_complete=$true;cleanup_error='';done=$true;error='';process_creation_100ns='100';process_exit_100ns='200';elapsed_ms=100;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;observed_peak_working_set_bytes=1000;stopwatch_frequency=10000000;logical_processors=1}
$cpu=@([pscustomobject]@{point='READY';run_id=$id;user_100ns=10;kernel_100ns=0;observer_tick=10},[pscustomobject]@{point='END';run_id=$id;user_100ns=20;kernel_100ns=0;observer_tick=20})
$ep=Get-Phase8ChildPayloadOperationProfile mixed-1mb;$names=@(Get-Phase8ChildPayloadScopes)
$lines=@("CHILD,1,$id,12,mixed-1mb,assembly,optimized,1,1,$($f[0]),$($f[1]),36254,$($ep.events),$($ep.ends),$($ep.digest),456","READY,1,$id","END,1,$id,1,100,456")
$count=0;for($i=0;$i-lt 16;$i++){$a=if($i-eq 15){$count}elseif([long]$ep.($names[$i])-gt 0){$count++;1}else{0};$lines+=@("SCOPE,1,$id,$($names[$i]),$($ep.($names[$i])),$a,0,0,$(10*$a),0,0")}
$lines+=@("PROOF,1,$id,$($f[1]),456,$($f[0]),1","DONE,1,$id")
$r=Read-Phase8ChildPayloadProtocol $lines $c $cpu $p
if($r.metrics.Count-ne 16-or $r.requests-ne $count-or $r.process_ns-ne 1000){throw 'Child payload protocol result differs'};$cases=1
foreach($fault in 'source','options','events','tree','order','sum','operation','negative','signed-zero','mode','count','missing','extra','guard','counter','noop'){
 $ll=@($lines);$cc=$c.Clone();$pp=$p.Clone();$rr=@($cpu|ForEach-Object {$_.PSObject.Copy()})
 switch($fault){source{$ll[0]=$ll[0].Replace($f[1],'0')}options{$ll[0]=$ll[0].Replace('36254','0')}events{$parts=$ll[0]-split ',';$parts[14]='0';$ll[0]=$parts-join ','}tree{$ll[19]=$ll[19].Replace('456','457')}order{$tmp=$ll[3];$ll[3]=$ll[4];$ll[4]=$tmp}sum{$parts=$ll[18]-split ',';$parts[5]=([long]$parts[5]+1).ToString();$ll[18]=$parts-join ','}operation{foreach($index in 11,18){$parts=$ll[$index]-split ',';$parts[4]=([long]$parts[4]-1).ToString();$ll[$index]=$parts-join ','}}negative{$parts=$ll[3]-split ',';$parts[5]='-1';$ll[3]=$parts-join ','}signed-zero{$ll[3]=$ll[3].Substring(0,$ll[3].Length-1)+'-0'}mode{$cc.mode='cpu'}count{$cc.iterations=2}missing{$ll=$ll[0..19]}extra{$ll+=@('extra')}guard{$pp.timeout_seconds=180}counter{$rr[1].user_100ns=0}noop{$parts=$ll[9]-split ',';$parts[5]='1';$ll[9]=$parts-join ',';$parts=$ll[18]-split ',';$parts[5]=([long]$parts[5]+1).ToString();$ll[18]=$parts-join ','}}
 $failed=$false;try{$null=Read-Phase8ChildPayloadProtocol $ll $cc $rr $pp}catch{$failed=$true};if(-not $failed){throw "Accepted child protocol $fault"};$cases++
}
foreach($fixture in 'mixed-1mb','mixed-10mb','metadata-dense'){
 $n=Get-Phase8ChildPayloadBatch $fixture build;$f=Get-Phase8OwnedPayloadFixture $fixture;$ep=Get-Phase8ChildPayloadOperationProfile $fixture
 $cc=$c.Clone();$cc.fixture=$fixture;$cc.kind='native';$cc.mode='cpu';$cc.route='build';$cc.iterations=$n
 $native=@("NATIVE,1,$id,12,$fixture,build,$n,$($f[0]),$($f[1]),36254,$($ep.events),$($ep.ends),$($ep.digest),456","READY,1,$id","END,1,$id,$n,100,456","PROOF,1,$id,$($f[1]),456,$($f[0]),$n","DONE,1,$id")
 $r=Read-Phase8ChildPayloadNativeProtocol $native $cc $cpu $p;if($r.batch_size-ne $n){throw 'Native dense/mixed batch proof differs'};$cases++
 $cc.iterations++;$failed=$false;try{$null=Read-Phase8ChildPayloadNativeProtocol $native $cc $cpu $p}catch{$failed=$true};if(-not $failed){throw 'Accepted wrong native batch'};$cases++
}
"PASS: $cases child and mixed/dense native wire/scope/source/guard cases"
