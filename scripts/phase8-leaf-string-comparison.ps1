#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-leaf-string.ps1)
. (Join-Path $PSScriptRoot phase8-secondpass-evidence.ps1)
function Merge-Phase8LeafStringNative {param($Native)
 $r=$Native.result.PSObject.Copy()
 foreach($field in 'samples','duration_seconds','total_seconds','tagged_seconds','other_seconds','growth_seconds','heap_seconds','copy_seconds','unresolved_seconds','buckets'){$r|Add-Member $field $Native.$field};$r
}
function New-Phase8LeafStringNativeDeltas {param([string]$Group,$Baseline,$Candidate)
 $a=$Baseline;$b=$Candidate
 if($a.fixture-cne $b.fixture-or $a.route-cne 'build'-or $b.route-cne 'build'-or $a.batch_size-ne $b.batch_size){throw 'Assembly native pair work differs'}
 foreach($field in 'syntax_digest','event_proof'){if([string]$a.$field-cne [string]$b.$field){throw 'Assembly native pair proof differs'}}
 $cpu=@('user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes')
 $weights=@('samples','duration_seconds','total_seconds','tagged_seconds','other_seconds','growth_seconds','heap_seconds','copy_seconds','unresolved_seconds')
 $buckets=@('child_vec_allocate','child_vec_transfer','child_finish_other','child_push','leaf_string_borrowed','leaf_string_inlined','leaf_string_boxed','leaf_string_other','leaf_metadata','metadata_other','leaf_other','other')
 foreach($r in @($a,$b)){
  foreach($field in $cpu){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$field)}
  foreach($field in $weights){$null=ConvertTo-Phase8StackWeight ([string]$r.$field)}
  if($r.process_ns-ne $r.user_ns+$r.kernel_ns){throw 'Assembly native CPU sum differs'}
  if((Compare-Object -CaseSensitive @($r.buckets.PSObject.Properties.Name|Sort-Object) @($buckets|Sort-Object))){throw 'Assembly native bucket membership differs'}
  $sum=0D;foreach($field in $buckets){$sum+=ConvertTo-Phase8StackWeight ([string]$r.buckets.$field)};if($sum-ne $r.tagged_seconds){throw 'Assembly native bucket sum differs'}
 }
 foreach($metric in $cpu+$weights){New-Phase8SecondpassDelta $Group $a.fixture build 0 $metric ([decimal]$a.$metric) ([decimal]$b.$metric)}
 foreach($metric in $buckets){New-Phase8SecondpassDelta $Group $a.fixture build 0 ('bucket_'+$metric) ([decimal]$a.buckets.$metric) ([decimal]$b.buckets.$metric)}
}
function Get-Phase8LeafStringNativeComparison {param([object[]]$Schedule,[hashtable]$Results)
 $expected=@(Get-Phase8LeafStringSchedule native)
 if($Schedule.Count-ne 6-or $Results.Count-ne 6){throw 'Assembly native comparison coverage differs'}
 for($i=0;$i-lt 6;$i++){
  $s=$Schedule[$i];$e=$expected[$i]
  foreach($field in 'sequence','fixture','route','cycle','variant','kind','iterations','warmups','directory'){if([string]$s.$field-cne [string]$e.$field){throw 'Assembly native schedule differs'}}
  if(-not $Results.ContainsKey($s.directory)){throw 'Assembly native occurrence missing'};$r=$Results[$s.directory]
  if($r.fixture-cne $s.fixture-or $r.variant-cne $s.variant-or $r.route-cne $s.route-or $r.batch_size-ne $s.iterations){throw 'Assembly native occurrence work differs'}
 }
 for($i=0;$i-lt 6;$i+=2){New-Phase8LeafStringNativeDeltas native $Results[$Schedule[$i].directory] $Results[$Schedule[$i+1].directory]}
}
function Get-Phase8LeafStringRequestComparison {param([object[]]$Schedule,[hashtable]$Results)
 $expected=@(Get-Phase8LeafStringSchedule requests);$scopes=@(Get-Phase8LeafStringScopes)
 if($Schedule.Count-ne 18-or $Results.Count-ne 18){throw 'Assembly request comparison coverage differs'}
 $fields=@('operations','allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
 for($i=0;$i-lt 18;$i++){
  $s=$Schedule[$i];$e=$expected[$i]
  foreach($key in 'sequence','fixture','route','cycle','variant','kind','iterations','warmups','directory'){if([string]$s.$key-cne [string]$e.$key){throw 'Assembly request schedule differs'}}
  if(-not $Results.ContainsKey($s.directory)){throw 'Assembly request occurrence missing'};$r=$Results[$s.directory]
  if($r.fixture-cne $s.fixture-or $r.variant-cne $s.variant-or $r.route-cne 'assembly'-or $r.mode-cne 'allocation'-or $r.iterations-ne 1-or $r.warmups-ne 1-or $r.metrics.Count-ne 16){throw 'Assembly request work differs'}
  for($j=0;$j-lt 16;$j++){
   $row=$r.metrics[$j];if($row.scope-cne $scopes[$j]){throw 'Assembly request scope order differs'}
   foreach($field in $fields){if($field-ceq 'bytes_reallocated'){$null=ConvertTo-Phase8LeafStringSigned ([string]$row.$field)}else{$null=ConvertTo-Phase8EditCostNumber ([string]$row.$field)}}
  }
 }
 for($i=0;$i-lt 18;$i+=2){
  $a=$Results[$Schedule[$i].directory];$b=$Results[$Schedule[$i+1].directory]
  foreach($field in 'syntax_digest','event_proof'){if([string]$a.$field-cne [string]$b.$field){throw 'Assembly request pair proof differs'}}
  for($j=0;$j-lt 16;$j++){
   foreach($field in @('operations','requests','allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')){
    $av=if($field-ceq 'requests'){[decimal]$a.metrics[$j].allocations+[decimal]$a.metrics[$j].reallocations}else{[decimal]$a.metrics[$j].$field}
    $bv=if($field-ceq 'requests'){[decimal]$b.metrics[$j].allocations+[decimal]$b.metrics[$j].reallocations}else{[decimal]$b.metrics[$j].$field}
    New-Phase8SecondpassDelta child_requests $a.fixture $scopes[$j] 0 $field $av $bv
   }
  }
 }
}

function Get-Phase8LeafStringCpuComparison {param([object[]]$Schedule,[hashtable]$Results)
 $expected=@(Get-Phase8LeafStringSchedule leaf-cpu)
 if($Schedule.Count-ne 72-or $Results.Count-ne 72){throw 'Leaf CPU comparison coverage differs'}
 $metrics=@('user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes','process_ns_per_leaf','work_wall_ns_per_leaf')
 $shapeCache=@{};$opCache=@{};$proofs=@{}
 for($i=0;$i-lt 72;$i++){
  $s=$Schedule[$i];$e=$expected[$i]
  foreach($field in 'sequence','fixture','route','cycle','variant','kind','iterations','warmups','directory'){if([string]$s.$field-cne [string]$e.$field){throw 'Leaf CPU comparison schedule differs'}}
  if(-not $Results.ContainsKey($s.directory)){throw 'Leaf CPU comparison occurrence missing'};$r=$Results[$s.directory]
  if(-not $shapeCache.ContainsKey($s.fixture)){$shapeCache[$s.fixture]=Get-Phase8LeafStringShape $s.fixture;$opCache[$s.fixture]=Get-Phase8LeafStringOperationProfile $s.fixture}
  $shape=$shapeCache[$s.fixture];$op=$opCache[$s.fixture];$n=[decimal]$shape.leaves*$s.iterations
  $digest=if($s.route-ceq 'string'){$shape.batch_digest}else{$shape.metadata_digest}
  if($r.fixture-cne $s.fixture-or $r.route-cne $s.route-or $r.variant-cne $s.variant-or $r.mode-cne 'cpu'-or $r.iterations-ne $s.iterations-or $r.batch_size-ne $s.iterations-or $r.warmups-ne 1-or $r.leaf_count-ne $n-or [string]$r.leaf_digest-cne [string]$digest){throw 'Leaf CPU comparison work/proof differs'}
  foreach($field in $metrics[0..5]+@('leaf_count','batch_size','iterations','warmups','source_leaf_bytes','source_borrowed','source_inlined','source_boxed')){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$field)}
  foreach($field in 'borrowed','inlined','boxed','bytes'){
   $actual=if($field-ceq 'bytes'){$r.source_leaf_bytes}else{$r.('source_'+$field)}
   if([decimal]$actual-ne [decimal]$shape.$field*$s.iterations){throw 'Leaf CPU comparison source representation differs'}
  }
  $p=ConvertTo-Phase8ConsumerEventProof $r.event_proof
  if($p-cne "36254,$($op.events),$($op.ends),$($op.digest)"){throw 'Leaf CPU comparison raw-event proof differs'}
  $null=ConvertTo-Phase8EditCostDigest ([string]$r.syntax_digest)
  $proof=[string]$r.syntax_digest
  if($proofs.ContainsKey($s.fixture)-and $proofs[$s.fixture]-cne $proof){throw 'Leaf CPU comparison default-tree proof differs'};$proofs[$s.fixture]=$proof
  if($r.process_ns-ne $r.user_ns+$r.kernel_ns-or $r.process_ns_per_leaf-ne [decimal]$r.process_ns/$n-or $r.work_wall_ns_per_leaf-ne [decimal]$r.work_wall_ns/$n){throw 'Leaf CPU comparison CPU sum/normalization differs'}
 }
 for($i=0;$i-lt 72;$i+=4){
  $s=$Schedule[$i];$a=$Results[$s.directory];$b=$Results[$Schedule[$i+1].directory];$c=$Results[$Schedule[$i+2].directory];$d=$Results[$Schedule[$i+3].directory]
  foreach($metric in $metrics){
   $baseline=([decimal]$a.$metric+[decimal]$d.$metric)/2
   $candidate=([decimal]$b.$metric+[decimal]$c.$metric)/2
   New-Phase8SecondpassDelta leaf_cpu $s.fixture $s.route $s.cycle $metric $baseline $candidate
  }
 }
}
