#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-metadata-cpu.ps1)
. (Join-Path $PSScriptRoot phase8-secondpass-evidence.ps1)
function Assert-Phase8MetadataComparisonSchedule {param([string]$Group,[object[]]$Schedule,[hashtable]$Results)
 $expected=@(Get-Phase8MetadataSchedule $Group)
 if($Schedule.Count-ne$expected.Count-or $Results.Count-ne$expected.Count){throw 'Metadata comparison coverage differs'}
 for($i=0;$i-lt$expected.Count;$i++){
  foreach($key in 'sequence','fixture','route','cycle','variant','kind','iterations','warmups','directory'){if([string]$Schedule[$i].$key-cne[string]$expected[$i].$key){throw 'Metadata comparison schedule/order differs'}}
  if(-not$Results.ContainsKey($Schedule[$i].directory)){throw 'Metadata comparison occurrence missing'}
 }
}
function Assert-Phase8MetadataComparisonWork {param($Row,$Slot,[hashtable]$Proofs)
 $r=$Row;$s=$Slot;$shape=Get-Phase8MetadataShape $s.fixture;$op=Get-Phase8LeafStringOperationProfile $s.fixture
 $request=$s.kind-ceq'metadata-requests';$n=[decimal]$shape.metadata_count*$s.iterations
 $fingerprint=if($request){$shape.metadata_fingerprint}else{$shape.($s.route+'_digest')}
 if($r.fixture-cne$s.fixture-or $r.route-cne$s.route-or $r.variant-cne$s.variant-or $r.mode-cne$(if($request){'allocation'}else{'cpu'})-or $r.policy-cne'optimized'-or $r.iterations-ne$s.iterations-or $r.warmups-ne$s.warmups-or $r.operation_count-ne$n-or $r.profile_operation_count-ne$n*$(if($request){4}else{1})-or [string]$r.metadata_fingerprint-cne[string]$fingerprint-or [string]$r.metadata_source_fingerprint-cne[string]$shape.metadata_fingerprint){throw 'Metadata comparison work/field proof differs'}
 if((ConvertTo-Phase8ConsumerEventProof $r.event_proof)-cne"36254,$($op.events),$($op.ends),$($op.digest)"){throw 'Metadata comparison raw-event proof differs'}
 $null=ConvertTo-Phase8EditCostDigest ([string]$r.syntax_digest)
 if($Proofs.ContainsKey($s.fixture)-and $Proofs[$s.fixture]-cne[string]$r.syntax_digest){throw 'Metadata comparison default-tree proof differs'};$Proofs[$s.fixture]=[string]$r.syntax_digest
 if($request){if($null-ne$r.process_ns_per_operation-or $null-ne$r.work_wall_ns_per_operation){throw 'Metadata aggregate request context has component CPU rate'}}else{
  foreach($key in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$key)}
  if($r.process_ns-le0-or $r.work_wall_ns-le0-or $r.process_ns-ne$r.user_ns+$r.kernel_ns-or $r.process_ns_per_operation-ne[decimal]$r.process_ns/$n-or $r.work_wall_ns_per_operation-ne[decimal]$r.work_wall_ns/$n){throw 'Metadata comparison CPU sum/normalization differs'}
 }
}
function Get-Phase8MetadataDirectComparison {param([object[]]$Schedule,[hashtable]$Results)
 Assert-Phase8MetadataComparisonSchedule direct $Schedule $Results;$proofs=@{}
 foreach($s in $Schedule){Assert-Phase8MetadataComparisonWork $Results[$s.directory] $s $proofs}
 $metrics=@('user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes','process_ns_per_operation','work_wall_ns_per_operation')
 for($i=0;$i-lt$Schedule.Count;$i+=4){
  $s=$Schedule[$i];$a=$Results[$s.directory];$b=$Results[$Schedule[$i+1].directory];$c=$Results[$Schedule[$i+2].directory];$d=$Results[$Schedule[$i+3].directory]
  foreach($key in $metrics){New-Phase8SecondpassDelta direct $s.fixture $s.route $s.cycle $key (([decimal]$a.$key+[decimal]$d.$key)/2) (([decimal]$b.$key+[decimal]$c.$key)/2)}
 }
}
function Get-Phase8MetadataRequestComparison {param([object[]]$Schedule,[hashtable]$Results)
 Assert-Phase8MetadataComparisonSchedule requests $Schedule $Results;$proofs=@{};$scopes=@('assemble','transfer','clone','drop')
 $fields=@('operations','allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
 foreach($s in $Schedule){
  $r=$Results[$s.directory];Assert-Phase8MetadataComparisonWork $r $s $proofs
  if($r.metrics.Count-ne4){throw 'Metadata request comparison scope coverage differs'}
  for($i=0;$i-lt4;$i++){
   $m=$r.metrics[$i];if($m.scope-cne$scopes[$i]-or $m.operations-ne$r.operation_count){throw 'Metadata request scope order/operations differ'}
   foreach($key in $fields){if($key-ceq'bytes_reallocated'){$null=ConvertTo-Phase8LeafStringSigned ([string]$m.$key)}else{$null=ConvertTo-Phase8EditCostNumber ([string]$m.$key)}}
  }
 }
 for($i=0;$i-lt$Schedule.Count;$i+=2){
  $s=$Schedule[$i];$a=$Results[$s.directory];$b=$Results[$Schedule[$i+1].directory]
  for($j=0;$j-lt4;$j++){foreach($key in @('operations','requests')+$fields[1..6]){
   $av=if($key-ceq'requests'){[decimal]$a.metrics[$j].allocations+[decimal]$a.metrics[$j].reallocations}else{[decimal]$a.metrics[$j].$key}
   $bv=if($key-ceq'requests'){[decimal]$b.metrics[$j].allocations+[decimal]$b.metrics[$j].reallocations}else{[decimal]$b.metrics[$j].$key}
   New-Phase8SecondpassDelta metadata_requests $s.fixture $scopes[$j] 0 $key $av $bv
  }}
 }
}
function Get-Phase8MetadataComparison {param([hashtable]$Results)
 $cpu=@{};foreach($s in Get-Phase8MetadataSchedule cpu){$cpu[$s.directory]=$Results['cpu/'+$s.directory]}
 $cv=Get-Phase8SecondpassCpuComparison @(Get-Phase8MetadataSchedule cpu) $cpu
 $resources=@(Get-Phase8MetadataSchedule diagnostics|ForEach-Object {$Results['diagnostics/'+$_.directory]})
 $rv=Get-Phase8GrowthCopyResourceComparison $resources
 $direct=@{};foreach($s in Get-Phase8MetadataSchedule direct){$direct[$s.directory]=$Results['direct/'+$s.directory]}
 $requests=@{};foreach($s in Get-Phase8MetadataSchedule requests){$requests[$s.directory]=$Results['requests/'+$s.directory]}
 $rq=@(Get-Phase8MetadataRequestComparison @(Get-Phase8MetadataSchedule requests) $requests)
 $requestIncreases=@($rq|Where-Object {$_.delta-gt0-and $_.metric-cin@('requests','allocations','reallocations','bytes_allocated')})
 $deltas=@($cv.deltas)+@($rv.deltas)+$rq+@(Get-Phase8MetadataDirectComparison @(Get-Phase8MetadataSchedule direct) $direct)
 foreach($s in Get-Phase8MetadataSchedule controls|Where-Object variant -CEQ baseline){
  $a=$Results['controls/'+$s.directory];$other=@(Get-Phase8MetadataSchedule controls|Where-Object {$_.fixture-ceq$s.fixture-and $_.variant-ceq'candidate'})[0];$b=$Results['controls/'+$other.directory]
  if($a.syntax_digest-cne$b.syntax_digest-or (ConvertTo-Phase8ConsumerEventProof $a.event_proof)-cne(ConvertTo-Phase8ConsumerEventProof $b.event_proof)){throw 'Metadata control proof differs'}
  foreach($key in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$deltas+=@(New-Phase8SecondpassDelta controls $s.fixture parse 0 $key ([decimal]$a.$key) ([decimal]$b.$key))}
 }
 $deltas=@(ConvertTo-Phase8GrowthCopyDeltas $deltas)
 [pscustomobject]@{accepted=($cv.accepted-and$rv.accepted-and$requestIncreases.Count-eq0);cpu_accepted=$cv.accepted;resources_accepted=$rv.accepted;resource_reasons=$rv.reasons;requests_accepted=($requestIncreases.Count-eq0);cpu_gates=$cv.gates;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0)}
}
