#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs.ps1)
. (Join-Path $repo scripts/phase8-native-models.ps1)
$run='0123456789abcdef0123456789abcdef';$fixture=Get-Phase8NativeFixture mixed-10kb
$meta=@{schema=1;run_id=$run;measurement='cpu';allocation_counter=$false;role='total';policy='baseline';fixture='mixed-10kb';samples=1;warmups=0}
$process=@{schema=1;run_id=$run;pid=42;process_creation_100ns='100000000';process_exit_100ns='130000000';status='completed';exit_code=0;done=$true;error='';elapsed_ms=3000;observed_peak_working_set_bytes=100000000;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;user_100ns='5000000';kernel_100ns='0';stopwatch_frequency=10000000;logical_processors=4;started_tick='0';done_tick='19000000';exit_tick='20000000'}
$wire=[Collections.Generic.List[string]]::new();$cpu=[Collections.Generic.List[object]]::new()
$wire.Add("HELLO,1,$run,42,mixed-10kb,total,baseline,cpu,10000,$($fixture.source_digest),1,0")
$tick=0L;$user=0L
foreach($seq in 1..5){
 $stage=@('control_empty','control_busy','control_heap','flatten','edit_total')[$seq-1]
 $kind=if($seq-eq 5){'sample'}else{'control'};$sample=if($seq-eq 5){0}else{$seq-1}
 foreach($point in @('BEGIN','END')){
  if($point-ceq 'END'-and $seq-eq 2){$user+=1562500};if($point-ceq 'END'-and $seq-eq 5){$user+=937500}
  $wire.Add("$point,1,$run,$seq,0,$stage,$kind,$sample")
  $cpu.Add([pscustomobject]@{point=$point;run_id=$run;seq=$seq;parent=0;stage=$stage;kind=$kind;sample=$sample;user_100ns=$user;kernel_100ns=0;observer_tick=$tick;working_set_bytes=100000000});$tick+=2000000
 }
 $wall=if($seq-eq 2){150000000}elseif($seq-eq 5){100000000}else{1000}
 $calls=if($seq-eq 4){1}elseif($seq-eq 5){5}else{0};$bytes=if($seq-eq 4){10000}elseif($seq-eq 5){50005}else{0};$chunks=if($seq-eq 4){10}elseif($seq-eq 5){60}else{0};$sourceWall=if($calls){500}else{0}
 $wire.Add("ROW,1,$run,$seq,0,$kind,$sample,$stage,$wall,0,0,0,0,0,0,$calls,$bytes,$chunks,$sourceWall,1,0")
 if($seq-lt 5){
  $name=@('empty','busy','heap','flatten')[$seq-1];$value=@('0','1','9996269761466311461',$fixture.source_digest)[$seq-1]
  $wire.Add("CONTROL,1,$run,$name,$value")
 }
 if($seq-eq 4){$wire.Add("PROOF,1,$run,startup,0,before,0,10000,0,$($fixture.source_digest),5616,15414346963753764156,6517199530680875711,17460775999923836732,4585,215,18340,5616,5616,8192,projected,37471,5616")}
}
$wire.Add("PROOF,1,$run,sample,0,edit,1,10001,1,$($fixture.edit_digest),5617,8723822090690992402,1041972208307056837,11656252701794016857,4586,215,18344,5617,5617,8192,projected,37471,5617")
$wire.Add("PROOF,1,$run,sample,0,reset,2,10000,0,$($fixture.source_digest),5616,15414346963753764156,6517199530680875711,17460775999923836732,4585,215,18340,5616,5616,8192,projected,37471,5616")
$wire.Add("DONE,1,$run,1,0")
$result=Read-Phase8EditCostRecords -Lines $wire.ToArray() -Cpu $cpu.ToArray() -Capture $meta -Process $process
if(@($result.rows).Count-ne 5-or @($result.proofs).Count-ne 3-or $result.rows[-1].process_ns-ne 93750000){throw 'Literal edit-cost reader result differs'}
$allocationMeta=($meta|ConvertTo-Json)|ConvertFrom-Json -AsHashtable;$allocationMeta.measurement='allocation';$allocationMeta.allocation_counter=$true
$allocationLines=@($wire.ToArray()).Replace(',baseline,cpu,',',baseline,allocation,')
$heapRow=@($allocationLines|Where-Object {$_-like 'ROW,*control_heap,*'})[0]
$flattenRow=@($allocationLines|Where-Object {$_-like 'ROW,*flatten,*'})[0]
$allocationLines=$allocationLines.Replace($heapRow,$heapRow.Replace(',0,0,0,0,0,0,0,0,0,0,1,0',',1,1,0,4096,4096,0,0,0,0,0,1,0'))
# A large rope's iterator can allocate its traversal stack in addition to the
# exact-capacity output String. Input bytes do not predict allocator requests.
$allocationLines=$allocationLines.Replace($flattenRow,$flattenRow.Replace(',0,0,0,0,0,0,1,10000,',',3,2,0,10064,64,0,1,10000,'))
$editRow=@($allocationLines|Where-Object {$_-like 'ROW,*edit_total,*'})[0]
$allocationLines=$allocationLines.Replace($editRow,$editRow.Replace(',0,0,0,0,0,0,5,',',5,0,0,50005,0,0,5,'))
$null=Read-Phase8EditCostRecords -Lines $allocationLines -Cpu $cpu.ToArray() -Capture $allocationMeta -Process $process
$rootRow=@($allocationLines|Where-Object {$_-like 'ROW,*edit_total,*'})[0]
foreach($fault in @('source-allocations','source-allocated-bytes')){
 $bad=$allocationLines.Clone();$badRow=$rootRow-split ','
 if($fault-ceq 'source-allocations'){$badRow[9]='4';$badRow[12]='50005'}else{$badRow[9]='5';$badRow[12]='50004'}
 $bad=$bad.Replace($rootRow,($badRow-join ','));$failure=$null
 try{Read-Phase8EditCostRecords -Lines $bad -Cpu $cpu.ToArray() -Capture $allocationMeta -Process $process|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Impossible owned source allocation accepted: $fault"}
}
$cases=4
foreach($fault in @('hello','run','row-missing','row-duplicate','boundary-duplicate','boundary-parent','boundary-kind','boundary-index','counter-overflow','source-bytes','generation','cpu-allocation','proof-missing','proof-revision','proof-source','proof-reset','proof-capacity','proof-raw','proof-affinities','proof-extra','done-missing','post-done','cpu-missing','cpu-replay','cpu-backward','cpu-outside','qpc-backward','working-set','failed','exit','deadline','shutdown','shutdown-delay','lifetime','final-cpu','busy-zero','heap-digest','flatten-digest')){
 $lines=@($wire.ToArray());$c=($cpu|ConvertTo-Json -Depth 5)|ConvertFrom-Json -AsHashtable;$p=($process|ConvertTo-Json)|ConvertFrom-Json -AsHashtable
 $row=@($lines|Where-Object {$_-like "ROW,*edit_total,*"})[0];$proof=@($lines|Where-Object {$_-like 'PROOF,*edit,*'})[0]
 switch($fault){
  hello{$lines[0]=$lines[0].Replace(',cpu,',',allocation,')}run{$lines[1]=$lines[1].Replace($run,('a'*32))}
  row-missing{$lines=@($lines|Where-Object {$_-cne $row})}row-duplicate{$lines=@($lines[0..($lines.Count-2)])+@($row,$lines[-1])}
  boundary-duplicate{$lines=@($lines[0],$lines[1])+$lines[1..($lines.Count-1)]}boundary-parent{$lines[1]=$lines[1].Replace(',1,0,control_empty',',1,1,control_empty')}
  boundary-kind{$lines[1]=$lines[1].Replace(',control,0',',sample,0')}boundary-index{$lines[1]=$lines[1].Replace(',control,0',',control,1')}
  counter-overflow{$lines=$lines.Replace($row,$row.Replace(',100000000,',',9223372036854775808,'))}source-bytes{$lines=$lines.Replace($row,$row.Replace(',5,50005,',',5,50000,'))}
  generation{$lines=$lines.Replace($row,$row.Replace(',500,1,0',',500,2,0'))}cpu-allocation{$lines=$lines.Replace($row,$row.Replace(',0,0,0,0,0,0,5,',',1,0,0,1,0,0,5,'))}
  proof-missing{$lines=@($lines|Where-Object {$_-cne $proof})}proof-revision{$lines=$lines.Replace($proof,$proof.Replace(',edit,1,',',edit,2,'))}proof-source{$lines=$lines.Replace($proof,$proof.Replace($fixture.edit_digest,'1'))}
  proof-reset{$lines[-2]=$lines[-2].Replace(',5616,15414346963753764156,',',5616,1,')}proof-capacity{$lines=$lines.Replace($proof,$proof.Replace(',5617,5617,8192,',',5617,1,8192,'))}proof-raw{$lines=$lines.Replace($proof,$proof.Replace(',projected,',',raw,'))}proof-affinities{$lines=$lines.Replace($proof,$proof.Replace(',18344,',',1,'))}proof-extra{$lines[-2]+= ',extra'}
  done-missing{$lines=$lines[0..($lines.Count-2)]}post-done{$lines+= $row}
  cpu-missing{$c=$c[0..8]}cpu-replay{$c[1].seq=2}cpu-backward{$c[9].user_100ns=0}cpu-outside{$c[9].user_100ns=6000000}qpc-backward{$c[9].observer_tick=0}working-set{$c[9].working_set_bytes=1500000001}
  failed{$p.status='timeout'}exit{$p.exit_code=1}deadline{$p.elapsed_ms=90001}shutdown{$p.shutdown_grace_seconds=6}shutdown-delay{$p.exit_tick='80000000'}lifetime{$p.process_exit_100ns=$p.process_creation_100ns}final-cpu{$p.user_100ns='9223372036854775807'}
  busy-zero{$c[3].user_100ns=0}heap-digest{$lines=$lines.Replace('heap,9996269761466311461','heap,1')}flatten-digest{$lines=$lines.Replace(('flatten,'+$fixture.source_digest),'flatten,1')}
 }
 $failure=$null;try{Read-Phase8EditCostRecords -Lines $lines -Cpu $c -Capture $meta -Process $p|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Reader mutation accepted/unrelated failure: $fault / $failure"};$cases++
}
Write-Output "PASS: $cases edit-cost complete record reader cases"
