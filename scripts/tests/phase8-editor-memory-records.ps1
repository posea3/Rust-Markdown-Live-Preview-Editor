#Requires -Version 7.3
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-editor-memory.ps1)
$id='a'*32
$m=@{schema=6;memory_observer_schema=1;run_id=$id;pid=123;process_creation_100ns='100';stopwatch_frequency=10000;samples=1;warmups=0;role='total';action='edit'}
$p=@{run_id=$id;pid=123;status='completed';exit_code=0;done=$true;elapsed_ms=10000;max_working_set_bytes=1500000000;observed_peak_working_set_bytes=4000}
$native=@();$frames=@();$memory=@('memory_schema,run_id,pid,process_creation_100ns,seq,point,kind,sample,stage,qpc_begin,qpc_end,working_set_bytes,private_bytes,peak_working_set_bytes')
$roots=@(@('startup',0,'startup'),@('control',0,'control_empty'),@('control',1,'control_busy'),@('control',2,'control_sleep'),@('sample',0,'edit_total'))
for($i=0;$i-lt $roots.Count;$i++){
 $seq=$i+1;$r=$roots[$i];$start=2000+2000*$i;$end=$start+1000
 foreach($point in 'begin','end'){
  $tick=if($point-ceq 'begin'){$start}else{$end}
  $native+=@([pscustomobject]@{record=$point;run_id=$id;seq=$seq;parent=0;kind=$r[0];sample=$r[1];stage=$r[2];observer_tick=$tick})
  $memory+=@("1,$id,123,100,$seq,$point,$($r[0]),$($r[1]),$($r[2]),$($tick+10),$($tick+20),1000,900,2000")
 }
 if($r[0]-cne 'control'){
  $frames+=@([pscustomobject]@{run_id=$id;record='frame';kind=$r[0];sample=$r[1]})
  $memory+=@("1,$id,123,100,$seq,frame,$($r[0]),$($r[1]),$($r[2]),$($end+30),$($end+40),1100,950,2100")
  if($r[0]-cne 'startup'){
   $frames+=@([pscustomobject]@{run_id=$id;record='reset';kind=$r[0];sample=$r[1]})
   $memory+=@("1,$id,123,100,$seq,reset,$($r[0]),$($r[1]),$($r[2]),$($end+50),$($end+60),900,800,2100")
  }
 }
}
# Peak remains at the earlier observed high-water mark; working/private may fall.
for($i=1;$i-lt $memory.Count;$i++){if($i-gt 3){$c=$memory[$i]-split ',';$c[13]='2100';$memory[$i]=$c-join ','}}
$rows=@(Read-Phase8EditorMemoryRecords $memory $m $native $frames $p)
if($rows.Count-ne 13-or @($rows|Where-Object point -CEQ reset).Count-ne 1){throw 'Memory root/frame/reset coverage differs'};$cases=1
foreach($fault in 'missing','extra','duplicate','order','columns','version','run','pid','creation','seq','point','kind','sample','stage','before-cpu','overlap','after-next','negative','leading-zero','overflow','working-zero','private-zero','peak-below-working','peak-decrease','peak-after-process','guard','query-negative','query-overrun','frame-proof','metadata-version','metadata-type','process-pid','process-run','process-failure','process-done','samples'){
 $ll=@($memory);$mm=$m.Clone();$pp=$p.Clone();$ff=@($frames|ForEach-Object {$_.PSObject.Copy()})
 $c=$ll[1]-split ','
 switch($fault){
  missing{$ll=$ll[0..($ll.Count-2)]}
  extra{$ll+=@($ll[-1])}
  duplicate{$ll[2]=$ll[1]}
  order{$temp=$ll[1];$ll[1]=$ll[2];$ll[2]=$temp}
  columns{$ll[0]+=',extra'}
  version{$c[0]='2'}run{$c[1]='b'*32}pid{$c[2]='124'}creation{$c[3]='101'}seq{$c[4]='2'}point{$c[5]='reset'}kind{$c[6]='sample'}sample{$c[7]='1'}stage{$c[8]='edit_total'}
  'before-cpu'{$c[9]='1999'}overlap{$r=$ll[2]-split ',';$r[9]='2019';$ll[2]=$r-join ','}'after-next'{$c[10]='3001'}negative{$c[11]='-1'}'leading-zero'{$c[11]='01000'}overflow{$c[12]='9223372036854775808'}'working-zero'{$c[11]='0'}'private-zero'{$c[12]='0'}'peak-below-working'{$c[13]='999'}'peak-decrease'{$r=$ll[4]-split ',';$r[13]='2000';$ll[4]=$r-join ','}'peak-after-process'{$pp.observed_peak_working_set_bytes=1900}guard{$c[11]='1500000001';$c[13]='1500000001';$pp.observed_peak_working_set_bytes=1500000001}'query-negative'{$c[10]='2009'}'query-overrun'{$c[10]='200000'}'frame-proof'{$ff[0].kind='sample'}'metadata-version'{$mm.memory_observer_schema=2}'metadata-type'{$mm.memory_observer_schema='1'}'process-pid'{$pp.pid=124}'process-run'{$pp.run_id='b'*32}'process-failure'{$pp.status='failed'}'process-done'{$pp.done=$false}samples{$mm.samples=2}
 }
 if($fault-cin @('version','run','pid','creation','seq','point','kind','sample','stage','before-cpu','after-next','negative','leading-zero','overflow','working-zero','private-zero','peak-below-working','guard','query-negative','query-overrun')){$ll[1]=$c-join ','}
 $bad=$false;try{$null=Read-Phase8EditorMemoryRecords $ll $mm $native $ff $pp}catch{$bad=$true}
 if(-not $bad){throw "Accepted memory record $fault"};$cases++
}
"PASS:$cases memory identity/order/bookend/guard/frame cases"
$text=($memory-join "`n")+"`n"
$framed=@(Read-Phase8EditorMemoryText $text $m $native $frames $p)
if($framed.Count-ne 13){throw 'Framed memory rows differ'}
foreach($broken in $text.TrimEnd("`n"),($text+"`n"),($text.Replace("`n","`r"))){$bad=$false;try{$null=Read-Phase8EditorMemoryText $broken $m $native $frames $p}catch{$bad=$true};if(-not $bad){throw 'Accepted torn/blank/CR-only memory framing'}}
'PASS:4 confirmed memory text framing cases'
