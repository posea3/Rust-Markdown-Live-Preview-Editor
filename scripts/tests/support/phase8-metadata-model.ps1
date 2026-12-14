# Synthetic wire-envelope models; not formal benchmark or artifact admission.
function New-Phase8MetadataModel {
 param([string]$Kind='metadata-cpu',[string]$Route='assemble')
 $id='a'*32;$fixture='mixed-1mb';$n=if($Kind-ceq 'metadata-cpu'){Get-Phase8MetadataBatch $fixture $Route}else{1}
 if($Kind-ceq 'metadata-requests'){$Route='all'}
 $f=Get-Phase8OwnedPayloadFixture $fixture;$s=Get-Phase8MetadataShape $fixture;$op=Get-Phase8LeafStringOperationProfile $fixture
 $total=[long]$s.metadata_count*$n;$digest=if($n-eq1){$s.metadata_fingerprint}else{$s.($Route+'_digest')}
 $prefix=if($Kind-ceq'metadata-cpu'){'METACPU'}else{'METAREQUESTS'}
 $header=@($prefix,'1',$id,'42',$fixture,$Route,'optimized',[string]$n,[string]$f[0],[string]$f[1],'36254',$op.events,$op.ends,$op.digest,'123',$s.metadata_count,$s.metadata_fingerprint,[string]$total,$digest,$s.borrowed,$s.inlined,$s.boxed,$s.input_bytes,$s.boxed_nodes,$s.text_bytes,'104')
 $lines=@()
 if($Kind-ceq'metadata-cpu'){
  $outputCapacity=if($Route-ceq'drop'){0}else{$total};$inputLength=if($Route-ceq'clone'){$total}else{0};$outputLength=if($Route-ceq'drop'){0}else{$total}
  $header+=@([string]$total,[string]$outputCapacity)
  $lines=@(($header-join','),"READY,1,$id","END,1,$id,$n,1000,$total,$inputLength,$outputLength,$total,$outputCapacity")
 }else{
  $lines=@(($header-join','),"READY,1,$id","END,1,$id,1,1000,$total,$digest")
  foreach($routeName in 'assemble','transfer','clone','drop'){
   $alloc=if($routeName-cin@('assemble','clone')){[long]$s.boxed_nodes}else{0}
   $dealloc=if($routeName-ceq'drop'){[long]$s.boxed_nodes}else{0}
   $inputLength=if($routeName-ceq'clone'){$total}else{0};$outputLength=if($routeName-ceq'drop'){0}else{$total}
   $outputCapacity=if($routeName-ceq'drop'){0}else{$total}
   $lines+=@("SCOPE,1,$id,$routeName,$total,$alloc,$dealloc,0,$($alloc*88),$($dealloc*88),0,$inputLength,$outputLength,$total,$outputCapacity")
  }
 }
 $lines+=@("PROOF,1,$id,$($f[1]),123,$digest,$total,$($f[0])","DONE,1,$id")
 $capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=42;fixture=$fixture;route=$Route;policy='optimized';iterations=$n;kind=$Kind;mode=$(if($Kind-ceq'metadata-cpu'){'cpu'}else{'allocation'});variant='baseline'}
 $capture.collector_version='metadata-cpu-v1';$capture.powershell_version='7.6.9'
 $capture.warmups=[int]($Kind-cne'metadata-requests')
 $process=@{schema=1;collector_version='metadata-cpu-v1';run_id=$id;pid=42;process_started=$true;status='completed';exit_code=0;exit_available=$true;stderr_complete=$true;stdout_complete=$true;stdout_bytes=1234;stdout_limit_bytes=1048576;stdout_truncated=$false;cleanup_error='';done=$true;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;observed_peak_working_set_bytes=50000000;stopwatch_frequency=1000000000;process_creation_100ns='1';process_exit_100ns='1000001';elapsed_ms=100;logical_processors=8;error=''}
 $cpu=@([pscustomobject]@{point='READY';run_id=$id;user_100ns='100';kernel_100ns='50';observer_tick='1000'},[pscustomobject]@{point='END';run_id=$id;user_100ns='200';kernel_100ns='100';observer_tick='100000000'})
 @{lines=$lines;capture=$capture;process=$process;cpu=$cpu}
}
