#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-builder-assembly.ps1)
$id='a'*32;$f=Get-Phase8OwnedPayloadFixture mixed-1mb
$c=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=12;fixture='mixed-1mb';route='assembly';iterations=1;kind='builder-requests';mode='allocation';variant='baseline';policy='optimized'}
$p=@{schema=1;run_id=$id;pid=12;status='completed';exit_code=0;exit_available=$true;stderr_complete=$true;cleanup_error='';done=$true;error='';process_creation_100ns='100';process_exit_100ns='200';elapsed_ms=100;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;observed_peak_working_set_bytes=1000;stopwatch_frequency=10000000;logical_processors=1}
$cpu=@([pscustomobject]@{point='READY';run_id=$id;user_100ns=10;kernel_100ns=0;observer_tick=10},[pscustomobject]@{point='END';run_id=$id;user_100ns=20;kernel_100ns=0;observer_tick=20})
$ep=Get-Phase8BuilderAssemblyOperationProfile mixed-1mb
$lines=@("ASSEMBLY,1,$id,12,mixed-1mb,assembly,optimized,1,1,$($f[0]),$($f[1]),36254,$($ep.events),$($ep.ends),$($ep.digest),456","READY,1,$id","END,1,$id,1,100,456")
$names=@(Get-Phase8BuilderAssemblyScopes);$ops=@($names|ForEach-Object {[long]$ep.$_})
for($i=0;$i-lt 8;$i++){$alloc=if($i-lt 6-and $ops[$i]-gt 0){1}elseif($i-eq 7){5}else{0};$bytes=10*$alloc;$lines+=@("SCOPE,1,$id,$($names[$i]),$($ops[$i]),$alloc,0,0,$bytes,0,0")}
$lines+=@("PROOF,1,$id,$($f[1]),456,$($f[0]),1","DONE,1,$id")
$r=Read-Phase8BuilderAssemblyProtocol $lines $c $cpu $p
if($r.metrics.Count-ne 8-or $r.requests-ne 5-or $r.bytes_allocated-ne 50-or $r.process_ns-ne 1000){throw 'Assembly protocol result differs'};$cases=1
foreach($fault in 'source','options','events','tree','order','duplicate','sum','operation','negative','signed-zero','mode','count','missing','extra','guard','counter','noop'){
 $ll=@($lines);$cc=$c.Clone();$pp=$p.Clone();$rr=@($cpu|ForEach-Object {$_.PSObject.Copy()})
 switch($fault){source{$ll[0]=$ll[0].Replace($f[1],'0')}options{$ll[0]=$ll[0].Replace('36254','0')}events{$parts=$ll[0]-split ',';$parts[13]=([long]$parts[13]+1).ToString();$ll[0]=$parts-join ','}tree{$ll[11]=$ll[11].Replace('456','457')}order{$tmp=$ll[3];$ll[3]=$ll[4];$ll[4]=$tmp}duplicate{$ll[4]=$ll[3]}sum{$ll[10]=$ll[10].Replace(',5,0,0,50,',',6,0,0,50,')}operation{$parts=$ll[4]-split ',';$parts[4]=([long]$parts[4]-1).ToString();$ll[4]=$parts-join ','}negative{$ll[3]=$ll[3].Replace(',1,0,0,10,',',-1,0,0,10,')}signed-zero{$ll[3]=$ll[3].Substring(0,$ll[3].Length-1)+'-0'}mode{$cc.mode='cpu'}count{$cc.iterations=2}missing{$ll=$ll[0..11]}extra{$ll+=@('extra')}guard{$pp.timeout_seconds=180}counter{$rr[1].user_100ns=0}noop{$ll[7]=$ll[7].Replace(',0,0,0,0,0,0,0',',0,1,0,0,10,0,0');$ll[10]=$ll[10].Replace(',5,0,0,50,',',6,0,0,60,')}}
 $failed=$false;try{$null=Read-Phase8BuilderAssemblyProtocol $ll $cc $rr $pp}catch{$failed=$true};if(-not $failed){throw "Accepted assembly $fault"};$cases++
}
"PASS: $cases assembly scope/wire/source/operation/envelope regressions"
