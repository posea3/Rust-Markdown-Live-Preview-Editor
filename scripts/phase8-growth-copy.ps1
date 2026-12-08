#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-stack-evidence.ps1)
function Enter-Phase8GrowthCopyCapture {
 param([string]$Repository)
 $directory=Assert-Phase8DiagnosticScratchRoot $Repository (Join-Path $Repository target/phase-08-growth-copy-hotpath)
 New-Item -ItemType Directory $directory -Force|Out-Null;$lock=Join-Path $directory capture.lock
 if(Test-Path -LiteralPath $lock){$item=Get-Item -LiteralPath $lock -Force;if($item.PSIsContainer-or $item.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Capture lease path is linked or a directory'}}
 try{[IO.File]::Open($lock,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)}catch{throw 'Another growth/copy capture holds the exclusive lease'}
}
function Use-Phase8GrowthCopyCapture {
 param([string]$Repository,[IO.FileStream]$Existing)
 if($null-eq $Existing){return [pscustomobject]@{stream=(Enter-Phase8GrowthCopyCapture $Repository);owned=$true}}
 $directory=Assert-Phase8DiagnosticScratchRoot $Repository (Join-Path $Repository target/phase-08-growth-copy-hotpath);$lock=Join-Path $directory capture.lock
 if(-not $Existing.CanRead-or -not $Existing.CanWrite-or $Existing.SafeFileHandle.IsClosed-or -not [string]::Equals([IO.Path]::GetFullPath($Existing.Name),$lock,(Get-Phase8DiagnosticScratchComparison))){throw 'Borrowed capture lease is closed or foreign'}
 $item=Get-Item -LiteralPath $lock -Force;if($item.PSIsContainer-or $item.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Borrowed capture lease path differs'}
 $probe=$null;$blocked=$false
 try{$probe=[IO.File]::Open($lock,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)}
 catch{$reason=$_.Exception;while($null-ne $reason.InnerException){$reason=$reason.InnerException};if($reason-isnot [IO.IOException]){throw};$blocked=$true}
 finally{if($null-ne $probe){$probe.Dispose()}}
 if(-not $blocked){throw 'Borrowed stream does not exclude independent capture leases'}
 [pscustomobject]@{stream=$Existing;owned=$false}
}
function Assert-Phase8GrowthCopyNativeIdentity {
 param([string]$Repository,$Build,[string]$Controller,[string]$LockHash)
 if($LockHash-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $Build.lock_sha256-cne $LockHash){throw 'Native producer pinned lock differs'}
 Assert-Phase8GrowthCopyBuildController $Repository $Build.controller_commit $Controller $Build.runtime_commit
}
function Assert-Phase8GrowthCopyBuildController {
 param([string]$Repository,[string]$BuildController,[string]$Controller,[string]$Runtime)
 foreach($revision in $BuildController,$Controller,$Runtime){if($revision-cnotmatch '^[a-f0-9]{40}$'){throw 'Growth/copy controller revision differs'}}
 $null=Read-Phase8GitBytes $Repository @('merge-base','--is-ancestor',$Runtime,$BuildController) 'Growth/copy runtime is not part of frozen build history'
 $null=Read-Phase8GitBytes $Repository @('merge-base','--is-ancestor',$BuildController,$Controller) 'Growth/copy build controller is not an ancestor'
}
function Assert-Phase8GrowthCopyOutput {
 param([string]$Repository,[string]$Directory)
 $repo=[IO.Path]::GetFullPath($Repository);$path=Assert-Phase8DiagnosticScratchRoot $repo $Directory;$own=Join-Path $repo target/phase-08-growth-copy-hotpath
 if(-not $path.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))-or (Test-Path -LiteralPath $path)){throw 'Growth/copy output requires fresh owned scratch'};$path
}
function Get-Phase8GrowthCopyRuntime {
 param([ValidateSet('baseline','candidate')][string]$Variant,[string]$CandidateCommit)
 if($Variant-ceq 'baseline'){'07962559ade1c28fe1027c80a16e6ed9f266f57a'}else{if($CandidateCommit-cnotmatch '^[a-f0-9]{40}$'){throw 'Growth/copy candidate requires a frozen full revision'};$CandidateCommit}
}
function Get-Phase8GrowthCopyArtifact {
 param([string[]]$Lines,[string]$Kind)
 if($Kind-cne 'constructor-growth'){return Get-Phase8StackArtifact $Lines $Kind}
 $exe=Get-Phase8OwnedPayloadArtifact $Lines $Kind
 foreach($r in @($Lines|ForEach-Object {$_|ConvertFrom-Json})|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-cin @('owned_payload_profile','mdedit_markdown','mdedit_core','pulldown_cmark')}){
  if($null-eq $r.profile.debuginfo-or $r.profile.debuginfo-is [bool]-or [string]$r.profile.debuginfo-cne '0'-or $r.profile.overflow_checks-isnot [bool]-or $r.profile.overflow_checks){throw 'Growth diagnostic profile differs'}
 };$exe
}
function Get-Phase8GrowthCopySchedule {
 param([ValidateSet('cpu','controls','diagnostics','native')][string]$Group)
 $sequence=0
 switch($Group){
  cpu{foreach($fixture in 'mixed-1mb','mixed-10mb'){foreach($route in 'parse','constructor'){foreach($cycle in 1..3){foreach($variant in 'baseline','candidate','candidate','baseline'){
   $sequence++;[pscustomobject]@{sequence=$sequence;fixture=$fixture;route=$route;cycle=$cycle;variant=$variant;kind=($route+'-cpu');iterations=$(if($route-ceq 'parse'){16}else{32});warmups=1;directory=('cpu-{0:d2}-{1}-{2}-{3}'-f $sequence,$variant,$fixture,$route)}
  }}}}}
  controls{foreach($fixture in Get-Phase8OwnedPayloadFixtures|Where-Object {$_-cnotin @('mixed-1mb','mixed-10mb')}){foreach($variant in 'baseline','candidate'){
   $sequence++;[pscustomobject]@{sequence=$sequence;fixture=$fixture;route='parse';cycle=0;variant=$variant;kind='parse-cpu';iterations=16;warmups=1;directory=('control-{0:d2}-{1}-{2}'-f $sequence,$variant,$fixture)}
  }}}
  diagnostics{foreach($kind in 'parse-allocation','constructor-growth'){foreach($fixture in Get-Phase8OwnedPayloadFixtures){foreach($variant in 'baseline','candidate'){
   $sequence++;[pscustomobject]@{sequence=$sequence;fixture=$fixture;route=$(if($kind-ceq 'parse-allocation'){'parse'}else{'growth'});cycle=0;variant=$variant;kind=$kind;iterations=1;warmups=[int]($kind-ceq 'parse-allocation');directory=('diag-{0:d2}-{1}-{2}-{3}'-f $sequence,$variant,$fixture,$kind)}
  }}}}
  native{foreach($fixture in 'mixed-1mb','mixed-10mb'){foreach($route in 'parse','constructor'){foreach($variant in 'baseline','candidate'){
   $sequence++;[pscustomobject]@{sequence=$sequence;fixture=$fixture;route=$route;cycle=0;variant=$variant;kind=('symbol-'+$route);iterations=64;warmups=1;directory=('native-{0:d2}-{1}-{2}-{3}'-f $sequence,$variant,$fixture,$route)}
  }}}}
 }
}
function Get-Phase8GrowthCopyAdmittedSchedule {
 param([string]$Group,[int]$StartSequence)
 $schedule=@(Get-Phase8GrowthCopySchedule $Group)
 if($StartSequence-lt 1-or $StartSequence-gt $schedule.Count){throw "StartSequence must be between 1 and $($schedule.Count) for group '$Group'."}
 $schedule
}
function Register-Phase8GrowthCopyAttemptIdentity {
 param([string]$RunId,[long]$ChildPid,[long]$Creation,[bool]$Failed,
  [Collections.Generic.HashSet[string]]$RunIds,[Collections.Generic.HashSet[string]]$Lifetimes)
 if($RunId-cnotmatch '\A[a-f0-9]{32}\z'){throw 'Growth/copy canonical run identity required'}
 if(-not $RunIds.Add($RunId)){throw 'Growth/copy duplicate run identity'}
 if($ChildPid-lt 0-or $Creation-lt 0){throw 'Growth/copy negative process identity'}
 if($ChildPid-gt 0-and $Creation-gt 0){
  if(-not $Lifetimes.Add(($ChildPid.ToString([Globalization.CultureInfo]::InvariantCulture)+'/'+$Creation.ToString([Globalization.CultureInfo]::InvariantCulture)))){throw 'Growth/copy duplicate process lifetime'}
 }elseif(-not $Failed){throw 'Growth/copy successful process identity unavailable'}
}
function Get-Phase8GrowthCopyCpuComparison {
 param([object[]]$Schedule,[hashtable]$Results)
 $expected=@(Get-Phase8GrowthCopySchedule cpu);$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($Schedule.Count-ne 48-or $Results.Count-ne 48){throw 'Growth/copy CPU coverage differs'}
 for($i=0;$i-lt 48;$i++){
  $s=$Schedule[$i];$e=$expected[$i]
  foreach($key in 'sequence','fixture','route','cycle','variant','kind','iterations','warmups','directory'){if([string]$s.$key-cne [string]$e.$key){throw 'Growth/copy CPU schedule/order differs'}}
  if(-not $seen.Add([string]$s.directory)-or -not $Results.ContainsKey([string]$s.directory)){throw 'Growth/copy CPU occurrence differs'}
  $r=$Results[[string]$s.directory];if($r.fixture-cne $s.fixture-or $r.mode-cne 'cpu'-or $r.route-cne $s.route-or $r.iterations-ne $s.iterations-or $r.warmups-ne 1){throw 'Growth/copy CPU workload differs'}
  foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$m)}
  if($r.process_ns-le 0-or $r.process_ns-ne $r.user_ns+$r.kernel_ns){throw 'Growth/copy CPU total differs'}
 }
 $deltas=@();$gates=@()
 foreach($f in 'mixed-1mb','mixed-10mb'){foreach($route in 'parse','constructor'){
  $part=@($Schedule|Where-Object {$_.fixture-ceq $f-and $_.route-ceq $route})
  $proofs=@($part|ForEach-Object {$Results[[string]$_.directory].syntax_digest}|Sort-Object -Unique)
  if($proofs.Count-ne 1-or -not [string]$proofs[0]){throw 'Growth/copy CPU syntax proof differs'}
  $improvements=@()
  foreach($c in 1..3){foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){
   $a=@($part|Where-Object {[int]$_.cycle-eq $c-and $_.variant-ceq 'baseline'}|ForEach-Object {[decimal]$Results[[string]$_.directory].$m})
   $b=@($part|Where-Object {[int]$_.cycle-eq $c-and $_.variant-ceq 'candidate'}|ForEach-Object {[decimal]$Results[[string]$_.directory].$m})
   if($a.Count-ne 2-or $b.Count-ne 2){throw 'Growth/copy CPU pair occurrence differs'};$av=($a[0]+$a[1])/2D;$bv=($b[0]+$b[1])/2D
   $deltas+=@([pscustomobject]@{group='cpu';fixture=$f;route=$route;cycle=$c;metric=$m;baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})
   if($m-ceq 'process_ns'){$improvements+=@(100D*(1D-$bv/$av))}
  }}
  $median=@($improvements|Sort-Object)[1];$wins=@($improvements|Where-Object {$_-gt 0}).Count;$threshold=if($route-ceq 'parse'){3D}else{0D}
  $gates+=@([pscustomobject]@{fixture=$f;route=$route;median_paired_cpu_reduction_percent=$median;favorable_cycles=$wins;accepted=($median-ge $threshold-and $wins-ge 2)})
 }}
 [pscustomobject]@{accepted=(@($gates|Where-Object {-not $_.accepted}).Count-eq 0);gates=$gates;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0)}
}
function Get-Phase8GrowthCopyResourceComparison {
 param([object[]]$Rows)
 if($Rows.Count-ne 36-or @($Rows|Where-Object {$_.variant-cnotin @('baseline','candidate')}).Count){throw 'Growth/copy resource coverage differs'}
 $alloc=@($Rows|Where-Object mode -CEQ allocation)
 $mapped=@(foreach($r in $alloc){$copy=$r.PSObject.Copy();if($copy.variant-ceq 'baseline'){$copy.variant='pr42'};$copy})
 $v=Get-Phase8StackAllocationComparison $mapped;$reasons=@($v.reasons);$deltas=@()
 foreach($row in $v.deltas){$row|Add-Member group allocation;$row|Add-Member route parse;$deltas+=@($row)}
 foreach($r in $alloc){if($r.route-cne 'parse'-or $r.warmups-ne 1){throw 'Growth/copy allocation route/warmup differs'}}
 foreach($fixture in Get-Phase8OwnedPayloadFixtures){
  $a=@($Rows|Where-Object {$_.mode-ceq 'growth'-and $_.fixture-ceq $fixture-and $_.variant-ceq 'baseline'})
  $b=@($Rows|Where-Object {$_.mode-ceq 'growth'-and $_.fixture-ceq $fixture-and $_.variant-ceq 'candidate'})
  if($a.Count-ne 1-or $b.Count-ne 1){throw 'Growth/copy census occurrence differs'};$a=$a[0];$b=$b[0]
  foreach($r in @($a,$b)){if($r.route-cne 'growth'-or $r.iterations-ne 1-or $r.warmups-ne 0-or $r.growth.Count-ne 17){throw 'Growth/copy census work differs'}}
  if($a.syntax_digest-cne $b.syntax_digest){$reasons+="$fixture growth proof differs"}
  foreach($i in 3,4,5,6,7,9,11){if([string]$a.growth[$i]-cne [string]$b.growth[$i]){$reasons+="$fixture logical node storage differs"}}
  foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){
   $av=[decimal]$a.$m;$bv=[decimal]$b.$m
   $deltas+=@([pscustomobject]@{group='growth';fixture=$fixture;route='growth';cycle=0;metric=$m;baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})
  }
  foreach($pair in @(@(8,'base_address_changes'),@(10,'relocated_live_bytes_upper_bound'),@(12,'initial_wall_ns'),@(13,'growth_wall_ns'),@(15,'reserve_wall_ns'),@(16,'push_wall_ns'))){
   $av=[decimal]$a.growth[$pair[0]];$bv=[decimal]$b.growth[$pair[0]]
   $deltas+=@([pscustomobject]@{group='growth';fixture=$fixture;route='growth';cycle=0;metric=$pair[1];baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})
  }
 }
 [pscustomobject]@{accepted=($reasons.Count-eq 0);reasons=$reasons;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0)}
}
