#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-secondpass.ps1)
function Fixture {
 $s=@(Get-Phase8SecondpassSchedule cpu);$r=@{}
 foreach($row in $s){$b=$row.variant-ceq 'candidate';$r[$row.directory]=[pscustomobject]@{fixture=$row.fixture;route=$row.route;mode='cpu';iterations=$row.iterations;warmups=1;syntax_digest='123';user_ns=$(if($b){650}else{800});kernel_ns=$(if($b){250}else{200});process_ns=$(if($b){900}else{1000});work_wall_ns=1200;collector_elapsed_ns=2000;observed_peak_working_set_bytes=4096;event_proof=[pscustomobject]@{options='36254';events=10;ends=2;digest='456';access=$null}}}
 @($s,$r)
}
$s,$r=Fixture;$v=Get-Phase8SecondpassCpuComparison $s $r
if(-not $v.accepted-or $v.gates.Count-ne 4-or $v.deltas.Count-ne 72-or @($v.increases|Where-Object metric -CEQ kernel_ns).Count-ne 12){throw 'CPU gate/increase disclosure differs'};$cases=1
foreach($fault in 'kind','events','diagnostic','missing','order'){
 $s,$r=Fixture
 switch($fault){kind{$s[0].kind='access'}events{$r[$s[0].directory].event_proof.digest='999'}diagnostic{$r[$s[0].directory].event_proof.access=@{total_shared=1}}missing{$r.Remove($s[-1].directory)}order{$s[0].variant='candidate'}}
 $failed=$false;try{Get-Phase8SecondpassCpuComparison $s $r|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted malformed $fault"};$cases++
}
foreach($fault in 'one-size','below-three','one-cycle','constructor-regression'){
 $s,$r=Fixture
 foreach($row in $s|Where-Object variant -CEQ candidate){
  if(($fault-ceq 'one-size'-and $row.fixture-ceq 'mixed-10mb')-or ($fault-ceq 'below-three'-and $row.route-ceq 'parse')-or ($fault-ceq 'one-cycle'-and $row.cycle-ne 1)){$r[$row.directory].user_ns=730;$r[$row.directory].kernel_ns=250;$r[$row.directory].process_ns=980}
  if($fault-ceq 'constructor-regression'-and $row.route-ceq 'constructor'){$r[$row.directory].user_ns=800;$r[$row.directory].kernel_ns=250;$r[$row.directory].process_ns=1050}
 }
 if((Get-Phase8SecondpassCpuComparison $s $r).accepted){throw "Accepted $fault"};$cases++
}
"PASS: $cases second-pass ordinary CPU/diagnostic exclusion/fixed gate cases"
