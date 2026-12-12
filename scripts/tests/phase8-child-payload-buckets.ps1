#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-child-payload.ps1)
$s=@('0x1 "consumer_native" "consumer_native::mdedit_stack_build_work" "work.rs" 1','0x2 "consumer_native" "mdedit_markdown::pulldown::leaf_payload_metadata" "leaf.rs" 1','0x3 "consumer_native" "mdedit_markdown::syntax::impl$0::with_metadata" "syntax.rs" 1','0x4 "consumer_native" "mdedit_markdown::pulldown::buffered::finish_vec_allocate" "child.rs" 1','0x5 "ntdll" "RtlAllocateHeap" "" 0')
$c=@('1.0','0x5 1.0');$st=@('0.6 0x5 0x3 0x2 0x1','0.3 0x5 0x4 0x1','0.1 0x5 0x1')
$r=Get-Phase8ChildPayloadBuckets $s $c $st
if($r.leaf_metadata-ne 0.6D-or $r.child_vec_allocate-ne 0.3D-or $r.other-ne 0.1D-or $r.metadata_other-ne 0){throw 'Contextual nearest ancestor partition differs'};$cases=1
$ss=@($s);$ss[1]=$ss[1].Replace('"consumer_native"','"foreign"');$r=Get-Phase8ChildPayloadBuckets $ss $c $st
if($r.leaf_metadata-ne 0-or $r.metadata_other-ne 0.6D){throw 'Foreign ancestor claimed leaf context'};$cases++
$r=Get-Phase8ChildPayloadBuckets $s $c @('1.0 0x5 0x1 0x3 0x2')
if($r.other-ne 1.0D-or $r.leaf_metadata-ne 0){throw 'Caller above tag claimed leaf metadata'};$cases++
foreach($g in 'diagnosis-native','diagnosis-requests','cpu','controls','diagnostics','requests','native'){
 $n=@{'diagnosis-native'=6;'diagnosis-requests'=9;cpu=48;controls=14;diagnostics=36;requests=18;native=6}[$g];$rows=@(Get-Phase8ChildPayloadSchedule $g)
 if($rows.Count-ne $n-or @($rows.directory|Sort-Object -Unique).Count-ne $n){throw 'Child payload schedule differs'};$cases++
}
if((Get-Phase8ChildPayloadBatch metadata-dense build)-ne 8){throw 'Dense batch differs'};$cases++
foreach($k in 'native','native-control','child-requests'){
 $features=@(Get-Phase8ChildPayloadFeatures $k);if($k-ceq 'native'-and ($features-ccontains 'child-payload-profiling'-or $features-cnotcontains 'child-payload-stack-labels')){throw 'Native counter separation failed'}
 if($k-ceq 'child-requests'-and ($features-ccontains 'child-payload-stack-labels'-or $features-cnotcontains 'child-payload-profiling')){throw 'Request label separation failed'};$cases++
}
"PASS: $cases native partition/context/module/schedule/feature/batch cases"
