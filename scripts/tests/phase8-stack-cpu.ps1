#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-cpu.ps1)
$schedule=@(Get-Phase8StackCpuSchedule)
if($schedule.Count-ne 24-or ($schedule.variant-join ',')-cne ((@('pre42','pr42','pr42','pre42')*6)-join ',')){throw 'ABBA schedule/order differs'};$cases=1
if(@($schedule|Where-Object {$_.iterations-ne 16-or $_.warmups-ne 1}).Count){throw 'ABBA work differs'};$cases++
$symbols=@('0x10 "bench" "stack_cpu_profile::mdedit_stack_parse_work" "work.rs" 1','0x20 "bench" "alloc::raw_vec::grow_one" "vec.rs" 4','0x30 "ntdll" "RtlAllocateHeap" "" 0')
$counts=@('1.5','0x20 1.0','0x30 0.5');$stacks=@('1.0 0x20 0x10','0.5 0x30 0x10')
$r=Read-Phase8StackSamples $symbols $counts $stacks parse bench
if($r.work_weight-ne 1.5-or $r.growth_weight-ne 1.0-or $r.heap_weight-ne 0.5-or $r.unresolved_weight-ne 0){throw 'Stack partitions differ'};$cases++
foreach($fault in 'duplicate-symbol','unknown-ip','negative','weight','untagged'){
 $s=@($symbols);$c=@($counts);$k=@($stacks)
 switch($fault){'duplicate-symbol'{$s+=@($s[0])}'unknown-ip'{$k[0]='1.0 0x99 0x10'}negative{$k[0]='-1.0 0x20 0x10'}weight{$c[0]='2.0'}untagged{$k=@('1.0 0x20','0.5 0x30')}}
 $failed=$false;try{Read-Phase8StackSamples $s $c $k parse bench|Out-Null}catch{$failed=$true};if(-not $failed){throw "Stack reader accepted $fault"};$cases++
}
"PASS: $cases stack CPU schedule/partition/identity cases"
$r=Read-Phase8StackSamples $symbols $counts (@($stacks)+@('0 0x20 0x10')) parse bench
if($r.work_weight-ne 1.5){throw 'Zero-interval sample changed weight'}
$unresolved=@($symbols);$unresolved[1]='0x20 "bench" "[0000000000000020]" "" 0'
$r=Read-Phase8StackSamples $unresolved $counts $stacks parse bench
if($r.unresolved_weight-ne 1.0){throw 'Bracketed unresolved application frame was missed'}
'PASS: zero initial interval and bracketed unresolved frame cases'
$copy=@($symbols);$copy[1]='0x20 "ntdll" "RtlMoveMemory" "" 0'
$r=Read-Phase8StackSamples $copy $counts $stacks parse bench
if($r.copy_weight-ne 1.0){throw 'Windows copy stack was missed'}
