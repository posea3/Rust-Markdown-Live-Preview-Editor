#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-growth-copy.ps1)
function Fixture {
 $s=@(Get-Phase8GrowthCopySchedule cpu);$r=@{}
 foreach($row in $s){$b=$row.variant-ceq 'candidate';$r[$row.directory]=[pscustomobject]@{fixture=$row.fixture;route=$row.route;mode='cpu';iterations=$row.iterations;warmups=1;syntax_digest='123';user_ns=$(if($b){650}else{800});kernel_ns=$(if($b){250}else{200});process_ns=$(if($b){900}else{1000});work_wall_ns=1200;collector_elapsed_ns=2000;observed_peak_working_set_bytes=4096}}
 @($s,$r)
}
$s,$r=Fixture;$v=Get-Phase8GrowthCopyCpuComparison $s $r
if(-not $v.accepted-or $v.gates.Count-ne 4-or $v.deltas.Count-ne 72-or @($v.increases|Where-Object metric -CEQ kernel_ns).Count-ne 12){throw 'CPU gate/increase disclosure differs'};$cases=1
foreach($fault in 'missing','duplicate','order','work','proof','total'){
 $s,$r=Fixture
 switch($fault){missing{$r.Remove($s[-1].directory)}duplicate{$s[-1].directory=$s[0].directory}order{$s[0].variant='candidate'}work{$r[$s[0].directory].iterations=1}proof{$r[$s[0].directory].syntax_digest='456'}total{$r[$s[0].directory].process_ns=999}}
 $failed=$false;try{Get-Phase8GrowthCopyCpuComparison $s $r|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted $fault"};$cases++
}
foreach($fault in 'one-size','below-three','one-cycle','constructor-regression'){
 $s,$r=Fixture
 foreach($row in $s|Where-Object variant -CEQ candidate){
  if(($fault-ceq 'one-size'-and $row.fixture-ceq 'mixed-10mb')-or ($fault-ceq 'below-three'-and $row.route-ceq 'parse')-or ($fault-ceq 'one-cycle'-and $row.cycle-ne 1)){$r[$row.directory].user_ns=730;$r[$row.directory].kernel_ns=250;$r[$row.directory].process_ns=980}
  if($fault-ceq 'constructor-regression'-and $row.route-ceq 'constructor'){$r[$row.directory].user_ns=800;$r[$row.directory].kernel_ns=250;$r[$row.directory].process_ns=1050}
 }
 if((Get-Phase8GrowthCopyCpuComparison $s $r).accepted){throw "Accepted $fault"};$cases++
}
"PASS: $cases growth/copy CPU gate/order/proof/positive-cost cases"
