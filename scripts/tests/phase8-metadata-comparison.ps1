#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-metadata-comparison.ps1)
$schedule=@(Get-Phase8MetadataSchedule direct);$results=@{}
foreach($s in $schedule){
 $shape=Get-Phase8MetadataShape $s.fixture;$op=Get-Phase8LeafStringOperationProfile $s.fixture;$f=Get-Phase8OwnedPayloadFixture $s.fixture;$n=[decimal]$shape.metadata_count*$s.iterations
 $cpu=if($s.variant-ceq'baseline'){100D}else{90D}
 $results[$s.directory]=[pscustomobject]@{fixture=$s.fixture;route=$s.route;variant=$s.variant;iterations=$s.iterations;warmups=1;mode='cpu';policy='optimized';operation_count=$n;profile_operation_count=$n;metadata_fingerprint=$shape.assemble_digest;metadata_source_fingerprint=$shape.metadata_fingerprint;syntax_digest='456';event_proof="36254,$($op.events),$($op.ends),$($op.digest)";user_ns=$cpu;kernel_ns=0D;process_ns=$cpu;work_wall_ns=($cpu*2);collector_elapsed_ns=300D;observed_peak_working_set_bytes=1000D;process_ns_per_operation=($cpu/$n);work_wall_ns_per_operation=($cpu*2/$n)}
}
$d=@(Get-Phase8MetadataDirectComparison $schedule $results)
if($d.Count-ne96-or @($d|Where-Object metric -CEQ process_ns).Count-ne12-or @($d|Where-Object {($_.metric-ceq'process_ns')-and $_.percent-ne-10}).Count){throw 'Metadata ABBA arithmetic differs'};$cases=1
foreach($fault in 'missing','schedule','variant','route','batch','count','fingerprint','source-fingerprint','event-proof','syntax','cpu-sum','normalized','warmups','mode','negative'){
 $r=@{};foreach($key in $results.Keys){$r[$key]=$results[$key].PSObject.Copy()};$s=@($schedule|ForEach-Object {$_.PSObject.Copy()});$key=$s[0].directory
 switch($fault){missing{$r.Remove($key)}schedule{$s[0].cycle=2}variant{$r[$key].variant='candidate'}route{$r[$key].route='parse'}batch{$r[$key].iterations=1}count{$r[$key].operation_count=1}fingerprint{$r[$key].metadata_fingerprint='0'}'source-fingerprint'{$r[$key].metadata_source_fingerprint='0'}'event-proof'{$r[$key].event_proof='wrong'}syntax{$r[$key].syntax_digest='457'}'cpu-sum'{$r[$key].kernel_ns=1}normalized{$r[$key].process_ns_per_operation=1}warmups{$r[$key].warmups=0}mode{$r[$key].mode='allocation'}negative{$r[$key].work_wall_ns=-1}}
 $bad=$false;try{$null=Get-Phase8MetadataDirectComparison $s $r}catch{$bad=$true};if(-not$bad){throw "Accepted metadata direct $fault"};$cases++
}
$schedule=@(Get-Phase8MetadataSchedule requests);$results=@{}
foreach($s in $schedule){
 $shape=Get-Phase8MetadataShape $s.fixture;$op=Get-Phase8LeafStringOperationProfile $s.fixture
 $metrics=@(foreach($scope in 'assemble','transfer','clone','drop'){[pscustomobject]@{scope=$scope;operations=[decimal]$shape.metadata_count;allocations=0D;deallocations=0D;reallocations=0D;bytes_allocated=0D;bytes_deallocated=0D;bytes_reallocated=0D}})
 $results[$s.directory]=[pscustomobject]@{fixture=$s.fixture;route='all';variant=$s.variant;iterations=1;warmups=0;mode='allocation';policy='optimized';operation_count=[decimal]$shape.metadata_count;profile_operation_count=([decimal]$shape.metadata_count*4);metadata_fingerprint=$shape.metadata_fingerprint;metadata_source_fingerprint=$shape.metadata_fingerprint;syntax_digest='456';event_proof="36254,$($op.events),$($op.ends),$($op.digest)";metrics=$metrics;process_ns_per_operation=$null;work_wall_ns_per_operation=$null}
}
$d=@(Get-Phase8MetadataRequestComparison $schedule $results)
if($d.Count-ne288-or @($d|Where-Object delta -NE 0).Count){throw 'Metadata scope delta arithmetic differs'};$cases++
foreach($fault in 'missing','schedule','variant','mode','warmups','count','source','event','syntax','scopes','scope-order','negative','operations','aggregate-rate'){
 $r=@{};foreach($key in $results.Keys){$r[$key]=($results[$key]|ConvertTo-Json -Depth 8|ConvertFrom-Json)};$s=@($schedule|ForEach-Object {$_.PSObject.Copy()});$key=$s[0].directory
 switch($fault){missing{$r.Remove($key)}schedule{$s[0].cycle=1}variant{$r[$key].variant='candidate'}mode{$r[$key].mode='cpu'}warmups{$r[$key].warmups=1}count{$r[$key].profile_operation_count=1}source{$r[$key].metadata_source_fingerprint='0'}event{$r[$key].event_proof='wrong'}syntax{$r[$key].syntax_digest='457'}scopes{$r[$key].metrics=@($r[$key].metrics[0])}'scope-order'{$r[$key].metrics[0].scope='drop'}negative{$r[$key].metrics[0].allocations=-1}operations{$r[$key].metrics[0].operations=1}'aggregate-rate'{$r[$key].process_ns_per_operation=1}}
 $bad=$false;try{$null=Get-Phase8MetadataRequestComparison $s $r}catch{$bad=$true};if(-not$bad){throw "Accepted metadata request $fault"};$cases++
}
"PASS: $cases metadata ABBA/scope/order/work/proof/arithmetic comparison cases"
