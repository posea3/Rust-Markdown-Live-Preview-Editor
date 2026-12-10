#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-evidence.ps1)
foreach($route in 'build','drop'){
 $symbols=@(('0x10 "consumer_native" "consumer_native::mdedit_stack_'+$route+'_work" "native.rs" 1'),'0x20 "consumer_native" "alloc::raw_vec::grow_one" "vec.rs" 4')
 $r=Read-Phase8StackSamples $symbols @('1','0x20 1') @('1 0x20 0x10') $route consumer_native
 if($r.work_weight-ne 1){throw 'Native production tag missing'}
 Assert-Phase8StackNativeProducerPaths 'C:/owned/producer/consumer_native.exe' '/o:C:/owned/profile.sleepy' consumer_native
}
'PASS: build/drop native tag and producer paths'
