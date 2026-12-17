#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-editor-memory-run.ps1)
$m=@{run_id=('a'*32);pid=123;process_creation_100ns='100'};$p=@{process_exit_100ns='200'}
$io=@{schema=1;run_id=$m.run_id;pid=123;process_creation_100ns='100';process_exit_100ns='200';stdout_complete=$true;stderr_complete=$true;exit_available=$true;exit_code=0;error='';stdout_sha256=('A'*64);stderr_sha256=('B'*64)}
$h=@{stdout=('A'*64);stderr=('B'*64)}
Assert-Phase8EditorMemoryRunner $io $m $p $h;$cases=1
foreach($fault in 'schema','schema-type','run','empty-run','pid','creation','exit-time','stdout-incomplete','stderr-incomplete','stream-type','no-exit','exit-code','error','stdout-hash','stderr-hash','missing-hash'){
 $r=$io.Clone();$hashes=$h.Clone()
 switch($fault){schema{$r.schema=2}'schema-type'{$r.schema='1'}run{$r.run_id='b'*32}'empty-run'{$r.run_id=''}pid{$r.pid=124}creation{$r.process_creation_100ns='101'}'exit-time'{$r.process_exit_100ns='201'}'stdout-incomplete'{$r.stdout_complete=$false}'stderr-incomplete'{$r.stderr_complete=$false}'stream-type'{$r.stdout_complete='true'}'no-exit'{$r.exit_available=$false}'exit-code'{$r.exit_code=1}error{$r.error='drain deadline'}'stdout-hash'{$hashes.stdout='C'*64}'stderr-hash'{$hashes.stderr='C'*64}'missing-hash'{$r.Remove('stderr_sha256')}}
 $bad=$false;try{Assert-Phase8EditorMemoryRunner $r $m $p $hashes}catch{$bad=$true};if(-not $bad){throw "Accepted runner $fault"};$cases++
}
"PASS:$cases editor completed-stream/lifetime cases"
