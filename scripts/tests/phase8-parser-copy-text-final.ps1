#Requires -Version 7.3
param([ValidateSet('ordinary','binding','envelope','growth','disclosure','all')][string]$Case='all')
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-parser-copy-text-diagnostics.ps1)
$prefix=Join-Path $repo docs/performance/2026-12-06-parser-copy-text
$diag=$prefix+'-diagnostics';$cases=0
if($Case-cin @('all','ordinary')){
 $records=@(foreach($name in 'parser_cpu_profile','mdedit_markdown','mdedit_core','pulldown_cmark'){
  @{reason='compiler-artifact';package_id='path+file:///repo/vendor/pulldown-cmark#0.13.6';target=@{name=$name;kind=@($(if($name-ceq 'parser_cpu_profile'){'example'}else{'lib'}))};profile=@{opt_level='3';test=$false;debug_assertions=$false};features=@();executable=$(if($name-ceq 'parser_cpu_profile'){'C:\frozen\ordinary.exe'}else{$null})}
 })+@(@{reason='build-finished';success=$true})
 $reference=($records|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'pulldown_cmark'}|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable
 $reference.package_id='registry+https://github.com/rust-lang/crates.io-index#pulldown-cmark@0.13.6'
 $records=@($records[0..3])+$reference+$records[-1]
 $null=Get-Phase8ParserCopyOrdinaryArtifact @($records|ForEach-Object {$_|ConvertTo-Json -Depth 7 -Compress});$cases++
 foreach($feature in 'cost-profiling','parse-allocation-profiling','copy-diagnostics'){
  $bad=($records|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable
  @($bad|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'mdedit_markdown'})[0].features=@($feature)
  $failure=$null;try{Get-Phase8ParserCopyOrdinaryArtifact @($bad|ForEach-Object {$_|ConvertTo-Json -Depth 7 -Compress})|Out-Null}catch{$failure=$_.Exception.Message}
  if(-not $failure){throw 'Ordinary CPU kernel accepted work/detail counters'};$cases++
 }
 foreach($fault in 'vendor-missing','reference-missing','duplicate-vendor'){
  $bad=($records|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable
  if($fault-ceq 'vendor-missing'){$bad=@($bad|Where-Object {-not ($_.target.name-ceq 'pulldown_cmark'-and $_.package_id-clike 'path+file:*')})}
  elseif($fault-ceq 'reference-missing'){$bad=@($bad|Where-Object {$_.package_id-cne $reference.package_id})}
  else{$bad=@($bad[0..4])+$bad[3]+$bad[-1]}
  $failure=$null;try{Get-Phase8ParserCopyOrdinaryArtifact @($bad|ForEach-Object {$_|ConvertTo-Json -Depth 8 -Compress})|Out-Null}catch{$failure=$_.Exception.Message}
  if(-not $failure){throw "Ordinary CPU accepted artifact membership fault: $fault"};$cases++
 }
}
if($Case-cin @('all','binding')){
 $own=Join-Path $repo ('target/phase-08-parser-copy-text-costs/final-binding-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $own|Out-Null
 foreach($kind in 'cpu','allocation'){Copy-Item -LiteralPath ($prefix+'-'+$kind) -Destination (Join-Path $own $kind) -Recurse}
 $relative='edit-0-total-optimized/stdout.log';$file=Join-Path $own ('allocation/'+$relative)
 $lines=@(foreach($line in [IO.File]::ReadAllLines($file)){$p=$line-split ',';if($p[0]-ceq 'ROW'-and $p[7]-ceq 'edit_total'){$p[9]=[string]([long]$p[9]-100);$p[10]=[string]([long]$p[10]-100);$p[12]=[string]([long]$p[12]-400);$p[13]=[string]([long]$p[13]-400)};$p-join ','})
 [IO.File]::WriteAllLines($file,$lines);$path=Join-Path $own allocation/raw.manifest.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.files[$relative]=(Get-FileHash $file).Hash;$m|ConvertTo-Json -Depth 8|Set-Content $path
 $failure=$null;try{& ($prefix+'-cpu/audit-evidence.ps1') -CpuDirectory (Join-Path $own cpu) -AllocationDirectory (Join-Path $own allocation) -DiagnosticDirectory $diag|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*raw manifest*'-or (Test-Path (Join-Path $own cpu/pair-complete.json))){throw 'Canonical B accepted same-ID altered savings or left pair authority'};$cases++
}
if($Case-cin @('all','envelope','growth')){
 $dir=Join-Path $diag baseline-kernel-cpu-mixed-10kb-parse
 $m=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
 $lines=[IO.File]::ReadAllLines((Join-Path $dir stdout.log));$cpu=@(Import-Csv (Join-Path $dir cpu.csv));$null=Read-Phase8ParserCopyKernel $lines $m $cpu $p
 if($Case-cin @('all','envelope')){
  foreach($fault in 'process-run','elapsed','cpu','observer','wall','schema','protocol','pid','lifetime'){
   $c=($cpu|ConvertTo-Json)|ConvertFrom-Json -AsHashtable;$a=$m.Clone();$b=$p.Clone();$wire=@($lines)
   switch($fault){process-run{$b.run_id='f'*32}elapsed{$b.elapsed_ms=200000}cpu{$c[1].user_100ns='1000000000'}observer{$c[1].observer_tick=[string]([long]$c[0].observer_tick+1)}wall{$q=$wire[2]-split ',';$q[4]='100000000000';$wire[2]=$q-join ','}schema{$b.schema=2}protocol{$a.protocol=2}pid{$a.pid=0;$b.pid=0;$wire[0]=$wire[0].Replace(',42,',',0,')}lifetime{$b.process_exit_100ns=$b.process_creation_100ns}}
   $failure=$null;try{Read-Phase8ParserCopyKernel $wire $a $c $b|Out-Null}catch{$failure=$_.Exception.Message}
   if(-not $failure){throw "Kernel accepted impossible identity/timing: $fault"};$cases++
  }
 }
 if($Case-cin @('all','growth')){
  $dir=Join-Path $diag baseline-kernel-growth-mixed-1mb-baseline
  $m=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
  $wire=[IO.File]::ReadAllLines((Join-Path $dir stdout.log));$cpu=@(Import-Csv (Join-Path $dir cpu.csv));$null=Read-Phase8ParserCopyKernel $wire $m $cpu $p
  foreach($fault in 'zero-moves','alignment','unavailable-capacity'){
   $bad=@($wire);$g=$bad[3]-split ','
   switch($fault){zero-moves{$g[8]='0';$g[10]='6144'}alignment{$g[10]=[string]([long]$g[10]+1)}unavailable-capacity{$g[8]='1';$g[10]='30720'}}
   $bad[3]=$g-join ',';$failure=$null;try{Read-Phase8ParserCopyKernel $bad $m $cpu $p|Out-Null}catch{$failure=$_.Exception.Message}
   if(-not $failure){throw "Kernel accepted impossible growth relocation: $fault"};$cases++
  }
 }
}
if($Case-cin @('all','disclosure')){
 $rows=@(Get-Phase8ParserCopyTextRegressions $diag)
 foreach($expected in @(@('primary-allocation','mixed-1mb','edit-1-total','process_ns',31250000),@('primary-cpu','mixed-10kb','control-10kb','wall_ns',173300),@('kernel-growth','mixed-100kb','batch1','observed_peak_working_set_bytes',819200))){
  $match=@($rows|Where-Object {$_.mode-ceq $expected[0]-and $_.fixture-ceq $expected[1]-and $_.stage-ceq $expected[2]-and $_.metric-ceq $expected[3]-and [decimal]$_.delta-eq $expected[4]})
  if($match.Count-ne 1){throw "Missing measured regression disclosure: $($expected-join '/')"};$cases++
 }
}
"PASS: $cases parser copy final review $Case cases"
