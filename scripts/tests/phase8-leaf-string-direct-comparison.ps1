#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-leaf-string-comparison.ps1)
$schedule=@(Get-Phase8LeafStringSchedule leaf-cpu);$results=@{}
foreach($s in $schedule){
 $shape=Get-Phase8LeafStringShape $s.fixture;$op=Get-Phase8LeafStringOperationProfile $s.fixture;$n=[decimal]$shape.leaves*$s.iterations
 $cpu=if($s.variant-ceq 'baseline'){100D}else{90D};$wall=$cpu*2
  $results[$s.directory]=[pscustomobject]@{fixture=$s.fixture;route=$s.route;variant=$s.variant;iterations=$s.iterations;warmups=1;mode='cpu';batch_size=$s.iterations;leaf_count=$n;leaf_digest=$(if($s.route-ceq 'string'){$shape.batch_digest}else{$shape.metadata_digest});syntax_digest='456';event_proof="36254,$($op.events),$($op.ends),$($op.digest)";user_ns=$cpu;kernel_ns=0D;process_ns=$cpu;work_wall_ns=$wall;collector_elapsed_ns=300D;observed_peak_working_set_bytes=1000D;process_ns_per_leaf=($cpu/$n);work_wall_ns_per_leaf=($wall/$n);source_borrowed=([decimal]$shape.borrowed*$s.iterations);source_inlined=([decimal]$shape.inlined*$s.iterations);source_boxed=([decimal]$shape.boxed*$s.iterations);source_leaf_bytes=([decimal]$shape.bytes*$s.iterations)}
}
$d=@(Get-Phase8LeafStringCpuComparison $schedule $results)
if($d.Count-ne 144-or @($d|Where-Object metric -CEQ process_ns).Count-ne 18-or @($d|Where-Object {($_.metric-ceq 'process_ns')-and $_.percent-ne -10}).Count){throw 'ABBA direct CPU arithmetic differs'};$cases=1
foreach($fault in 'missing','schedule','variant','route','batch','leaf-count','leaf-digest','source-class','event-proof','syntax','cpu-sum','normalized'){
 $r=@{};foreach($key in $results.Keys){$r[$key]=$results[$key].PSObject.Copy()};$s=@($schedule|ForEach-Object {$_.PSObject.Copy()});$key=$s[0].directory
 switch($fault){missing{$r.Remove($key)}schedule{$s[0].cycle=2}variant{$r[$key].variant='candidate'}route{$r[$key].route='parse'}batch{$r[$key].iterations=1}'leaf-count'{$r[$key].leaf_count=1}'leaf-digest'{$r[$key].leaf_digest='0'}'source-class'{$r[$key].source_inlined=1}'event-proof'{$r[$key].event_proof='wrong'}syntax{$r[$key].syntax_digest='457'}'cpu-sum'{$r[$key].kernel_ns=1}normalized{$r[$key].process_ns_per_leaf=1}}
 $bad=$false;try{$null=Get-Phase8LeafStringCpuComparison $s $r}catch{$bad=$true};if(-not $bad){throw "Accepted direct comparison $fault"};$cases++
}
"PASS: $cases direct ABBA/work/source/normalization comparison cases"
