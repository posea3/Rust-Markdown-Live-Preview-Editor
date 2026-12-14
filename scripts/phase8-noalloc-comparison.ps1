#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-noalloc.ps1)
. (Join-Path $PSScriptRoot phase8-leaf-string-comparison.ps1)
. (Join-Path $PSScriptRoot phase8-editor-memory-run.ps1)
function Get-Phase8NoallocCpuGates {param([object[]]$OldGates,[object[]]$Deltas)
 foreach($g in $OldGates){
  $pairs=@($Deltas|Where-Object {$_.fixture-ceq $g.fixture-and $_.route-ceq $g.route-and $_.metric-ceq 'process_ns'})
  if($pairs.Count-ne 3){throw 'Noalloc CPU three paired cycles differ'}
  $median=Get-Phase8EditorMemoryMedian $pairs.percent;$wins=@($pairs|Where-Object delta -LE 0).Count
  [pscustomobject][ordered]@{fixture=$g.fixture;route=$g.route;median_paired_cpu_change_percent=$median;nonworse_cycles=$wins;accepted=($median-le 0-and $wins-ge 2);cpu_speedup_3_percent=($g.route-ceq 'parse'-and $median-le -3-and @($pairs|Where-Object delta -LT 0).Count-ge 2)}
 }
}
function Get-Phase8NoallocEditorFields {
 @('ui_cpu_ns','process_ns','work_wall_ns','startup_ui_cpu_ns','startup_process_ns','startup_wall_ns','lifetime_ui_cpu_ns','lifetime_process_ns','collector_elapsed_ns','observed_peak_working_set_bytes','sample_end_working_set_bytes','sample_end_private_bytes','startup_end_working_set_bytes','startup_end_private_bytes')
}
function Get-Phase8NoallocEditorAllowance {param([string]$Metric,[decimal]$Baseline)
 if($Metric-cin @('ui_cpu_ns','process_ns')){31250000D}
 elseif($Metric-cin @('lifetime_ui_cpu_ns','lifetime_process_ns')){[Math]::Max(31250000D,$Baseline*0.05D)}
 elseif($Metric-cin @('observed_peak_working_set_bytes','sample_end_working_set_bytes','sample_end_private_bytes','startup_end_working_set_bytes','startup_end_private_bytes')){[Math]::Max(4194304D,$Baseline*0.05D)}
 else{$null}
}
function Get-Phase8NoallocEditorComparison {param([string]$Group,[object[]]$Schedule,[hashtable]$Results)
 if($Group-cnotin @('editor-total','editor-controls','editor-stages')){throw 'Noalloc editor comparison group differs'}
 $expected=@(Get-Phase8NoallocSchedule $Group)
 if($Schedule.Count-ne $expected.Count-or $Results.Count-ne $expected.Count){throw 'Noalloc editor comparison coverage differs'}
 $fields=@(Get-Phase8NoallocEditorFields);$deltas=@();$gates=@()
 for($i=0;$i-lt $expected.Count;$i++){
  $s=$Schedule[$i];$e=$expected[$i]
  foreach($key in $e.PSObject.Properties.Name){if([string]$s.$key-cne [string]$e.$key){throw 'Noalloc editor schedule/work differs'}}
  if(-not $Results.ContainsKey($s.directory)){throw 'Noalloc editor occurrence missing'};$r=$Results[$s.directory]
  foreach($key in 'fixture','route','role','variant','iterations','warmups'){if([string]$r.$key-cne [string]$s.$key){throw 'Noalloc editor occurrence work differs'}}
  foreach($key in $fields){
   $value=$r.$key
   # Decimal arithmetic retains scale above Int32; normalize exact integral
   # summaries without changing values. Raw CSV strings stay canonical.
   if($value-is [decimal]){$value=$value.ToString('0.############################',[Globalization.CultureInfo]::InvariantCulture)}
   $null=ConvertTo-Phase8EditorMemoryNumber $value
  }
 }
 $width=if($Group-ceq 'editor-total'){4}else{2}
 for($i=0;$i-lt $Schedule.Count;$i+=$width){
  $s=$Schedule[$i];$a=$Results[$s.directory];$b=$Results[$Schedule[$i+1].directory]
  $aa=if($width-eq 4){@($a,$Results[$Schedule[$i+3].directory])}else{@($a)}
  $bb=if($width-eq 4){@($b,$Results[$Schedule[$i+2].directory])}else{@($b)}
  foreach($r in @($aa)+@($bb)){
   if($r.source_digest-cne $a.source_digest){throw 'Noalloc editor pair source differs'}
   foreach($key in 'viewport','display_digest','display_context_digest'){if($r.cpu.verification.$key-cne $a.cpu.verification.$key){throw 'Noalloc editor pair present/context proof differs'}}
  }
  foreach($metric in $fields){
   $av=0D;foreach($r in $aa){$av+=[decimal]$r.$metric};$av/=$aa.Count
   $bv=0D;foreach($r in $bb){$bv+=[decimal]$r.$metric};$bv/=$bb.Count
   $d=New-Phase8SecondpassDelta $Group $s.fixture $s.route $s.cycle $metric $av $bv;$deltas+=@($d)
   $allowance=Get-Phase8NoallocEditorAllowance $metric $av
   if($Group-ceq 'editor-total'-and $null-ne $allowance){$gates+=@([pscustomobject][ordered]@{action=$s.route;cycle=$s.cycle;metric=$metric;delta=$d.delta;allowance=$allowance;accepted=($d.delta-le $allowance)})}
  }
  # Every raw memory point, including controls and post-reference frame/reset,
  # remains visible separately. It is never labelled exclusive edit memory.
  $points=@($a.memory)
  foreach($r in @($aa)+@($bb)){
   if(@($r.memory).Count-ne $points.Count){throw 'Noalloc editor memory pair coverage differs'}
   for($j=0;$j-lt $points.Count;$j++){foreach($key in 'point','kind','sample','stage'){if([string]$r.memory[$j].$key-cne [string]$points[$j].$key){throw 'Noalloc editor memory point pairing differs'}}}
  }
  for($j=0;$j-lt $points.Count;$j++){
   $p=$points[$j];$prefix="memory/$($p.kind)/$($p.sample)/$($p.point)/"
   foreach($metric in 'working_set_bytes','private_bytes','peak_working_set_bytes','query_ns'){
    $av=0D;foreach($r in $aa){$av+=[decimal]$r.memory[$j].$metric};$av/=$aa.Count
    $bv=0D;foreach($r in $bb){$bv+=[decimal]$r.memory[$j].$metric};$bv/=$bb.Count
    $deltas+=@(New-Phase8SecondpassDelta $Group $s.fixture $s.route $s.cycle ($prefix+$metric) $av $bv)
   }
  }
  if($Group-ceq 'editor-stages'){
   if($a.cpu.intervals.Count-ne $b.cpu.intervals.Count){throw 'Noalloc editor stage coverage differs'}
   for($j=0;$j-lt $a.cpu.intervals.Count;$j++){
    $x=$a.cpu.intervals[$j];$y=$b.cpu.intervals[$j]
    foreach($key in 'kind','sample','stage','seq','parent'){if([string]$x.$key-cne [string]$y.$key){throw 'Noalloc editor stage pairing differs'}}
    foreach($metric in 'ui_cpu_ns','process_cpu_ns','wall_ns','non_cpu_residual_ns'){$deltas+=@(New-Phase8SecondpassDelta $Group $s.fixture $s.route 0 ("stage/$($x.kind)/$($x.sample)/$($x.seq)/$($x.stage)/"+$metric) ([decimal]$x.$metric) ([decimal]$y.$metric))}
   }
  }
 }
 if($Group-ceq 'editor-total'){
  foreach($action in 'edit','selection'){foreach($metric in $fields){
   $p=@($deltas|Where-Object {$_.route-ceq $action-and $_.metric-ceq $metric})
   if($p.Count-ne 3){throw 'Noalloc editor three cycles differ'}
   $av=Get-Phase8EditorMemoryMedian $p.baseline;$delta=Get-Phase8EditorMemoryMedian $p.delta;$allowance=Get-Phase8NoallocEditorAllowance $metric $av
   if($null-ne $allowance){$gates+=@([pscustomobject][ordered]@{action=$action;cycle=0;metric=$metric;delta=$delta;allowance=$allowance;accepted=($delta-le $allowance)})}
  }}
 }
 [pscustomobject]@{accepted=(@($gates|Where-Object {-not $_.accepted}).Count-eq 0);gates=$gates;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0)}
}
function Get-Phase8NoallocAllocationComparison {
 param([object[]]$Rows)
 if($Rows.Count-ne 18){throw 'Stack allocation coverage differs'};$reasons=@();$deltas=@()
 foreach($fixture in Get-Phase8OwnedPayloadFixtures){
  $a=@($Rows|Where-Object {$_.fixture-ceq $fixture-and $_.variant-ceq 'baseline'});$b=@($Rows|Where-Object {$_.fixture-ceq $fixture-and $_.variant-ceq 'candidate'})
  if($a.Count-ne 1-or $b.Count-ne 1){throw 'Stack allocation occurrence differs'};$a=$a[0];$b=$b[0]
  foreach($r in @($a,$b)){if($r.mode-cne 'allocation'-or $r.iterations-ne 1-or -not $r.census){throw 'Stack allocation work/census differs'}}
  if($a.syntax_digest-cne $b.syntax_digest){$reasons+="$fixture syntax differs"}
  if($b.requests-gt $a.requests-or $b.bytes_allocated-gt $a.bytes_allocated){$reasons+="$fixture allocation increased"}
  if($a.census.head[7]-cne '88'-or $b.census.head[7]-cne '80'-or [decimal]$b.census.head[5]-ne [decimal]$b.census.head[4]*80-or ([decimal]$a.census.head[4]-gt 0-and [decimal]$b.census.head[5]-ge [decimal]$a.census.head[5])){$reasons+="$fixture packed layout/strict metadata byte saving differs"}
  foreach($pair in @(@(4,'metadata_boxes'),@(5,'retained_metadata_bytes'),@(7,'metadata_layout_bytes'),@(9,'retained_child_slots'),@(13,'retained_metadata_heap_bytes'))){$av=[decimal]$a.census.head[$pair[0]];$bv=[decimal]$b.census.head[$pair[0]];$deltas+=@(New-Phase8SecondpassDelta allocation $fixture parse 0 $pair[1] $av $bv)}
  foreach($i in 3,4,6,8,10,11,12){if($a.census.head[$i]-cne $b.census.head[$i]){$reasons+="$fixture census value/count/layout differs"}}
  foreach($i in 4,5,9,13){if([decimal]$b.census.head[$i]-gt [decimal]$a.census.head[$i]){$reasons+="$fixture retained metadata/private backing increased"}}
  foreach($i in 0..9){
   if(($a.census.strings[$i][3..6]-join ',')-cne ($b.census.strings[$i][3..6]-join ',')){$reasons+="$fixture public String values/counts differ"}
   if([decimal]$b.census.strings[$i][7]-gt [decimal]$a.census.strings[$i][7]){$reasons+="$fixture public String backing increased"}
  }
  foreach($i in 0..3){
   if(($a.census.children[$i][3,4,5,7,8]-join ',')-cne ($b.census.children[$i][3,4,5,7,8]-join ',')){$reasons+="$fixture child values/counts differ"}
   if([decimal]$b.census.children[$i][6]-gt [decimal]$a.census.children[$i][6]){$reasons+="$fixture child backing increased"}
  }
  foreach($m in 'requests','bytes_allocated','user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$av=[decimal]$a.$m;$bv=[decimal]$b.$m;$deltas+=@([pscustomobject]@{fixture=$fixture;cycle=0;metric=$m;baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})}
 }
 [pscustomobject]@{accepted=($reasons.Count-eq 0);reasons=$reasons;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0)}
}
function Get-Phase8NoallocResourceComparison {
 param([object[]]$Rows)
 if($Rows.Count-ne 36-or @($Rows|Where-Object {$_.variant-cnotin @('baseline','candidate')}).Count){throw 'Growth/copy resource coverage differs'}
 $alloc=@($Rows|Where-Object mode -CEQ allocation)
 $v=Get-Phase8NoallocAllocationComparison $alloc;$reasons=@($v.reasons);$deltas=@()
 foreach($row in $v.deltas){$row|Add-Member group allocation -Force;$row|Add-Member route parse -Force;$deltas+=@($row)}
 foreach($r in $alloc){if($r.route-cne 'parse'-or $r.warmups-ne 1){throw 'Growth/copy allocation route/warmup differs'}}
 foreach($fixture in Get-Phase8OwnedPayloadFixtures){
  $a=@($Rows|Where-Object {$_.mode-ceq 'growth'-and $_.fixture-ceq $fixture-and $_.variant-ceq 'baseline'})
  $b=@($Rows|Where-Object {$_.mode-ceq 'growth'-and $_.fixture-ceq $fixture-and $_.variant-ceq 'candidate'})
  if($a.Count-ne 1-or $b.Count-ne 1){throw 'Growth/copy census occurrence differs'};$a=$a[0];$b=$b[0]
  foreach($r in @($a,$b)){if($r.route-cne 'growth'-or $r.iterations-ne 1-or $r.warmups-ne 0-or $r.growth.Count-ne 17){throw 'Growth/copy census work differs'}}
  if($a.syntax_digest-cne $b.syntax_digest){$reasons+="$fixture growth proof differs"}
  foreach($i in 3,4,5,6,7,9,11){if([string]$a.growth[$i]-cne [string]$b.growth[$i]){$reasons+="$fixture logical node storage differs"}}
  foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){
   $av=[decimal]$a.$m;$bv=[decimal]$b.$m
   $deltas+=@([pscustomobject]@{group='growth';fixture=$fixture;route='growth';cycle=0;metric=$m;baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})
  }
  foreach($pair in @(@(8,'base_address_changes'),@(10,'relocated_live_bytes_upper_bound'),@(12,'initial_wall_ns'),@(13,'growth_wall_ns'),@(15,'reserve_wall_ns'),@(16,'push_wall_ns'))){
   $av=[decimal]$a.growth[$pair[0]];$bv=[decimal]$b.growth[$pair[0]]
   $deltas+=@([pscustomobject]@{group='growth';fixture=$fixture;route='growth';cycle=0;metric=$pair[1];baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})
  }
 }
 [pscustomobject]@{accepted=($reasons.Count-eq 0);reasons=$reasons;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0)}
}
