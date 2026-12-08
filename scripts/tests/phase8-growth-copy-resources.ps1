#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-growth-copy.ps1)
function Cases {
 foreach($s in Get-Phase8GrowthCopySchedule diagnostics){
  $allocation=$s.kind-ceq 'parse-allocation'
  $strings=@(0..9|ForEach-Object {,@('STRING','1',$s.directory,[string]$_,'1','1','4','4')})
  $children=@(0..3|ForEach-Object {,@('CHILD','1',$s.directory,[string]$_,'1','1','1','1','0')})
  [pscustomobject]@{fixture=$s.fixture;variant=$s.variant;route=$s.route;mode=$(if($allocation){'allocation'}else{'growth'});iterations=1;warmups=$s.warmups;syntax_digest='123';requests=10;bytes_allocated=100;census=@{head=@('CENSUS','1',$s.directory,'4','1','88','48','88','1','0','0','0','0','0');strings=$strings;children=$children};growth=@('GROWTH','1',$s.directory,'48','128','256','200','2','1','320','6144','12288','1','10','0','5','3');user_ns=1;kernel_ns=1;process_ns=2;work_wall_ns=3;collector_elapsed_ns=4;observed_peak_working_set_bytes=5}
 }
}
$r=@(Cases);if(-not (Get-Phase8GrowthCopyResourceComparison $r).accepted){throw 'Unchanged resources rejected'};$cases=1
foreach($fault in 'bytes','requests','proof','backing','string','child','missing','growth-capacity','growth-nodes','growth-proof','growth-warmup'){
 $r=@(Cases);$b=$r[1];$g=$r[19]
 switch($fault){bytes{$b.bytes_allocated++}requests{$b.requests++}proof{$b.syntax_digest='456'}backing{$b.census.head[5]='176'}string{$b.census.strings[0][7]='8'}child{$b.census.children[0][6]='2'}missing{$r=$r[0..34]}growth-capacity{$g.growth[5]='512'}growth-nodes{$g.growth[6]='201'}growth-proof{$g.syntax_digest='456'}growth-warmup{$g.warmups=1}}
 $failed=$false;try{$v=Get-Phase8GrowthCopyResourceComparison $r;$failed=-not $v.accepted}catch{$failed=$true};if(-not $failed){throw "Accepted $fault"};$cases++
}
"PASS: $cases growth/copy nine-fixture resource/value/backing cases"
