#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-parser-copy-kernels.ps1)
. (Join-Path $PSScriptRoot phase8-parser-storage-diagnostics.ps1)
function Get-Phase8OwnedPayloadFixtures { @('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense','metadata-scalars','deep-single','deep-wide') }
function Get-Phase8OwnedPayloadCollectors {
 @('scripts/build-phase8-owned-payload.ps1','scripts/capture-phase8-owned-payload.ps1','scripts/profile-phase8-owned-payload.ps1','scripts/profile-phase8-owned-pipeline.ps1','scripts/phase8-owned-payload.ps1',
 'scripts/phase8-csv-records.ps1','scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1','scripts/extract-phase8-ownership.ps1','scripts/extract-phase8-builder.ps1','scripts/extract-phase8-storage.ps1','scripts/phase8-storage-models.ps1')
}
function Get-Phase8OwnedPayloadFixture {
 param([string]$Name)
 $new=@{'metadata-scalars'=@(1000000,'13093739464081912405');'deep-single'=@(1000000,'17458143016544949631');'deep-wide'=@(1000000,'6096538394494865189')}
 if($new.ContainsKey($Name)){return $new[$Name]};Get-Phase8ParserCopyFixture $Name
}
function Get-Phase8OwnedPayloadFeatures {
 param([ValidateSet('parse-cpu','parse-allocation','constructor-cpu','constructor-growth')][string]$Kind)
 switch($Kind){parse-cpu{@()}parse-allocation{@('payload-diagnostics','request-profiling')}constructor-cpu{@('constructor-profiling')}constructor-growth{@('copy-diagnostics','cost-profiling')}}
}
function Complete-Phase8OwnedPayloadChild {
 param($Process,[Threading.Tasks.Task]$StderrTask,[string]$OriginalFailure='',
  [bool]$StopRequested=$true,[ValidateRange(1,5000)][int]$GraceMilliseconds=5000)
 $clock=[Diagnostics.Stopwatch]::StartNew();$problems=[Collections.Generic.List[string]]::new()
 $available=$false;$code=$null;$exit=$null;$peak=0L;$drained=$false
 try{
  if(-not $Process.HasExited-and $StopRequested){try{$Process.Kill($true)}catch{$problems.Add('kill failed: '+$_.Exception.Message)}}
  if(-not $Process.HasExited){
   $remaining=[Math]::Max(0,$GraceMilliseconds-[int][Math]::Ceiling($clock.Elapsed.TotalMilliseconds))
   $null=$Process.WaitForExit($remaining)
  }
  if(-not $Process.HasExited){
   if(-not $StopRequested){try{$Process.Kill($true)}catch{$problems.Add('kill failed: '+$_.Exception.Message)}}
   $problems.Add('process exit unavailable after cleanup deadline')
  }else{
   $Process.Refresh();$code=$Process.ExitCode;$exit=$Process.ExitTime.ToUniversalTime().ToFileTimeUtc();$available=$true
  }
  $peak=$Process.PeakWorkingSet64
 }catch{$problems.Add('process cleanup failed: '+$_.Exception.Message)}
 if($null-ne $StderrTask){
  try{
   $remaining=[Math]::Max(0,$GraceMilliseconds-[int][Math]::Ceiling($clock.Elapsed.TotalMilliseconds))
   $drained=$StderrTask.Wait($remaining)
   if(-not $drained){$problems.Add('stderr drain unavailable after cleanup deadline')}
  }catch{$drained=$false;$problems.Add('stderr drain failed: '+$_.Exception.Message)}
 }else{$problems.Add('stderr drain unavailable: copy task not started')}
 $clock.Stop()
 [pscustomobject]@{original_error=$OriginalFailure;cleanup_error=($problems-join '; ');exit_available=$available;exit_code=$code;exit_100ns=$exit;stderr_complete=$drained;peak=$peak}
}
function Get-Phase8OwnedPayloadArtifact {
 param([string[]]$Lines,[string]$Kind)
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json});$end=@($rows|Where-Object reason -CEQ build-finished)
 if($end.Count-ne 1-or $rows[-1].reason-cne 'build-finished'-or $end[0].success-isnot [bool]-or -not $end[0].success){throw 'Owned payload Cargo completion differs'}
 $features=@(Get-Phase8OwnedPayloadFeatures $Kind)
 foreach($name in 'owned_payload_profile','mdedit_core','mdedit_markdown','pulldown_cmark'){
  $r=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq $name});$kindName=if($name-ceq 'owned_payload_profile'){'example'}else{'lib'}
  if($name-ceq 'pulldown_cmark'){
   $vendor=@($r|Where-Object {$_.package_id-cmatch '^path\+file:.*?/vendor/pulldown-cmark#0\.13\.6$'});$reference=@($r|Where-Object {$_.package_id-ceq 'registry+https://github.com/rust-lang/crates.io-index#pulldown-cmark@0.13.6'})
   if($r.Count-ne 2-or $vendor.Count-ne 1-or $reference.Count-ne 1-or $reference[0].features.Count-ne 0){throw 'Owned payload vendor/reference membership/features differ'}
  }elseif($r.Count-ne 1){throw 'Owned payload artifact membership differs'}
  foreach($artifact in $r){
   $expected=if($name-cin @('owned_payload_profile','mdedit_markdown')){$features}elseif($name-ceq 'pulldown_cmark'-and $artifact.package_id-clike 'path+file:*'-and $Kind-ceq 'constructor-growth'){@('mdedit-copy-profiling','mdedit-storage-profiling')}else{@()}
   if((@($artifact.target.kind)-join ',')-cne $kindName-or (@($artifact.features|Sort-Object)-join ',')-cne (@($expected|Sort-Object)-join ',')-or $artifact.profile.opt_level-cne '3'-or $artifact.profile.test-isnot [bool]-or $artifact.profile.test-or $artifact.profile.debug_assertions-isnot [bool]-or $artifact.profile.debug_assertions){throw 'Owned payload relevant features/recipe differ'}
  }
 }
 $exe=[string]@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'owned_payload_profile'})[0].executable
 if(-not ([IO.Path]::IsPathFullyQualified($exe)-or $exe-cmatch '^[A-Za-z]:[\\/]')){throw 'Owned payload executable differs'};$exe
}
function Read-Phase8OwnedPayloadCensus {
 param([string[]]$Lines)
 $head=$Lines[3]-split ',';$id=($Lines[0]-split ',')[2]
 if($head.Count-ne 14-or ($head[0..2]-join ',')-cne "CENSUS,1,$id"){throw 'Owned payload census framing differs'}
 foreach($i in 3..13){$null=ConvertTo-Phase8EditCostNumber $head[$i]}
 if([long]$head[3]-lt 1-or [long]$head[4]-gt [long]$head[3]-or [decimal]$head[5]-ne [decimal]$head[4]*[decimal]$head[7]-or $head[6]-cne '48'-or $head[7]-cne '88'-or [long]$head[8]-ge [long]$head[3]-or [decimal]$head[12]-gt [decimal]$head[10]*15-or [decimal]$head[10]+[decimal]$head[11]-gt [decimal]$head[3]*3){throw 'Owned payload node/metadata/private backing differs'}
 $strings=@();$children=@()
 foreach($i in 0..9){$s=$Lines[4+$i]-split ',';if($s.Count-ne 8-or ($s[0..3]-join ',')-cne "STRING,1,$id,$i"){throw 'Owned payload string field identity differs'};foreach($j in 4..7){$null=ConvertTo-Phase8EditCostNumber $s[$j]};if([long]$s[5]-gt [long]$s[4]-or [long]$s[6]-lt [long]$s[5]-or [long]$s[7]-lt [long]$s[6]-or ([long]$s[4]-eq 0-and ([long]$s[6]-ne 0-or [long]$s[7]-ne 0))){throw 'Owned payload String fields/capacity differ'};$strings+=,@($s)}
 foreach($i in 0..3){$c=$Lines[14+$i]-split ',';if($c.Count-ne 9-or ($c[0..3]-join ',')-cne "CHILD,1,$id,$i"){throw 'Owned payload depth-bin identity differs'};foreach($j in 4..8){$null=ConvertTo-Phase8EditCostNumber $c[$j]};if([long]$c[6]-lt [long]$c[5]-or [long]$c[7]+[long]$c[8]-gt [long]$c[4]-or [long]$c[5]-lt [long]$c[7]+5*[long]$c[8]){throw 'Owned payload child slot/count bounds differ'};$children+=,@($c)}
 $nodes=0L;$elements=0L;foreach($c in $children){$nodes+=[long]$c[4];$elements+=[long]$c[5]}
 if($nodes-ne [long]$head[3]-or $elements-ne $nodes-1){throw 'Owned payload depth partition differs'}
 [pscustomobject]@{head=$head;strings=$strings;children=$children}
}
function Read-Phase8OwnedPayload {
 param([string[]]$Lines,$Capture,[object[]]$Cpu,$Process,[bool]$AllowEvents=$false)
 try{
  $id=[string]$Capture.run_id;$mode=[string]$Capture.mode;$route=[string]$Capture.route;$policy=[string]$Capture.policy
  if($Capture.schema-ne 1-or $Capture.protocol-ne 1-or $Capture.formal-isnot [bool]-or -not $Capture.formal-or $Capture.pid-lt 1-or $Process.schema-ne 1-or $Process.run_id-cne $id){throw 'capture/process schema/protocol/run identity differs'}
  $routes=if($AllowEvents){@('parse','constructor','growth','events')}else{@('parse','constructor','growth')}
  if($id-cnotmatch '^[a-f0-9]{32}$'-or $mode-cnotin @('cpu','allocation','growth')-or $route-cnotin $routes-or ($route-ceq 'events'-and $mode-cne 'cpu')-or $policy-cnotin @('baseline','optimized')-or $Capture.iterations-lt 1-or $Capture.iterations-gt 64-or ($route-ceq 'growth'-and ($mode-cne 'growth'-or $Capture.iterations-ne 1))-or ($mode-ceq 'growth'-and $route-cne 'growth')-or ($mode-ceq 'allocation'-and $route-cne 'parse')){throw 'batch identity differs'}
  $f=Get-Phase8OwnedPayloadFixture $Capture.fixture;$growth=$mode-ceq 'growth';$counter=$mode-ceq 'allocation';$warmups=[int]($route-cne 'growth')
  $header=@('PAYLOAD','1',$id,[string]$Capture.pid,$Capture.fixture,$route,$policy,[string]$Capture.iterations,[string]$warmups,[string]$f[0],$f[1],[string][int]$counter,[string][int]$growth)-join ','
  if($Lines.Count-ne $(if($route-ceq 'growth'){6}elseif($mode-ceq 'allocation'){20}else{5})-or $Lines[0]-cne $header-or $Lines[1]-cne "READY,1,$id"-or $Lines[-1]-cne "DONE,1,$id"){throw 'wire identity/framing differs'}
  $end=$Lines[2]-split ','
  if($end.Count-ne 12-or ($end[0..3]-join ',')-cne "END,1,$id,$($Capture.iterations)"-or $end[11]-cne $f[1]){throw 'batch END differs'}
  $wall=ConvertTo-Phase8EditCostNumber $end[4];if($wall-le 0){throw 'empty batch timing'}
  foreach($i in 5..9){$null=ConvertTo-Phase8EditCostNumber $end[$i]};[long]$signed=0;if($end[10]-cnotmatch '^-?(0|[1-9][0-9]*)$'-or -not [long]::TryParse($end[10],[ref]$signed)){throw 'signed allocation delta differs'}
  if(-not $counter-and ($end[5..10]-join ',')-cne '0,0,0,0,0,0'){throw 'ordinary kernel has request counters'}
  $proof=$Lines[-2]-split ','
  if($proof.Count-ne 6-or ($proof[0..3]-join ',')-cne "PROOF,1,$id,$($f[1])"-or $proof[5]-cne [string]$f[0]){throw 'syntax/source proof differs'}
  $null=ConvertTo-Phase8EditCostDigest $proof[4]
  $payloadCensus=if($mode-ceq 'allocation'){Read-Phase8OwnedPayloadCensus $Lines}else{$null};$census=$null
  if($route-ceq 'growth'){
   $g=$Lines[3]-split ',';if($g.Count-ne 17-or ($g[0..2]-join ',')-cne "GROWTH,1,$id"){throw 'growth census framing differs'}
   foreach($i in 3..16){$null=ConvertTo-Phase8EditCostNumber $g[$i]}
   if($g[3]-ne '48'-or $g[4]-ne '128'-or $g[14]-ne '0'-or [long]$g[6]-gt [long]$g[5]-or [long]$g[8]-gt [long]$g[7]-or [decimal]$g[10]-gt [decimal]$g[9]*48-or [decimal]$g[11]-ne [decimal]$g[5]*48){throw 'growth census bounds/overflow differ'}
   $model=Get-Phase8ParserCopyGrowthModel ([long]$g[6]) -Pr39:($policy-ceq 'pr39')
   if([long]$g[5]-ne $model.capacity-or [long]$g[7]-ne $model.calls-or [long]$g[9]-ne $model.live_nodes-or [long]$g[11]-ne $model.requested_capacity_bytes-or -not (Test-Phase8ParserCopyMovedSubset $model.live_capacities ([int]$g[8]) ([long]$g[10]))){throw 'growth capacity/moved-live subset differs'}
   $census=$g;if([decimal]$g[15]+[decimal]$g[16]-gt [decimal]$g[13]){throw 'growth call phases exceed operation wall'}
  }
  if($Cpu.Count-ne 2-or $Cpu[0].point-cne 'READY'-or $Cpu[1].point-cne 'END'-or @($Cpu|Where-Object run_id -CNE $id).Count){throw 'CPU occurrence identity differs'}
  foreach($field in @('user_100ns','kernel_100ns','observer_tick')){foreach($c in $Cpu){$null=ConvertTo-Phase8EditCostNumber ([string]$c.$field)};if([long]$Cpu[1].$field-lt [long]$Cpu[0].$field){throw 'CPU clock moved backwards'}}
  if($Process.status-cne 'completed'-or $Process.exit_code-ne 0-or $Process.done-isnot [bool]-or -not $Process.done-or $Process.pid-ne $Capture.pid-or $Process.timeout_seconds-ne 90-or $Process.max_working_set_bytes-ne 1500000000-or $Process.shutdown_grace_seconds-ne 5-or $Process.observed_peak_working_set_bytes-le 0-or $Process.observed_peak_working_set_bytes-gt 1500000000-or $Process.stopwatch_frequency-le 0-or [long]$Process.process_creation_100ns-ge [long]$Process.process_exit_100ns){throw 'process outcome/guard differs'}
  $creation=ConvertTo-Phase8EditCostNumber ([string]$Process.process_creation_100ns);$exited=ConvertTo-Phase8EditCostNumber ([string]$Process.process_exit_100ns)
  [decimal]$elapsed=0;if(-not [decimal]::TryParse([string]$Process.elapsed_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$elapsed)-or $elapsed-le 0-or $elapsed-gt 95000-or $Process.logical_processors-lt 1-or $Process.logical_processors-gt 1024-or [string]$Process.error){throw 'actual process elapsed/processor/error differs'}
  $life=([decimal]$exited-$creation)*100;$observer=([decimal]$Cpu[1].observer_tick-[decimal]$Cpu[0].observer_tick)*1000000000/[decimal]$Process.stopwatch_frequency
  if($life-gt $elapsed*1000000+31250000-or $observer-le 0-or $observer-gt $elapsed*1000000+31250000-or $wall-gt $observer+1000-or $wall-gt $life+31250000){throw 'batch/process/observer wall envelope differs'}
  $delta=Get-Phase8EditCostCpuDelta $Cpu[0] $Cpu[1] $observer ([int]$Process.logical_processors)
  $null=Get-Phase8EditCostCpuDelta $Cpu[0] $Cpu[1] $life ([int]$Process.logical_processors)
  [pscustomobject]@{fixture=$Capture.fixture;route=$route;policy=$policy;mode=$mode;iterations=$Capture.iterations;warmups=$warmups;work_wall_ns=$wall;user_ns=$delta.user_ns;kernel_ns=$delta.kernel_ns;process_ns=$delta.process_ns;collector_elapsed_ns=[long]($elapsed*1000000);observed_peak_working_set_bytes=$Process.observed_peak_working_set_bytes;requests=([long]$end[5]+[long]$end[7]);bytes_allocated=[long]$end[8];syntax_digest=$proof[4];growth=$census;census=$payloadCensus}
 }catch{throw "Owned payload invalid: $($_.Exception.Message)"}
}
