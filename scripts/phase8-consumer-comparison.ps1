#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-consumer.ps1)
function Get-Phase8ConsumerStageComparison {
 param([object[]]$Schedule,[hashtable]$Results)
 $expected=@(Get-Phase8ConsumerSchedule stages);$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($Schedule.Count-ne 48-or $Results.Count-ne 48){throw 'Consumer stage coverage differs'}
 for($i=0;$i-lt 48;$i++){
  $s=$Schedule[$i];$e=$expected[$i]
  foreach($k in 'sequence','fixture','route','cycle','variant','kind','iterations','warmups','directory'){if([string]$s.$k-cne [string]$e.$k){throw 'Consumer stage order/work differs'}}
  if(-not $seen.Add($s.directory)-or -not $Results.ContainsKey($s.directory)){throw 'Consumer stage occurrence differs'}
  $r=$Results[$s.directory]
  if($r.fixture-cne $s.fixture-or $r.variant-cne $s.variant-or $r.route-cne $s.route-or $r.mode-cne 'cpu'-or $r.iterations-ne 16-or $r.window_count-ne 16-or $r.warmups-ne 1){throw 'Consumer stage workload differs'}
  foreach($k in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$k)}
  if($r.process_ns-ne $r.user_ns+$r.kernel_ns){throw 'Consumer stage CPU sum differs'}
 }
 $rows=@()
 foreach($f in 'mixed-1mb','mixed-10mb'){
  $proofs=@($Schedule|Where-Object fixture -CEQ $f|ForEach-Object {$r=$Results[$_.directory];"$($r.source_digest)/$($r.syntax_digest)/$($r.event_proof)"}|Sort-Object -Unique)
  if($proofs.Count-ne 1-or $proofs[0]-cnotmatch '\A[0-9]+/[0-9]+/36254,[1-9][0-9]*,[0-9]+,[0-9]+\z'){throw 'Consumer stage source/event/tree proof differs'}
  foreach($route in 'build','drop'){foreach($cycle in 1..3){foreach($metric in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){
   $s=@($Schedule|Where-Object {$_.fixture-ceq $f-and $_.route-ceq $route-and $_.cycle-eq $cycle})
   $a=@($s|Where-Object variant -CEQ baseline|ForEach-Object {[decimal]$Results[$_.directory].$metric});$b=@($s|Where-Object variant -CEQ candidate|ForEach-Object {[decimal]$Results[$_.directory].$metric})
   $av=($a[0]+$a[1])/2D;$bv=($b[0]+$b[1])/2D
   $rows+=@([pscustomobject]@{group='stages';fixture=$f;route=$route;cycle=$cycle;metric=$metric;baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})
  }}}
 }
 [pscustomobject]@{diagnostic_only=$true;deltas=$rows;increases=@($rows|Where-Object delta -GT 0)}
}
