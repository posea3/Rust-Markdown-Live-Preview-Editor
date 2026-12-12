#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-leaf-string.ps1)
$id='a'*32;$cases=0
function Reject([scriptblock]$Work,[string]$Name){$bad=$false;try{&$Work|Out-Null}catch{$bad=$true};if(-not $bad){throw "Accepted leaf CPU mutation $Name"}}
foreach($fixture in 'mixed-1mb','mixed-10mb','metadata-dense'){foreach($route in 'string','metadata'){
 $f=Get-Phase8OwnedPayloadFixture $fixture;$shape=Get-Phase8LeafStringShape $fixture;$n=Get-Phase8LeafStringCpuBatch $fixture $route;$ep=Get-Phase8LeafStringOperationProfile $fixture
 $count=[long]$shape.leaves*$n;$digest=if($route-ceq 'string'){$shape.batch_digest}else{$shape.metadata_digest}
 $c=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=12;fixture=$fixture;route=$route;iterations=$n;kind='leaf-cpu';mode='cpu';variant='baseline';policy='optimized'}
 $p=@{schema=1;run_id=$id;pid=12;status='completed';exit_code=0;exit_available=$true;stderr_complete=$true;cleanup_error='';done=$true;error='';process_creation_100ns='100';process_exit_100ns='200';elapsed_ms=100;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;observed_peak_working_set_bytes=1000;stopwatch_frequency=10000000;logical_processors=1}
 $cpu=@([pscustomobject]@{point='READY';run_id=$id;user_100ns=10;kernel_100ns=0;observer_tick=10},[pscustomobject]@{point='END';run_id=$id;user_100ns=20;kernel_100ns=0;observer_tick=20})
 $lines=@("LEAFCPU,1,$id,12,$fixture,$route,$n,$($f[0]),$($f[1]),36254,$($ep.events),$($ep.ends),$($ep.digest),456,$count,$digest,$([long]$shape.borrowed*$n),$([long]$shape.inlined*$n),$([long]$shape.boxed*$n),$([long]$shape.bytes*$n)","READY,1,$id","END,1,$id,$n,100,$digest","PROOF,1,$id,$($f[1]),456,$digest,$count,$($f[0])","DONE,1,$id")
 $r=Read-Phase8LeafStringCpuProtocol $lines $c $cpu $p
 if($r.route-cne $route-or $r.iterations-ne $n-or $r.leaf_count-ne $count-or $r.process_ns-ne 1000-or $r.leaf_digest-cne [string]$digest){throw 'Valid direct CPU work differs'};$cases++
 foreach($fault in 'route','mode','iterations','source','events','leaf-count','leaf-digest','class','bytes','proof','duplicate','extra','guard','counter','empty-id','all-empty-id'){
  $ll=@($lines);$cc=$c.Clone();$pp=$p.Clone();$rr=@($cpu|ForEach-Object {$_.PSObject.Copy()})
  switch($fault){route{$cc.route='parse'}mode{$cc.mode='allocation'}iterations{$cc.iterations++}source{$a=$ll[0]-split ',';$a[8]='0';$ll[0]=$a-join ','}events{$a=$ll[0]-split ',';$a[10]='0';$ll[0]=$a-join ','}'leaf-count'{$a=$ll[0]-split ',';$a[14]='0';$ll[0]=$a-join ','}'leaf-digest'{$a=$ll[0]-split ',';$a[15]='0';$ll[0]=$a-join ','}class{$a=$ll[0]-split ',';$a[17]='1';$ll[0]=$a-join ','}bytes{$a=$ll[0]-split ',';$a[19]='0';$ll[0]=$a-join ','}proof{$ll[3]=$ll[3].Replace(',456,',',457,')}duplicate{$ll[2]=$ll[1]}extra{$ll+=@('extra')}guard{$pp.timeout_seconds=180}counter{$rr[1].user_100ns=0}'empty-id'{$cc.run_id=''}}
  if($fault-ceq 'all-empty-id'){$cc.run_id='';$ll=@($ll|ForEach-Object {$_.Replace($id,'')})}
  Reject {$null=Read-Phase8LeafStringCpuProtocol $ll $cc $rr $pp} ($fixture+'/'+$route+'/'+$fault);$cases++
 }
}}
"PASS: $cases direct CPU/source/class/leaf proof/guard cases"
