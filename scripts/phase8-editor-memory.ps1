#Requires -Version 7.3
function Read-Phase8EditorMemoryText {param([string]$Text,$Metadata,[object[]]$Native,[object[]]$Frames,$Process)
 if($Text.Length-gt 2000000-or -not $Text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'Editor memory text bound/unconfirmed tail'}
 $lines=@($Text.Replace("`r`n","`n").Substring(0,$Text.Replace("`r`n","`n").Length-1)-split "`n")
 Read-Phase8EditorMemoryRecords $lines $Metadata $Native $Frames $Process
}
function ConvertTo-Phase8EditorMemoryNumber {param($Value)
 $text=[string]$Value;$n=0D
 if($text-cnotmatch '\A(?:0|[1-9][0-9]*)\z'-or -not [decimal]::TryParse($text,[Globalization.NumberStyles]::None,[Globalization.CultureInfo]::InvariantCulture,[ref]$n)-or $n-gt [long]::MaxValue){throw 'Editor memory integer differs'}
 $n
}
function Read-Phase8EditorMemoryRecords {param([string[]]$Lines,$Metadata,[object[]]$Native,[object[]]$Frames,$Process)
 $m=$Metadata;$p=$Process
 foreach($field in 'schema','memory_observer_schema'){
  if($m.$field-isnot [int]-and $m.$field-isnot [long]){throw 'Editor memory version type differs'}
 }
 if($m.schema-ne 6-or $m.memory_observer_schema-ne 1-or $m.run_id-cnotmatch '\A[a-f0-9]{32}\z'-or $m.role-cnotin @('total','stages')-or $m.action-cnotin @('edit','selection')){throw 'Editor memory observer identity differs'}
 $pidValue=ConvertTo-Phase8EditorMemoryNumber $m.pid;$creation=ConvertTo-Phase8EditorMemoryNumber $m.process_creation_100ns;$frequency=ConvertTo-Phase8EditorMemoryNumber $m.stopwatch_frequency
 $samples=ConvertTo-Phase8EditorMemoryNumber $m.samples;$warmups=ConvertTo-Phase8EditorMemoryNumber $m.warmups
 if($pidValue-le 0-or $pidValue-gt [int]::MaxValue-or $creation-le 0-or $frequency-le 0-or $samples-lt 1-or $samples-gt 10-or $warmups-gt 3){throw 'Editor memory owned counters/counts differ'}
 $peak=ConvertTo-Phase8EditorMemoryNumber $p.observed_peak_working_set_bytes
 if($p.run_id-cne $m.run_id-or (ConvertTo-Phase8EditorMemoryNumber $p.pid)-ne $pidValue-or $p.status-cne 'completed'-or $p.exit_code-ne 0-or $p.done-isnot [bool]-or -not $p.done-or [string]$p.error-or (ConvertTo-Phase8EditorMemoryNumber $p.max_working_set_bytes)-ne 1500000000-or $peak-le 0-or $peak-gt 1500000000){throw 'Editor memory process outcome/guard differs'}
 $elapsed=0D
 if(-not [decimal]::TryParse([string]$p.elapsed_ms,[Globalization.NumberStyles]::AllowDecimalPoint,[Globalization.CultureInfo]::InvariantCulture,[ref]$elapsed)-or $elapsed-le 0-or $elapsed-gt 90000){throw 'Editor memory elapsed bound differs'}
 $columns='memory_schema,run_id,pid,process_creation_100ns,seq,point,kind,sample,stage,qpc_begin,qpc_end,working_set_bytes,private_bytes,peak_working_set_bytes'
 if($Lines.Count-lt 2-or $Lines.Count-gt 1000-or $Lines[0]-cne $columns){throw 'Editor memory CSV header/count differs'}
 foreach($line in $Lines){if(($line-split ',').Count-ne 14-or $line.Contains('"')){throw 'Editor memory CSV shape differs'}}
 $rows=@($Lines|ConvertFrom-Csv)
 $cpu=@();$lastTick=0D
 foreach($r in $Native){
  $tick=ConvertTo-Phase8EditorMemoryNumber $r.observer_tick;$parent=ConvertTo-Phase8EditorMemoryNumber $r.parent;$seq=ConvertTo-Phase8EditorMemoryNumber $r.seq
  if($r.run_id-cne $m.run_id-or $r.record-cnotin @('begin','end')-or $seq-le 0-or $tick-lt $lastTick){throw 'Editor memory native binding differs'}
  $cpu+=@([pscustomobject]@{row=$r;tick=$tick;parent=$parent;seq=$seq;index=$cpu.Count});$lastTick=$tick
 }
 $roots=@($cpu|Where-Object parent -EQ 0)
 if($roots.Count-ne 2*(4+$samples+$warmups)){throw 'Editor memory CPU root coverage differs'}
 $rootKinds=@(@('startup',0,'startup'),@('control',0,'control_empty'),@('control',1,'control_busy'),@('control',2,'control_sleep'))
 foreach($kind in 'warmup','sample'){$count=if($kind-ceq 'warmup'){$warmups}else{$samples};for($i=0;$i-lt $count;$i++){$rootKinds+=,@($kind,$i,'edit_total')}}
 if($Frames.Count-ne 1+2*($warmups+$samples)){throw 'Editor memory frame/reset coverage differs'}
 $expected=[Collections.Generic.List[object]]::new();$frameIndex=0;$lastSeq=0D
 $upper=$cpu[0].tick+$elapsed*$frequency/1000
 for($i=0;$i-lt $rootKinds.Count;$i++){
  $begin=$roots[2*$i];$end=$roots[2*$i+1];$kind=$rootKinds[$i]
  if($begin.row.record-cne 'begin'-or $end.row.record-cne 'end'-or $begin.seq-ne $end.seq-or $begin.seq-le $lastSeq-or $begin.row.kind-cne $kind[0]-or [string]$begin.row.sample-cne [string]$kind[1]-or $begin.row.stage-cne $kind[2]){throw 'Editor memory CPU root identity differs'}
  foreach($field in 'kind','sample','stage'){if([string]$begin.row.$field-cne [string]$end.row.$field){throw 'Editor memory CPU root pair differs'}};$lastSeq=$begin.seq
  $next=if(2*$i+2-lt $roots.Count){$roots[2*$i+2].tick}else{$upper}
  foreach($entry in @($begin,$end)){
   $bound=if($entry.index+1-lt $cpu.Count){$cpu[$entry.index+1].tick}else{$upper}
   $expected.Add([pscustomobject]@{seq=$entry.seq;point=$entry.row.record;kind=$kind[0];sample=$kind[1];stage=$kind[2];lower=$entry.tick;upper=$bound})
  }
  if($kind[0]-cne 'control'){
   $points=if($kind[0]-ceq 'startup'){@('frame')}else{@('frame','reset')}
   foreach($point in $points){
    $f=$Frames[$frameIndex++]
    if($f.run_id-cne $m.run_id-or $f.record-cne $point-or $f.kind-cne $kind[0]-or [string]$f.sample-cne [string]$kind[1]){throw 'Editor memory present/reset proof binding differs'}
    $expected.Add([pscustomobject]@{seq=$begin.seq;point=$point;kind=$kind[0];sample=$kind[1];stage=$kind[2];lower=$end.tick;upper=$next})
   }
  }
 }
 if($rows.Count-ne $expected.Count){throw 'Editor memory point coverage differs'}
 $lastEnd=0D;$lastPeak=0D;$decoded=@()
 for($i=0;$i-lt $rows.Count;$i++){
  $r=$rows[$i];$e=$expected[$i]
  if($r.memory_schema-cne '1'-or $r.run_id-cne $m.run_id-or (ConvertTo-Phase8EditorMemoryNumber $r.pid)-ne $pidValue-or (ConvertTo-Phase8EditorMemoryNumber $r.process_creation_100ns)-ne $creation-or (ConvertTo-Phase8EditorMemoryNumber $r.seq)-ne $e.seq-or $r.point-cne $e.point-or $r.kind-cne $e.kind-or $r.sample-cne [string]$e.sample-or $r.stage-cne $e.stage){throw 'Editor memory point identity/order differs'}
  $start=ConvertTo-Phase8EditorMemoryNumber $r.qpc_begin;$finish=ConvertTo-Phase8EditorMemoryNumber $r.qpc_end
  $working=ConvertTo-Phase8EditorMemoryNumber $r.working_set_bytes;$private=ConvertTo-Phase8EditorMemoryNumber $r.private_bytes;$high=ConvertTo-Phase8EditorMemoryNumber $r.peak_working_set_bytes
  if($start-lt $e.lower-or $start-lt $lastEnd-or $finish-lt $start-or $finish-gt $e.upper-or $working-le 0-or $private-le 0-or $high-lt $working-or $high-lt $lastPeak-or $high-gt $peak){throw 'Editor memory QPC/memory/peak bound differs'}
  $lastEnd=$finish;$lastPeak=$high
  $decoded+=@([pscustomobject][ordered]@{run_id=$m.run_id;pid=$pidValue;process_creation_100ns=$creation;seq=$e.seq;point=$e.point;kind=$e.kind;sample=$e.sample;stage=$e.stage;qpc_begin=$start;qpc_end=$finish;query_ns=($finish-$start)*1000000000/$frequency;working_set_bytes=$working;private_bytes=$private;peak_working_set_bytes=$high})
 }
 $decoded
}
