#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-evidence.ps1)
function Cases {
 foreach($s in Get-Phase8StackAllocationSchedule){
  $strings=@(0..9|ForEach-Object {,@('STRING','1',$s.directory,[string]$_,'1','1','4','4')})
  $children=@(0..3|ForEach-Object {,@('CHILD','1',$s.directory,[string]$_,'1','1','1','1','0')})
  [pscustomobject]@{fixture=$s.fixture;variant=$s.variant;mode='allocation';iterations=1;syntax_digest='123';requests=10;bytes_allocated=100;census=@{head=@('CENSUS','1',$s.directory,'4','1','88','48','88','1','0','0','0','0','0');strings=$strings;children=$children};user_ns=1;kernel_ns=1;process_ns=2;work_wall_ns=3;collector_elapsed_ns=4;observed_peak_working_set_bytes=5}
 }
}
$r=@(Cases);if(-not (Get-Phase8StackAllocationComparison $r).accepted){throw 'Unchanged allocation control rejected'};$cases=1
foreach($reduction in 'string','child','box','vector','private'){
 $r=@(Cases);$a=$r[0];$b=$r[1]
 switch($reduction){
  string{$a.census.strings[0][7]='8'}
  child{$a.census.children[0][6]='3'}
  box{$a.census.head[4]='2';$a.census.head[5]='176'}
  vector{$a.census.head[9]='32';$b.census.head[9]='16'}
  private{$a.census.head[13]='32';$b.census.head[13]='16'}
 }
 if(-not (Get-Phase8StackAllocationComparison $r).accepted){throw "Retained $reduction reduction rejected"};$cases++
}
foreach($fault in 'string-fields','string-bytes','child-elements','node-count','depth','offsetting'){
 $r=@(Cases);$a=$r[0];$b=$r[1]
 switch($fault){
  string-fields{$b.census.strings[0][4]='2'}
  string-bytes{$b.census.strings[0][6]='3'}
  child-elements{$b.census.children[0][5]='2'}
  node-count{$b.census.head[3]='5'}
  depth{$b.census.head[8]='2'}
  offsetting{$a.census.strings[0][7]='8';$b.census.strings[1][7]='5'}
 }
 if((Get-Phase8StackAllocationComparison $r).accepted){throw "Semantic/independent-budget $fault accepted"};$cases++
}
foreach($fault in 'bytes','requests','proof','backing','string','child','missing'){
 $r=@(Cases);$b=$r[1]
 switch($fault){bytes{$b.bytes_allocated++}requests{$b.requests++}proof{$b.syntax_digest='456'}backing{$b.census.head[5]='176'}string{$b.census.strings[0][7]='8'}child{$b.census.children[0][6]='2'}missing{$r=$r[0..16]}}
 $failed=$false;try{$v=Get-Phase8StackAllocationComparison $r;$failed=-not $v.accepted}catch{$failed=$true};if(-not $failed){throw "Accepted $fault"};$cases++
}
"PASS: $cases allocation/value/public String/private backing cases"
