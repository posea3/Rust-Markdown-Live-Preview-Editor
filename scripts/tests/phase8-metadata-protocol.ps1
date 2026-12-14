#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-metadata-cpu.ps1)
. (Join-Path $PSScriptRoot support/phase8-metadata-model.ps1)
$passed=0
function Read-Model($m) { Read-Phase8MetadataProtocol $m.lines $m.capture $m.cpu $m.process }
foreach($route in 'assemble','transfer','clone','drop'){$m=New-Phase8MetadataModel -Route $route;$r=Read-Model $m;if($r.route-cne$route-or $r.operation_count-le0){throw 'Valid CPU model differs'};$passed++}
$m=New-Phase8MetadataModel -Kind metadata-requests;$r=Read-Model $m;if($r.metrics.Count-ne4-or $r.mode-cne'allocation'){throw 'Valid allocator model differs'};$passed++
if($r.requests-ne34480-or $r.bytes_allocated-ne3034240-or $r.profile_operation_count-ne120680-or $null-ne$r.process_ns_per_operation){throw 'Allocator aggregate lost metrics or invented a component CPU rate'};$passed++
$bad=@(
 {param($m)$m.capture.run_id=''},
 {param($m)$m.capture.run_id='A'*32},
 {param($m)$m.capture.pid=0},
 {param($m)$m.capture.formal='true'},
 {param($m)$m.capture.schema='1'},
 {param($m)$m.capture.pid='42'},
 {param($m)$m.capture.iterations='64'},
 {param($m)$m.capture.warmups=0},
 {param($m)$m.capture.collector_version='metadata-cpu-v2'},
 {param($m)$m.capture.powershell_version='7.2'},
 {param($m)$m.process.collector_version='metadata-cpu-v2'},
 {param($m)$m.process.process_started=$false},
 {param($m)$m.process.stdout_complete=$false},
 {param($m)$m.process.stdout_limit_bytes=2097152},
 {param($m)$m.process.stdout_truncated=$true},
 {param($m)$m.process.stdout_bytes=1048577},
 {param($m)$m.capture.schema=2},
 {param($m)$m.capture.protocol=2},
 {param($m)$m.capture.mode='allocation'},
 {param($m)$m.capture.policy='baseline'},
 {param($m)$m.capture.route='Assemble'},
 {param($m)$m.capture.kind='leaf-cpu'},
 {param($m)$m.capture.iterations=0},
 {param($m)$m.capture.iterations=128},
 {param($m)$m.lines+=@('extra')},
 {param($m)$m.lines[1]=$m.lines[0]},
 {param($m)$m.lines[0]=$m.lines[0].Replace(',36254,',',36255,')},
 {param($m)$h=$m.lines[0]-split',';$h[8]='999';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[9]='1';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[11]='1';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[14]='124';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[16]='1';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[18]='1';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[19]='0';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[22]='0';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[23]='0';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[25]='0';$m.lines[0]=$h-join','},
 {param($m)$h=$m.lines[0]-split',';$h[26]='1';$m.lines[0]=$h-join','},
 {param($m)$e=$m.lines[2]-split',';$e[4]='0';$m.lines[2]=$e-join','},
 {param($m)$e=$m.lines[2]-split',';$e[5]='0';$m.lines[2]=$e-join','},
 {param($m)$e=$m.lines[2]-split',';$e[6]='1';$m.lines[2]=$e-join','},
 {param($m)$e=$m.lines[2]-split',';$e[7]='0';$m.lines[2]=$e-join','},
 {param($m)$e=$m.lines[2]-split',';$e[9]='1';$m.lines[2]=$e-join','},
 {param($m)$m.lines[3]=$m.lines[3].Replace(',123,',',124,')},
 {param($m)$m.lines[4]='DONE,1,wrong'},
 {param($m)$m.cpu=@($m.cpu[0])},
 {param($m)$m.cpu[1].point='READY'},
 {param($m)$m.cpu[1].user_100ns='1'},
 {param($m)$m.cpu[1].observer_tick='1'},
 {param($m)$m.process.exit_available=$false},
 {param($m)$m.process.stderr_complete=$false},
 {param($m)$m.process.cleanup_error='drain failed'},
 {param($m)$m.process.exit_code=1},
 {param($m)$m.process.pid=43},
 {param($m)$m.process.process_creation_100ns='0'},
 {param($m)$m.process.process_exit_100ns='1'},
 {param($m)$m.process.timeout_seconds=180},
 {param($m)$m.process.max_working_set_bytes=1600000000},
 {param($m)$m.process.error='error'},
 {param($m)$m.process.done=$false}
)
foreach($mutate in $bad){$m=New-Phase8MetadataModel;&$mutate $m;$caught=$false;try{$null=Read-Model $m}catch{$caught=$true};if(-not$caught){throw 'Malformed CPU model admitted: '+$mutate};$passed++}
$allocatorBad=@(
 {param($m)$m.capture.warmups=1},
 {param($m)$m.capture.mode='cpu'},
 {param($m)$m.capture.route='assemble'},
 {param($m)$m.lines[4]=$m.lines[3]},
 {param($m)$s=$m.lines[4]-split',';$s[5]='1';$m.lines[4]=$s-join','},
 {param($m)$s=$m.lines[6]-split',';$s[7]='1';$m.lines[6]=$s-join','},
 {param($m)$s=$m.lines[3]-split',';$s[4]='-1';$m.lines[3]=$s-join','},
 {param($m)$s=$m.lines[3]-split',';$s[8]='1.0';$m.lines[3]=$s-join','},
 {param($m)$s=$m.lines[3]-split',';$s[10]='-0';$m.lines[3]=$s-join','},
 {param($m)$s=$m.lines[3]-split',';$s[14]='1';$m.lines[3]=$s-join','}
)
foreach($mutate in $allocatorBad){$m=New-Phase8MetadataModel -Kind metadata-requests;&$mutate $m;$caught=$false;try{$null=Read-Model $m}catch{$caught=$true};if(-not$caught){throw 'Malformed allocator model admitted: '+$mutate};$passed++}
"Metadata protocol models: $passed passed"
