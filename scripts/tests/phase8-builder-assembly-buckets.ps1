#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-builder-assembly.ps1)
$s=@('0x1 "consumer_native" "consumer_native::mdedit_stack_build_work" "work.rs" 1','0x2 "consumer_native" "mdedit_markdown::pulldown::node_from_tag" "tag.rs" 1','0x3 "consumer_native" "mdedit_markdown::syntax::impl$0::with_metadata" "syntax.rs" 1','0x4 "consumer_native" "mdedit_markdown::pulldown::buffered::Children::finish_policy" "child.rs" 1','0x5 "ntdll" "RtlAllocateHeap" "" 0')
$c=@('1.0','0x5 1.0');$st=@('0.6 0x5 0x3 0x2 0x1','0.3 0x5 0x4 0x1','0.1 0x5 0x1')
$r=Get-Phase8BuilderAssemblyBuckets $s $c $st
if($r.metadata_backing-ne 0.6D-or $r.child_finish-ne 0.3D-or $r.other-ne 0.1D-or $r.tag_node-ne 0){throw 'Nearest ancestor partition differs'};$cases=1
$ss=@($s);$ss[2]=$ss[2].Replace('"consumer_native"','"foreign"');$r=Get-Phase8BuilderAssemblyBuckets $ss $c $st
if($r.metadata_backing-ne 0-or $r.tag_node-ne 0.6D){throw 'Foreign module claimed project metadata'};$cases++
$r=Get-Phase8BuilderAssemblyBuckets $s $c @('1.0 0x5 0x1 0x3')
if($r.other-ne 1.0D-or $r.metadata_backing-ne 0){throw 'Caller above work tag claimed metadata'};$cases++
foreach($g in 'diagnosis-native','diagnosis-requests','cpu','controls','diagnostics','requests','native'){
 $n=@{'diagnosis-native'=4;'diagnosis-requests'=9;cpu=48;controls=14;diagnostics=36;requests=18;native=4}[$g];$rows=@(Get-Phase8BuilderAssemblySchedule $g)
 if($rows.Count-ne $n-or @($rows.directory|Sort-Object -Unique).Count-ne $n){throw 'Assembly schedule coverage differs'};$cases++
}
"PASS: $cases native nearest-project-family/other/schedule cases"
