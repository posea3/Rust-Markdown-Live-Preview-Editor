#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-growth-copy.ps1)
function Assert-Phase8SecondpassOutput {
 param([string]$Repository,[string]$Directory)
 $repo=[IO.Path]::GetFullPath($Repository);$path=Assert-Phase8DiagnosticScratchRoot $repo $Directory
 $own=Join-Path $repo target/phase-08-contiguous-secondpass
 if(-not $path.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))-or (Test-Path -LiteralPath $path)){throw 'Second-pass output requires fresh owned scratch'};$path
}
function Get-Phase8SecondpassFeatures {
 param([ValidateSet('cpu','symbol','access','parse-allocation','constructor-growth')][string]$Kind)
 switch($Kind){cpu{@()}symbol{@()}access{@('node-access-diagnostics')}default{Get-Phase8OwnedPayloadFeatures $Kind}}
}
function Get-Phase8SecondpassExample {
 param([string]$Kind)
 if($Kind-cin @('cpu','symbol')){'secondpass_cpu'}elseif($Kind-ceq 'access'){'secondpass_access'}elseif($Kind-cin @('parse-allocation','constructor-growth')){'owned_payload_profile'}else{throw 'Second-pass producer kind differs'}
}
function Get-Phase8SecondpassOverlays {
 param([string]$Kind)
 if($Kind-cin @('cpu','symbol','access')){@(('crates/mdedit-markdown/examples/'+(Get-Phase8SecondpassExample $Kind)+'.rs'),'crates/mdedit-markdown/examples/support/secondpass_kernel.rs')}
}
function Get-Phase8SecondpassRuntime {
 param([string]$Variant,[string]$Kind,[string]$DiagnosticBaseline,[string]$Candidate)
 if($Variant-cnotin @('baseline','candidate')){throw 'Second-pass variant differs'}
 $commit=if($Variant-ceq 'candidate'){$Candidate}elseif($Kind-ceq 'access'){$DiagnosticBaseline}else{'51437a285c77dbcb9a8f33f7a57cbb1684417b51'}
 if($commit-cnotmatch '^[a-f0-9]{40}$'){throw 'Second-pass requires frozen full runtime revision'};$commit
}
function Get-Phase8SecondpassArtifact {
 param([string[]]$Lines,[string]$Kind)
 if($Kind-cin @('parse-allocation','constructor-growth')){return Get-Phase8GrowthCopyArtifact $Lines $Kind}
 $example=Get-Phase8SecondpassExample $Kind;$rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json -AsHashtable});$features=@(Get-Phase8SecondpassFeatures $Kind)
 $producer=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq $example})
 if($producer.Count-ne 1-or (@($producer[0].target.kind)-join ',')-cne 'example'){throw 'Second-pass original producer membership differs'}
 $owner=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'mdedit_markdown'})
 if($owner.Count-ne 1-or $producer[0].package_id-cne $owner[0].package_id-or ([string]$producer[0].executable).Replace('\','/').Split('/')[-1]-cne ($example+'.exe')){throw 'Second-pass producer package/executable identity differs'}
 foreach($r in $rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-cin @($example,'mdedit_markdown','mdedit_core','pulldown_cmark')}){
  $expected=if($r.target.name-cin @($example,'mdedit_markdown')){$features}elseif($r.target.name-ceq 'pulldown_cmark'-and $r.package_id-cmatch '^path\+file:.*?/vendor/pulldown-cmark#0\.13\.6$'-and $Kind-ceq 'access'){@('mdedit-node-access-profiling')}else{@()}
  if((@($r.features|Sort-Object)-join ',')-cne (@($expected|Sort-Object)-join ',')-or $null-eq $r.profile.debuginfo-or $r.profile.debuginfo-is [bool]-or [string]$r.profile.debuginfo-cne [string][int]($Kind-ceq 'symbol')-or $r.profile.overflow_checks-isnot [bool]-or $r.profile.overflow_checks){throw 'Second-pass exact feature/debug/overflow recipe differs'}
  # Check the remaining, unchanged membership/release rules with the legacy checker.
  $r.features=@();if($r.target.name-ceq $example){$r.target.name='owned_payload_profile'}
 }
 Get-Phase8OwnedPayloadArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 20 -Compress}) parse-cpu
}
function Get-Phase8SecondpassSchedule {
 param([ValidateSet('diagnosis-access','diagnosis-native','cpu','events','controls','diagnostics','access','native')][string]$Group)
 if($Group-cin @('cpu','controls','diagnostics')){
  foreach($s in Get-Phase8GrowthCopySchedule $Group){if($Group-cne 'diagnostics'){$s.kind='cpu'};$s};return
 }
 $sequence=0
 if($Group-ceq 'events'){
  foreach($fixture in 'mixed-1mb','mixed-10mb'){foreach($cycle in 1..3){foreach($variant in 'baseline','candidate','candidate','baseline'){
   $sequence++;[pscustomobject]@{sequence=$sequence;fixture=$fixture;route='events';cycle=$cycle;variant=$variant;kind='cpu';iterations=16;warmups=1;directory=('events-{0:d2}-{1}-{2}'-f $sequence,$variant,$fixture)}
  }}};return
 }
 $diagnosis=$Group.StartsWith('diagnosis-',[StringComparison]::Ordinal);$variants=if($diagnosis){@('baseline')}else{@('baseline','candidate')}
 if($Group-cin @('access','diagnosis-access')){
  foreach($fixture in Get-Phase8OwnedPayloadFixtures){foreach($variant in $variants){
   $sequence++;[pscustomobject]@{sequence=$sequence;fixture=$fixture;route='events';cycle=0;variant=$variant;kind='access';iterations=1;warmups=1;directory=('access-{0:d2}-{1}-{2}'-f $sequence,$variant,$fixture)}
  }};return
 }
 foreach($fixture in 'mixed-1mb','mixed-10mb'){foreach($route in 'parse','constructor','events'){foreach($variant in $variants){
  $sequence++;[pscustomobject]@{sequence=$sequence;fixture=$fixture;route=$route;cycle=0;variant=$variant;kind='symbol';iterations=64;warmups=1;directory=('native-{0:d2}-{1}-{2}-{3}'-f $sequence,$variant,$fixture,$route)}
 }}}
}
function Get-Phase8SecondpassAdmittedSchedule {
 param([string]$Group,[int]$StartSequence)
 $s=@(Get-Phase8SecondpassSchedule $Group)
 if($StartSequence-lt 1-or $StartSequence-gt $s.Count){throw "StartSequence must be between 1 and $($s.Count) for group '$Group'."};$s
}
function Read-Phase8SecondpassDiagnostics {
 param([string[]]$Lines,$Capture)
 $id=[string]$Capture.run_id;$access=$Capture.kind-ceq 'access'
 if($Lines.Count-ne $(if($access){2}else{1})){throw 'Second-pass diagnostic record count differs'}
 $p=$Lines[-1]-split ','
 if($p.Count-ne 8-or ($p[0..2]-join ',')-cne "EVENTS,1,$id"-or $p[3]-cne '36254'){throw 'Second-pass event proof/options differ'}
 foreach($i in 4,5,7){$null=ConvertTo-Phase8EditCostNumber $p[$i]};$null=ConvertTo-Phase8EditCostDigest $p[6]
 if([long]$p[4]-lt 1-or [decimal]$p[5]*2-gt [decimal]$p[4]){throw 'Second-pass event/end count differs'}
 $worked=if($Capture.route-ceq 'events'){[decimal]$p[4]*[int]$Capture.iterations}else{[int]$Capture.iterations}
 if([decimal]$p[7]-ne $worked){throw 'Second-pass consumed work count differs'}
 $counts=$null
 if($access){
  $a=$Lines[0]-split ','
  if($a.Count-ne 9-or ($a[0..2]-join ',')-cne "ACCESS,1,$id"-or $a[8]-cne '0'-or $Capture.route-cne 'events'-or $Capture.iterations-ne 1){throw 'Second-pass access identity/overflow differs'}
  foreach($i in 3..7){$null=ConvertTo-Phase8EditCostNumber $a[$i]}
  if([long]$a[5]-lt [long]$a[3]-or [long]$a[6]-lt [long]$a[4]-or $a[7]-cne $p[4]){throw 'Second-pass access monotonic/count differs'}
  $counts=[pscustomobject]@{constructor_shared=[long]$a[3];constructor_mutable=[long]$a[4];events_shared=([long]$a[5]-[long]$a[3]);events_mutable=([long]$a[6]-[long]$a[4]);total_shared=[long]$a[5];total_mutable=[long]$a[6]}
 }
 [pscustomobject]@{options=$p[3];events=[long]$p[4];ends=[long]$p[5];digest=$p[6];access=$counts}
}
function Read-Phase8SecondpassWorkload {
 param([string]$Directory)
 $c=Get-Content -LiteralPath (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
 $p=Get-Content -LiteralPath (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable
 if($p.exit_available-isnot [bool]-or -not $p.exit_available-or $p.stderr_complete-isnot [bool]-or -not $p.stderr_complete-or [string]$p.cleanup_error){throw 'Second-pass workload cleanup incomplete'}
 $r=Read-Phase8OwnedPayload ([IO.File]::ReadAllLines((Join-Path $Directory stdout.log))) $c @(Import-Csv (Join-Path $Directory cpu.csv)) $p -AllowEvents $true
 $lines=[IO.File]::ReadAllLines((Join-Path $Directory stderr.log))
 $proof=if($c.kind-cin @('cpu','symbol','access')){Read-Phase8SecondpassDiagnostics $lines $c}else{if($lines.Count){throw 'Second-pass resource unexpected stderr'};$null}
 $r|Add-Member event_proof $proof;$r|Add-Member variant $c.variant;$r
}
function Get-Phase8SecondpassCpuObservation {
 param($Process,[string]$RunId,[ValidateSet('READY','END')][string]$Point,[ref]$Peak)
 $Process.Refresh();$Peak.Value=[Math]::Max([long]$Peak.Value,$Process.PeakWorkingSet64)
 if($Peak.Value-gt 1500000000){throw 'Second-pass live working-set guard'}
 [pscustomobject]@{point=$Point;run_id=$RunId;user_100ns=$Process.UserProcessorTime.Ticks;kernel_100ns=$Process.PrivilegedProcessorTime.Ticks;observer_tick=[Diagnostics.Stopwatch]::GetTimestamp()}
}
function Assert-Phase8SecondpassBuild {
 param([string]$Repository,[string]$Manifest,[string]$DiagnosticBaseline,[string]$Candidate)
 $b=Get-Content -LiteralPath $Manifest -Raw|ConvertFrom-Json -AsHashtable;$head=(git -C $Repository rev-parse HEAD).Trim()
 $runtime=Get-Phase8SecondpassRuntime $b.variant $b.kind $DiagnosticBaseline $Candidate
 Assert-Phase8StackFreshBuild $b
 Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $head $runtime
 if($b.runtime_commit-cne $runtime-or $b.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $b.lock_sha256-cne (Get-FileHash (Join-Path $Repository Cargo.lock)).Hash-or $b.features-cne (@(Get-Phase8SecondpassFeatures $b.kind)-join ',')-or $b.debug-ne [int]($b.kind-ceq 'symbol')){throw 'Second-pass frozen build identity differs'}
 $pins=Get-Phase8StackRuntimePins $Repository $runtime
 if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Second-pass source inventory differs'}
 foreach($key in $pins.Keys){if($b.source_sha256[$key]-cne $pins[$key]){throw 'Second-pass Git source bytes differ'}}
 $overlays=@(Get-Phase8SecondpassOverlays $b.kind)
 if((Compare-Object -CaseSensitive @($overlays|Sort-Object) @($b.overlay_sha256.Keys|Sort-Object))){throw 'Second-pass overlay membership differs'}
 foreach($key in $overlays){$bytes=Read-Phase8GitBytes $Repository @('show',($b.controller_commit+':'+$key)) 'Second-pass frozen overlay unavailable';if($b.overlay_sha256[$key]-cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))){throw 'Second-pass overlay bytes differ'}}
 $base=Split-Path $Manifest -Parent;$binary=Join-Path $base ($b.kind+'.exe')
 if((Get-FileHash -LiteralPath $binary).Hash-cne $b.binary_sha256){throw 'Second-pass executable differs'}
 if($b.debug-and (Get-FileHash -LiteralPath (Join-Path $base ($b.kind+'.pdb'))).Hash-cne $b.pdb_sha256){throw 'Second-pass PDB differs'}
 $null=Get-Phase8SecondpassArtifact ([IO.File]::ReadAllLines((Join-Path $base ($b.kind+'-cargo.jsonl')))) $b.kind
 $b
}
function Assert-Phase8SecondpassSchedule {
 param([string]$Group,[object[]]$Schedule,[hashtable]$Results)
 $expected=@(Get-Phase8SecondpassSchedule $Group);$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($Schedule.Count-ne $expected.Count-or $Results.Count-ne $expected.Count){throw 'Second-pass schedule/result coverage differs'}
 for($i=0;$i-lt $expected.Count;$i++){
  foreach($key in 'sequence','fixture','route','cycle','variant','kind','iterations','warmups','directory'){if([string]$Schedule[$i].$key-cne [string]$expected[$i].$key){throw 'Second-pass schedule/order/work differs'}}
  if(-not $seen.Add([string]$Schedule[$i].directory)-or -not $Results.ContainsKey([string]$Schedule[$i].directory)){throw 'Second-pass occurrence differs'}
 }
}
function Get-Phase8SecondpassCpuComparison {
 param([object[]]$Schedule,[hashtable]$Results)
 Assert-Phase8SecondpassSchedule cpu $Schedule $Results
 foreach($fixture in 'mixed-1mb','mixed-10mb'){
  $proofs=@(foreach($s in $Schedule|Where-Object fixture -CEQ $fixture){
   $p=$Results[$s.directory].event_proof
   if(-not $p-or $p.access-or $p.options-cne '36254'-or $p.events-lt 1-or $p.ends-lt 0-or -not [string]$p.digest){throw 'Second-pass ordinary CPU proof/diagnostic identity differs'}
   [string]$p.options+'/'+$p.events+'/'+$p.ends+'/'+$p.digest
  })
  $proofs=@($proofs|Sort-Object -Unique)
  if($proofs.Count-ne 1){throw 'Second-pass raw event/range proof differs'}
 }
 $mapped=@(foreach($s in $Schedule){$copy=$s.PSObject.Copy();$copy.kind=$s.route+'-cpu';$copy})
 Get-Phase8GrowthCopyCpuComparison $mapped $Results
}
