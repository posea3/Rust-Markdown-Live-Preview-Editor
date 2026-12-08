#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-cpu.ps1)
function Fixture {
 $s=@(Get-Phase8StackCpuSchedule);$r=@{}
 foreach($row in $s){$b=$row.variant-ceq 'pr42';$r[$row.directory]=[pscustomobject]@{fixture=$row.fixture;route='parse';mode='cpu';iterations=16;warmups=1;syntax_digest='123';user_ns=$(if($b){650}else{800});kernel_ns=$(if($b){250}else{200});process_ns=$(if($b){900}else{1000});work_wall_ns=1200;collector_elapsed_ns=2000;observed_peak_working_set_bytes=4096}}
 @($s,$r)
}
$s,$r=Fixture;$v=Get-Phase8StackCpuComparison $s $r
if(-not $v.cpu_accepted-or $v.deltas.Count-ne 36-or @($v.increases|Where-Object metric -CEQ kernel_ns).Count-ne 6){throw 'CPU gate/increase disclosure differs'};$cases=1
foreach($fault in 'missing','duplicate','order','work','proof','total'){
 $s,$r=Fixture
 switch($fault){missing{$r.Remove($s[-1].directory)}duplicate{$s[-1].directory=$s[0].directory}order{$s[0].variant='pr42'}work{$r[$s[0].directory].iterations=1}proof{$r[$s[0].directory].syntax_digest='456'}total{$r[$s[0].directory].process_ns=999}}
 $failed=$false;try{Get-Phase8StackCpuComparison $s $r|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted $fault"};$cases++
}
foreach($fault in 'one-size','below-three','one-cycle'){
 $s,$r=Fixture
 foreach($row in $s|Where-Object variant -CEQ pr42){
  if(($fault-ceq 'one-size'-and $row.fixture-ceq 'mixed-10mb')-or $fault-ceq 'below-three'-or ($fault-ceq 'one-cycle'-and $row.cycle-ne 1)){$r[$row.directory].user_ns=730;$r[$row.directory].kernel_ns=250;$r[$row.directory].process_ns=980}
 }
 if((Get-Phase8StackCpuComparison $s $r).cpu_accepted){throw "Accepted $fault"};$cases++
}
"PASS: $cases CPU acceptance/order/proof/positive-cost cases"
