#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-edit-costs-provenance.ps1)
. (Join-Path $PSScriptRoot phase8-edit-costs.ps1)
function Get-Phase8ParserCopyKernelFeatures {
 param([ValidateSet('cpu','allocation','growth')][string]$Mode)
 if($Mode-ceq 'cpu'){@('parser-copy-profiling')}
 elseif($Mode-ceq 'allocation'){@('allocation-profiling','parser-copy-profiling')}
 else{@('parser-copy-diagnostics','parser-copy-profiling')}
}
function Get-Phase8ParserCopyKernelArtifact {
 param([string[]]$Lines,[ValidateSet('cpu','allocation','growth')][string]$Mode)
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json});$end=@($rows|Where-Object reason -CEQ build-finished)
 if($end.Count-ne 1-or $rows[-1].reason-cne 'build-finished'-or $end[0].success-isnot [bool]-or -not $end[0].success){throw 'Parser copy kernel Cargo completion differs'}
 $expected=@{parser_copy_profile=@(Get-Phase8ParserCopyKernelFeatures $Mode);mdedit_core=@();mdedit_markdown=@('cost-profiling');pulldown_cmark=@('mdedit-storage-profiling')}
 if($Mode-ceq 'growth'){$expected.mdedit_markdown+=@('copy-diagnostics');$expected.pulldown_cmark+=@('mdedit-copy-profiling')}
 foreach($name in $expected.Keys){
  $r=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq $name});$kind=if($name-ceq 'parser_copy_profile'){'example'}else{'lib'}
  if($r.Count-ne 1-or (@($r[0].target.kind)-join ',')-cne $kind-or $r[0].profile.opt_level-cne '3'-or $r[0].profile.test-isnot [bool]-or $r[0].profile.test-or $r[0].profile.debug_assertions-isnot [bool]-or $r[0].profile.debug_assertions-or (@($r[0].features|Sort-Object)-join ',')-cne (@($expected[$name]|Sort-Object)-join ',')){throw "Parser copy kernel dependency recipe/features differ: $name"}
 }
 $artifact=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'parser_copy_profile'})[0]
 if(-not ([IO.Path]::IsPathFullyQualified([string]$artifact.executable)-or [string]$artifact.executable-cmatch '^[A-Za-z]:[\\/]')){throw 'Parser copy kernel executable differs'}
 [string]$artifact.executable
}
function Get-Phase8ParserCopyFixture {
 param([string]$Name)
 $fixed=@{'mixed-10kb'=@(10000,'13394546266712931192');'mixed-100kb'=@(100000,'190107292116065248');'mixed-1mb'=@(1000000,'4380588659557129769');'mixed-10mb'=@(10000000,'5071661535558807744');'single-line'=@(2666665,'7153574001369223439');'metadata-dense'=@(1000010,'986455115113520362')}
 if(-not $fixed.ContainsKey($Name)){throw 'Parser copy fixture differs'};$fixed[$Name]
}
function Read-Phase8ParserCopyKernel {
 param([string[]]$Lines,$Capture,[object[]]$Cpu,$Process)
 try{
  $id=[string]$Capture.run_id;$mode=[string]$Capture.mode;$route=[string]$Capture.route;$policy=[string]$Capture.policy
  if($id-cnotmatch '^[a-f0-9]{32}$'-or $mode-cnotin @('cpu','allocation','growth')-or $route-cnotin @('parse','constructor','growth')-or $policy-cnotin @('baseline','optimized','pr39')-or ($route-ceq 'parse'-and $policy-ceq 'pr39')-or $Capture.iterations-lt 1-or $Capture.iterations-gt 64-or ($route-ceq 'growth'-and ($mode-cne 'growth'-or $Capture.iterations-ne 1))){throw 'batch identity differs'}
  $f=Get-Phase8ParserCopyFixture $Capture.fixture;$growth=$mode-ceq 'growth';$counter=$mode-ceq 'allocation';$warmups=[int]($route-cne 'growth')
  $header=@('COPY','1',$id,[string]$Capture.pid,$Capture.fixture,$route,$policy,[string]$Capture.iterations,[string]$warmups,[string]$f[0],$f[1],[string][int]$counter,[string][int]$growth)-join ','
  if($Lines.Count-ne $(if($route-ceq 'growth'){6}else{5})-or $Lines[0]-cne $header-or $Lines[1]-cne "READY,1,$id"-or $Lines[-1]-cne "DONE,1,$id"){throw 'wire identity/framing differs'}
  $end=$Lines[2]-split ','
  if($end.Count-ne 12-or ($end[0..3]-join ',')-cne "END,1,$id,$($Capture.iterations)"-or $end[11]-cne $f[1]){throw 'batch END differs'}
  $wall=ConvertTo-Phase8EditCostNumber $end[4];if($wall-le 0){throw 'empty batch timing'}
  foreach($i in 5..9){$null=ConvertTo-Phase8EditCostNumber $end[$i]};[long]$signed=0;if($end[10]-cnotmatch '^-?(0|[1-9][0-9]*)$'-or -not [long]::TryParse($end[10],[ref]$signed)){throw 'signed allocation delta differs'}
  if(-not $counter-and ($end[5..10]-join ',')-cne '0,0,0,0,0,0'){throw 'ordinary kernel has request counters'}
  $proof=$Lines[-2]-split ','
  if($proof.Count-ne 6-or ($proof[0..3]-join ',')-cne "PROOF,1,$id,$($f[1])"-or $proof[5]-cne [string]$f[0]){throw 'syntax/source proof differs'}
  $null=ConvertTo-Phase8EditCostDigest $proof[4]
  $census=$null
  if($route-ceq 'growth'){
   $g=$Lines[3]-split ',';if($g.Count-ne 15-or ($g[0..2]-join ',')-cne "GROWTH,1,$id"){throw 'growth census framing differs'}
   foreach($i in 3..14){$null=ConvertTo-Phase8EditCostNumber $g[$i]}
   if($g[3]-ne '48'-or $g[4]-ne '128'-or $g[14]-ne '0'-or [long]$g[6]-gt [long]$g[5]-or [long]$g[8]-gt [long]$g[7]-or [decimal]$g[10]-gt [decimal]$g[9]*48-or [decimal]$g[11]-ne [decimal]$g[5]*48){throw 'growth census bounds/overflow differ'}
   $census=$g
  }
  if($Cpu.Count-ne 2-or $Cpu[0].point-cne 'READY'-or $Cpu[1].point-cne 'END'-or @($Cpu|Where-Object run_id -CNE $id).Count){throw 'CPU occurrence identity differs'}
  foreach($field in @('user_100ns','kernel_100ns','observer_tick')){foreach($c in $Cpu){$null=ConvertTo-Phase8EditCostNumber ([string]$c.$field)};if([long]$Cpu[1].$field-lt [long]$Cpu[0].$field){throw 'CPU clock moved backwards'}}
  if($Process.status-cne 'completed'-or $Process.exit_code-ne 0-or $Process.done-isnot [bool]-or -not $Process.done-or $Process.pid-ne $Capture.pid-or $Process.timeout_seconds-ne 90-or $Process.max_working_set_bytes-ne 1500000000-or $Process.shutdown_grace_seconds-ne 5-or $Process.observed_peak_working_set_bytes-le 0-or $Process.observed_peak_working_set_bytes-gt 1500000000-or $Process.stopwatch_frequency-le 0-or [long]$Process.process_creation_100ns-ge [long]$Process.process_exit_100ns){throw 'process outcome/guard differs'}
  [pscustomobject]@{fixture=$Capture.fixture;route=$route;policy=$policy;mode=$mode;iterations=$Capture.iterations;warmups=$warmups;work_wall_ns=$wall;process_ns=100L*([long]$Cpu[1].user_100ns+[long]$Cpu[1].kernel_100ns-[long]$Cpu[0].user_100ns-[long]$Cpu[0].kernel_100ns);observed_peak_working_set_bytes=$Process.observed_peak_working_set_bytes;requests=([long]$end[5]+[long]$end[7]);bytes_allocated=[long]$end[8];syntax_digest=$proof[4];growth=$census}
 }catch{throw "Parser copy kernel invalid: $($_.Exception.Message)"}
}
