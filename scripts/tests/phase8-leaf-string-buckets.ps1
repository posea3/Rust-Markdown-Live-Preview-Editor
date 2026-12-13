#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-leaf-string.ps1)
$symbols=@('0x1 "consumer_native" "consumer_native::mdedit_stack_build_work" "work.rs" 1','0x2 "consumer_native" "mdedit_markdown::pulldown::leaf_string::leaf_string_borrowed" "leaf.rs" 1','0x3 "consumer_native" "mdedit_markdown::pulldown::leaf_string::leaf_string_inlined" "leaf.rs" 1','0x4 "consumer_native" "mdedit_markdown::pulldown::leaf_string::leaf_string_boxed" "leaf.rs" 1','0x5 "ntdll" "RtlAllocateHeap" "" 0')
$counts=@('1.0','0x5 1.0');$stacks=@('0.6 0x5 0x2 0x1','0.3 0x5 0x4 0x1','0.1 0x5 0x1')
$r=Get-Phase8LeafStringBuckets $symbols $counts $stacks
if($r.leaf_string_borrowed-ne 0.6D-or $r.leaf_string_boxed-ne 0.3D-or $r.other-ne 0.1D-or $r.leaf_string_inlined-ne 0){throw 'Disjoint String kinds differ'};$cases=1
$ss=@($symbols);$ss[1]=$ss[1].Replace('"consumer_native"','"foreign"');$r=Get-Phase8LeafStringBuckets $ss $counts $stacks
if($r.other-ne 0.7D-or $r.leaf_string_boxed-ne 0.3D){throw 'Foreign String symbol claimed work'};$cases++
$r=Get-Phase8LeafStringBuckets $symbols $counts @('1.0 0x5 0x1 0x2')
if($r.other-ne 1.0D){throw 'String caller above tag claimed work'};$cases++
foreach($group in 'diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu','cpu','controls','diagnostics','requests','leaf-cpu','native'){
 $n=@{'diagnosis-native'=6;'diagnosis-requests'=9;'diagnosis-leaf-cpu'=6;cpu=48;controls=14;diagnostics=36;requests=18;'leaf-cpu'=72;native=6}[$group];$s=@(Get-Phase8LeafStringSchedule $group)
 if($s.Count-ne $n-or @($s.directory|Sort-Object -Unique).Count-ne $n){throw 'Frozen group schedule differs'};$cases++
}
$b=@{leaf_string_borrowed=0.5D;leaf_string_inlined=0D;leaf_string_boxed=0D}
Assert-Phase8LeafStringCoverage @{fixture='metadata-dense';kind='native'} ([pscustomobject]$b);$cases++
foreach($fault in 'inlined','boxed','missing'){
 $bb=$b.Clone();if($fault-ceq 'missing'){$bb.leaf_string_borrowed=0D}else{$bb['leaf_string_'+$fault]=0.1D}
 $bad=$false;try{Assert-Phase8LeafStringCoverage @{fixture='metadata-dense';kind='native'} ([pscustomobject]$bb)}catch{$bad=$true};if(-not $bad){throw "Accepted impossible/missing label $fault"};$cases++
}
"PASS: $cases String bucket/context and group coverage cases"
