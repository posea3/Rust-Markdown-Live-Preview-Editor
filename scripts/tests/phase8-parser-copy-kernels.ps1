#Requires -Version 7.3
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-parser-copy-kernels.ps1)
$id='0123456789abcdef0123456789abcdef'
$capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=42;fixture='mixed-10kb';route='parse';policy='baseline';iterations=8;mode='cpu'}
$lines=@("COPY,1,$id,42,mixed-10kb,parse,baseline,8,1,10000,13394546266712931192,0,0","READY,1,$id","END,1,$id,8,1000000,0,0,0,0,0,0,13394546266712931192","PROOF,1,$id,13394546266712931192,123456789,10000","DONE,1,$id")
$cpu=@(@{point='READY';run_id=$id;user_100ns=0;kernel_100ns=0;observer_tick=100},@{point='END';run_id=$id;user_100ns=156250;kernel_100ns=0;observer_tick=10100})
$process=@{schema=1;run_id=$id;elapsed_ms=10;logical_processors=4;status='completed';exit_code=0;done=$true;pid=42;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;observed_peak_working_set_bytes=10000000;stopwatch_frequency=10000000;process_creation_100ns='100';process_exit_100ns='200'}
$null=Read-Phase8ParserCopyKernel $lines $capture $cpu $process;$cases=1
foreach($fault in 'run','fixture','counter','growth-feature','truncated','proof','cpu-order','cpu-run','outcome','guard'){
 $bad=@($lines);$m=$capture.Clone();$c=($cpu|ConvertTo-Json)|ConvertFrom-Json -AsHashtable;$p=$process.Clone()
 switch($fault){run{$bad[0]=$bad[0].Replace($id,('f'*32))}fixture{$bad[0]=$bad[0].Replace('10000,133945','10001,133945')}counter{$bad[0]=$bad[0].Substring(0,$bad[0].Length-3)+'1,0'}growth-feature{$bad[0]=$bad[0].Substring(0,$bad[0].Length-3)+'0,1'}truncated{$bad=$bad[0..3]}proof{$bad[3]=$bad[3].Replace('123456789','invalid')}cpu-order{$c[1].user_100ns=-1}cpu-run{$c[1].run_id='f'*32}outcome{$p.status='timeout'}guard{$p.timeout_seconds=91}}
 $failure=$null;try{Read-Phase8ParserCopyKernel $bad $m $c $p|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Parser copy*'){throw "Parser copy malformed kernel accepted: $fault / $failure"};$cases++
}
$gcap=$capture.Clone();$gcap.mode='growth';$gcap.route='growth';$gcap.iterations=1
$growth=@("COPY,1,$id,42,mixed-10kb,growth,baseline,1,0,10000,13394546266712931192,0,1","READY,1,$id","END,1,$id,1,1000000,0,0,0,0,0,0,13394546266712931192","GROWTH,1,$id,48,128,3072,2753,9,0,6848,0,147456,100,1000,0",$lines[3],$lines[4])
$null=Read-Phase8ParserCopyKernel $growth $gcap $cpu $process;$cases++
foreach($fault in 'overflow','relocation','capacity'){
 $bad=@($growth);$p=$bad[3]-split ','
 switch($fault){overflow{$p[14]='1'}relocation{$p[10]='328705'}capacity{$p[11]='147457'}}
 $bad[3]=$p-join ',';$failure=$null;try{Read-Phase8ParserCopyKernel $bad $gcap $cpu $process|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Parser copy*'){throw "Parser copy invalid growth accepted: $fault"};$cases++
}
foreach($mode in 'cpu','allocation','growth'){
 $root=switch($mode){cpu{@('parser-copy-profiling')}allocation{@('allocation-profiling','parser-copy-profiling')}growth{@('parser-copy-diagnostics','parser-copy-profiling')}}
 $deps=@{parser_copy_profile=$root;mdedit_core=@();mdedit_markdown=@('cost-profiling');pulldown_cmark=@('mdedit-storage-profiling')}
 if($mode-ceq 'growth'){$deps.mdedit_markdown+=@('copy-diagnostics');$deps.pulldown_cmark+=@('mdedit-copy-profiling')}
 $records=@(foreach($name in $deps.Keys){@{reason='compiler-artifact';target=@{name=$name;kind=@($(if($name-ceq 'parser_copy_profile'){'example'}else{'lib'}))};profile=@{opt_level='3';test=$false;debug_assertions=$false};features=@($deps[$name]);executable=$(if($name-ceq 'parser_copy_profile'){'C:\frozen\kernel.exe'}else{$null})}})+@(@{reason='build-finished';success=$true})
 $wire=@($records|ForEach-Object {$_|ConvertTo-Json -Depth 6 -Compress});$null=Get-Phase8ParserCopyKernelArtifact $wire $mode;$cases++
 foreach($fault in 'kind','profiling-feature','completion'){
  $bad=($records|ConvertTo-Json -Depth 7)|ConvertFrom-Json -AsHashtable
  $target=@($bad|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'pulldown_cmark'})[0]
  switch($fault){kind{$target.target.kind=@('bin')}profiling-feature{$target.features+=@('mdedit-profiling')}completion{$bad=$bad[0..($bad.Count-2)]}}
  $failure=$null;try{Get-Phase8ParserCopyKernelArtifact @($bad|ForEach-Object {$_|ConvertTo-Json -Depth 6 -Compress}) $mode|Out-Null}catch{$failure=$_.Exception.Message}
  if(-not $failure-or $failure-notlike '*Parser copy*'){throw "Parser copy invalid kernel build accepted: $mode/$fault"};$cases++
 }
}
"PASS: $cases parser copy kernel identity/feature/framing/CPU/outcome/growth cases"
