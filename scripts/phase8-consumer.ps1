#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-secondpass.ps1)
function Assert-Phase8ConsumerOutput {
 param([string]$Repository,[string]$Directory)
 $repo=[IO.Path]::GetFullPath($Repository);$path=Assert-Phase8DiagnosticScratchRoot $repo $Directory
 $own=Join-Path $repo target/phase-08-consumer-build-drop
 if(-not $path.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))-or (Test-Path -LiteralPath $path)){throw 'Consumer output requires fresh owned scratch'};$path
}
function Get-Phase8ConsumerFeatures { param([string]$Kind) if($Kind-ceq 'consumer'){@('consumer-kernel')}elseif($Kind-ceq 'cpu'){@()}elseif($Kind-cin @('parse-allocation','constructor-growth')){Get-Phase8OwnedPayloadFeatures $Kind}else{throw 'Consumer kind differs'} }
function Get-Phase8ConsumerExample { param([string]$Kind) if($Kind-ceq 'consumer'){'consumer_cpu'}else{Get-Phase8SecondpassExample $Kind} }
function Get-Phase8ConsumerOverlays { param([string]$Kind) @() }
function Get-Phase8ConsumerRuntime { param([string]$Variant,[string]$Kind,[string]$DiagnosticBaseline,[string]$Candidate)
 $null=Get-Phase8ConsumerFeatures $Kind
 if($Variant-cnotin @('baseline','candidate')){throw 'Consumer variant differs'}
 $r=if($Variant-ceq 'baseline'){$DiagnosticBaseline}else{$Candidate};if($r-cnotmatch '\A[a-f0-9]{40}\z'){throw 'Consumer frozen source required'};$r
}
function Get-Phase8ConsumerArtifact { param([string[]]$Lines,[string]$Kind,$Build=$null)
 if($null-eq $Build){throw 'Consumer artifact requires its frozen build recipe'};Assert-Phase8ConsumerArtifactOrigin $Lines $Kind $Build
 if($Kind-cne 'consumer'){return Get-Phase8SecondpassArtifact $Lines $Kind}
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json -AsHashtable})
 $p=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'consumer_cpu'})
 $o=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'mdedit_markdown'})
 if($p.Count-ne 1-or $o.Count-ne 1-or (@($p[0].target.kind)-join ',')-cne 'example'-or $p[0].package_id-cne $o[0].package_id-or ([string]$p[0].executable).Replace('\','/').Split('/')[-1]-cne 'consumer_cpu.exe'){throw 'Consumer original producer identity differs'}
 foreach($r in $rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-cin @('consumer_cpu','mdedit_markdown','mdedit_core','pulldown_cmark')}){
  $expected=if($r.target.name-cin @('consumer_cpu','mdedit_markdown')){'consumer-kernel'}else{''}
  if((@($r.features|Sort-Object)-join ',')-cne $expected-or $null-eq $r.profile.debuginfo-or $r.profile.debuginfo-is [bool]-or [string]$r.profile.debuginfo-cne '0'-or $r.profile.overflow_checks-isnot [bool]-or $r.profile.overflow_checks){throw 'Consumer exact recipe/features differ'}
  $r.features=@();if($r.target.name-ceq 'consumer_cpu'){$r.target.name='owned_payload_profile'}
 }
 Get-Phase8OwnedPayloadArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 20 -Compress}) parse-cpu
}
function Get-Phase8ConsumerSchedule { param([ValidateSet('diagnosis','cpu','stages','controls','diagnostics')][string]$Group)
 if($Group-cin @('cpu','controls','diagnostics')){Get-Phase8SecondpassSchedule $Group;return}
 $seq=0
 foreach($f in 'mixed-1mb','mixed-10mb'){foreach($route in 'build','drop'){foreach($cycle in 1..3){
  $variants=if($Group-ceq 'diagnosis'){@('baseline')}else{@('baseline','candidate','candidate','baseline')}
  foreach($v in $variants){$seq++;[pscustomobject]@{sequence=$seq;fixture=$f;route=$route;cycle=$cycle;variant=$v;kind='consumer';iterations=16;warmups=1;directory=('{0}-{1:d2}-{2}-{3}-{4}'-f $Group,$seq,$v,$f,$route)}}
 }}}
}
function Read-Phase8ConsumerProtocol { param([string[]]$Lines,$Capture,[object[]]$Cpu,$Process)
 $c=$Capture;$p=$Process;$id=[string]$c.run_id;$n=[int]$c.iterations
 if($c.schema-ne 1-or $c.protocol-ne 1-or $c.formal-isnot [bool]-or -not $c.formal-or $id-cnotmatch '\A[a-f0-9]{32}\z'-or $c.pid-lt 1-or $c.kind-cne 'consumer'-or $c.mode-cne 'cpu'-or $c.route-cnotin @('build','drop')-or $n-lt 1-or $n-gt 64){throw 'Consumer capture identity differs'}
 if($p.status-cne 'completed'-or $p.run_id-cne $id-or $p.pid-ne $c.pid-or $p.exit_available-isnot [bool]-or -not $p.exit_available-or $p.exit_code-ne 0-or $p.stderr_complete-isnot [bool]-or -not $p.stderr_complete-or [string]$p.cleanup_error-or $p.done-isnot [bool]-or -not $p.done){throw 'Consumer exit/cleanup identity differs'}
 foreach($k in 'process_creation_100ns','process_exit_100ns','stopwatch_frequency','observed_peak_working_set_bytes'){$v=ConvertTo-Phase8EditCostNumber ([string]$p.$k);if($v-le 0){throw 'Consumer lifetime/clock/peak unavailable'}}
 if([decimal]$p.process_exit_100ns-le [decimal]$p.process_creation_100ns){throw 'Consumer lifetime ordering differs'}
 if($p.timeout_seconds-ne (Get-Phase8ConsumerGuardSeconds $c.controller_commit)-or $p.max_working_set_bytes-ne 1500000000-or $p.shutdown_grace_seconds-ne 5-or $p.observed_peak_working_set_bytes-gt 1500000000-or $p.logical_processors-lt 1-or $p.logical_processors-gt 1024-or [string]$p.error){throw 'Consumer process guard differs'}
 [decimal]$duration=0
 if(-not [decimal]::TryParse([string]$p.elapsed_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$duration)-or $duration-le 0-or $duration-gt (1000D*$p.timeout_seconds+5000D)){throw 'Consumer elapsed envelope differs'}
 $life=100D*([decimal]$p.process_exit_100ns-[decimal]$p.process_creation_100ns)
 if($life-gt $duration*1e6D+31250000D){throw 'Consumer lifetime envelope differs'}
 $f=Get-Phase8OwnedPayloadFixture $c.fixture
 if($Lines.Count-ne (2+3*$n)-or $Lines[-1]-cne "DONE,1,$id"){throw 'Consumer wire membership differs'}
 $h=$Lines[0]-split ','
 if($h.Count-ne 14-or ($h[0..9]-join ',')-cne "CONSUMER,1,$id,$($c.pid),$($c.fixture),$($c.route),$n,$($f[0]),$($f[1]),36254"){throw 'Consumer source/header differs'}
 foreach($j in 10,11){$null=ConvertTo-Phase8EditCostNumber $h[$j]};foreach($j in 12,13){$null=ConvertTo-Phase8EditCostDigest $h[$j]}
 if([decimal]$h[10]-le 0-or 2D*[decimal]$h[11]-gt [decimal]$h[10]){throw 'Consumer event proof differs'}
 if($Cpu.Count-ne 2*$n){throw 'Consumer CPU window coverage differs'}
 $user=0D;$kernel=0D;$wall=0D;$elapsed=0D;$previous=$null
 for($i=1;$i-le $n;$i++){
  $offset=1+3*($i-1);$e=$Lines[$offset+1]-split ','
  if($Lines[$offset]-cne "READY,1,$id,$i"-or $e.Count-ne 5-or ($e[0..3]-join ',')-cne "END,1,$id,$i"-or $Lines[$offset+2]-cne "PROOF,1,$id,$i,$($h[13])"){throw 'Consumer window sequence/proof differs'}
  $w=ConvertTo-Phase8EditCostNumber $e[4];if($w-le 0){throw 'Consumer empty work window'};$wall+=$w
  $a=$Cpu[2*($i-1)];$b=$Cpu[2*($i-1)+1]
  if($a.point-cne 'READY'-or $b.point-cne 'END'-or $a.run_id-cne $id-or $b.run_id-cne $id-or [string]$a.iteration-cne [string]$i-or [string]$b.iteration-cne [string]$i){throw 'Consumer CPU window identity differs'}
  foreach($r in @($a,$b)){foreach($k in 'user_100ns','kernel_100ns','observer_tick'){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$k)};if($previous-and ([decimal]$r.user_100ns-lt [decimal]$previous.user_100ns-or [decimal]$r.kernel_100ns-lt [decimal]$previous.kernel_100ns-or [decimal]$r.observer_tick-le [decimal]$previous.observer_tick)){throw 'Consumer CPU windows overlap or move backwards'};$previous=$r}
  $user+=100D*([decimal]$b.user_100ns-[decimal]$a.user_100ns);$kernel+=100D*([decimal]$b.kernel_100ns-[decimal]$a.kernel_100ns);$elapsed+=1e9D*([decimal]$b.observer_tick-[decimal]$a.observer_tick)/[decimal]$p.stopwatch_frequency
  $observed=1e9D*([decimal]$b.observer_tick-[decimal]$a.observer_tick)/[decimal]$p.stopwatch_frequency
  if($w-gt $observed+1000D){throw 'Consumer work exceeds observed window'}
  $null=Get-Phase8EditCostCpuDelta $a $b $observed ([int]$p.logical_processors)
 }
 if($elapsed-gt $duration*1e6D+31250000D-or $wall-gt $life+31250000D){throw 'Consumer windows exceed process envelope'}
 $span=1e9D*([decimal]$Cpu[-1].observer_tick-[decimal]$Cpu[0].observer_tick)/[decimal]$p.stopwatch_frequency
 if($span-gt $life+31250000D-or $span-gt $duration*1e6D+31250000D){throw 'Consumer inter-window span exceeds process envelope'}
 [pscustomobject]@{variant=$c.variant;fixture=$c.fixture;route=$c.route;mode='cpu';iterations=$n;warmups=1;window_count=$n;source_digest=$h[8];syntax_digest=$h[13];event_proof=($h[9..12]-join ',');user_ns=$user;kernel_ns=$kernel;process_ns=$user+$kernel;work_wall_ns=$wall;collector_elapsed_ns=$elapsed;observed_peak_working_set_bytes=$p.observed_peak_working_set_bytes}
}
function Read-Phase8ConsumerWorkload { param([string]$Directory)
 $c=Get-Content (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
 if($c.kind-cne 'consumer'){return Read-Phase8SecondpassWorkload $Directory}
 $p=Get-Content (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable
 if([IO.File]::ReadAllText((Join-Path $Directory stderr.log)).Length){throw 'Consumer unexpected stderr'}
 Read-Phase8ConsumerProtocol ([IO.File]::ReadAllLines((Join-Path $Directory stdout.log))) $c @(Import-Csv (Join-Path $Directory cpu.csv)) $p
}
function Assert-Phase8ConsumerBuild { param([string]$Repository,[string]$Manifest,[string]$DiagnosticBaseline,[string]$Candidate)
 $b=Get-Content -LiteralPath $Manifest -Raw|ConvertFrom-Json -AsHashtable;$head=(git -C $Repository rev-parse HEAD).Trim()
 $runtime=Get-Phase8ConsumerRuntime $b.variant $b.kind $DiagnosticBaseline $Candidate
 Assert-Phase8StackFreshBuild $b
 Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit $head $runtime
 if($b.runtime_commit-cne $runtime-or $b.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $b.lock_sha256-cne (Get-FileHash (Join-Path $Repository Cargo.lock)).Hash-or $b.features-cne (@(Get-Phase8ConsumerFeatures $b.kind)-join ',')-or $b.debug-ne 0-or $b.overlay_sha256.Count){throw 'Consumer frozen build differs'}
 $pins=Get-Phase8StackRuntimePins $Repository $runtime
 if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Consumer source inventory differs'};foreach($k in $pins.Keys){if($pins[$k]-cne $b.source_sha256[$k]){throw 'Consumer Git source differs'}}
 $base=Split-Path $Manifest -Parent
 if((Get-FileHash (Join-Path $base ($b.kind+'.exe'))).Hash-cne $b.binary_sha256){throw 'Consumer binary differs'}
 $null=Get-Phase8ConsumerArtifact ([IO.File]::ReadAllLines((Join-Path $base ($b.kind+'-cargo.jsonl')))) $b.kind $b
 $b
}
function ConvertTo-Phase8ConsumerRecordedPath([string]$Path){
 $p=[regex]::Replace($Path.Replace('\','/'),'/{2,}','/');if($p-cmatch '^/[A-Za-z]:/'){$p=$p.Substring(1)}
 if($p-cnotmatch '\A(?:[A-Za-z]:/|/)' -or $p-cmatch '(^|/)\.\.?(/|$)'){throw 'Consumer recorded path is not absolute/canonical'};$p.TrimEnd('/')
}
function Assert-Phase8ConsumerArtifactOrigin {param([string[]]$Lines,[string]$Kind,$Build,[string]$ExampleName='')
 $buildArguments=@($Build.cargo_arguments);$paths=@{}
 foreach($key in '--manifest-path','--target-dir'){$at=[Array]::IndexOf($buildArguments,$key);if($at-lt 0-or $at+1-ge $buildArguments.Count-or @($buildArguments|Where-Object {$_-ceq $key}).Count-ne 1){throw 'Consumer original build path argument differs'};$paths[$key]=ConvertTo-Phase8ConsumerRecordedPath $buildArguments[$at+1]}
 $manifest=$paths['--manifest-path'];if(-not $manifest.EndsWith('/Cargo.toml',[StringComparison]::Ordinal)){throw 'Consumer workspace manifest differs'}
 $owner=$manifest.Substring(0,$manifest.Length-11)+'/crates/mdedit-markdown';$example=if($ExampleName){$ExampleName}else{Get-Phase8ConsumerExample $Kind}
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json -AsHashtable});$producer=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq $example});$lib=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'mdedit_markdown'})
 if($producer.Count-ne 1-or $lib.Count-ne 1){throw 'Consumer original owner membership differs'}
 foreach($row in @($producer[0],$lib[0])){
  if($row.package_id-cnotmatch '\Apath\+(file:.*)#(?:mdedit-markdown@)?0\.1\.0\z'){throw 'Consumer original package differs'}
  $packagePath=ConvertTo-Phase8ConsumerRecordedPath ([Uri]$Matches[1]).LocalPath
  $tail=if($row.target.name-ceq $example){'/examples/'+$example+'.rs'}else{'/src/lib.rs'}
  if($packagePath-cne $owner-or (ConvertTo-Phase8ConsumerRecordedPath $row.target.src_path)-cne ($owner+$tail)){throw 'Consumer original checkout/source differs'}
 }
 $exe=$paths['--target-dir']+'/'+$Build.recipe.target+'/release/examples/'+$example+'.exe'
 if((ConvertTo-Phase8ConsumerRecordedPath $producer[0].executable)-cne $exe){throw 'Consumer original executable target directory differs'}
}
function Save-Phase8ConsumerRejection {param([string]$Repository,[string]$Directory,[string]$BuildManifest,$Schedule,[string]$Controller,[string]$Runtime,[string]$ErrorText)
 $out=Assert-Phase8ConsumerOutput $Repository $Directory;New-Item -ItemType Directory $out|Out-Null
 $exists=Test-Path -LiteralPath $BuildManifest -PathType Leaf;$hash=''
 if($exists){$bytes=[IO.File]::ReadAllBytes($BuildManifest);[IO.File]::WriteAllBytes((Join-Path $out rejected-build.json),$bytes);$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))}
 $r=[ordered]@{schema=1;status='rejected';run_id=[guid]::NewGuid().ToString('N');controller_commit=$Controller;source_commit=$Runtime;sequence=$Schedule.sequence;fixture=$Schedule.fixture;route=$Schedule.route;variant=$Schedule.variant;kind=$Schedule.kind;iterations=$Schedule.iterations;build_manifest=$BuildManifest;manifest_available=[bool]$exists;manifest_sha256=$hash;error=$ErrorText}
 $r|ConvertTo-Json -Depth 5|Set-Content (Join-Path $out prelaunch.json);$r
}
function Assert-Phase8ConsumerRejection {param($Record,$Schedule,[string]$Controller,[string]$ErrorText,[string]$Directory)
 if($Record.schema-ne 1-or $Record.status-cne 'rejected'-or $Record.run_id-cnotmatch '\A[a-f0-9]{32}\z'-or $Record.controller_commit-cne $Controller-or $Record.source_commit-cnotmatch '\A[a-f0-9]{40}\z'-or -not $ErrorText-or $Record.error-cne $ErrorText-or -not $Record.build_manifest-or $Record.manifest_available-isnot [bool]){throw 'Consumer prelaunch identity differs'}
 foreach($k in 'sequence','fixture','route','variant','kind','iterations'){if([string]$Record.$k-cne [string]$Schedule.$k){throw 'Consumer prelaunch scheduled work differs'}}
 foreach($name in 'capture.json','process.json','verification.json'){if(Test-Path (Join-Path $Directory $name)){throw 'Consumer prelaunch rejection invented child outcome'}}
 $snapshot=Join-Path $Directory rejected-build.json
 if($Record.manifest_available){if($Record.manifest_sha256-cnotmatch '\A[A-F0-9]{64}\z'-or (Get-FileHash $snapshot).Hash-cne $Record.manifest_sha256){throw 'Consumer rejected manifest snapshot differs'}}elseif($Record.manifest_sha256-or (Test-Path $snapshot)){throw 'Consumer absent manifest acquired snapshot'}
}
function Assert-Phase8ConsumerChronology {param([object[]]$Rows)
 $last=0D;$rank=-1;$groups=@('diagnosis','cpu','stages','controls','diagnostics')
 foreach($r in $Rows){$index=[Array]::IndexOf($groups,[string]$r.group);$start=ConvertTo-Phase8EditCostNumber ([string]$r.start);$end=ConvertTo-Phase8EditCostNumber ([string]$r.end)
  if($index-lt $rank-or $index-lt 0-or $end-le $start-or $start-lt $last){throw 'Consumer frozen-order/all-attempt lifetime differs'};$rank=$index;$last=$end
 }
}
function Get-Phase8ConsumerGuardSeconds {
 param([string]$Controller,[string]$Repository=(Split-Path $PSScriptRoot -Parent))
 if($Controller-cnotmatch '\A[a-f0-9]{40}\z'){throw 'Consumer guard requires frozen collector revision'}
 $repo=[IO.Path]::GetFullPath($Repository);$key=$repo+'/'+$Controller
 if($null-eq $script:phase8ConsumerGuardCache){$script:phase8ConsumerGuardCache=@{}}
 if($script:phase8ConsumerGuardCache.ContainsKey($key)){return $script:phase8ConsumerGuardCache[$key]}
 $bytes=Read-Phase8GitBytes $repo @('show',($Controller+':scripts/profile-phase8-consumer.ps1')) 'Consumer guard collector source unavailable'
 $source=[Text.Encoding]::UTF8.GetString($bytes)
 $declared=@([regex]::Matches($source,'(?<![A-Za-z0-9_])timeout_seconds=(90|180)(?=;)'))
 $enforced=@([regex]::Matches($source,'\$watch\.Elapsed\.TotalSeconds-ge (90|180)-or'))
 if($declared.Count-ne 1-or $enforced.Count-ne 1-or $declared[0].Groups[1].Value-cne $enforced[0].Groups[1].Value){throw 'Consumer collector guard generation unrecognized'}
 $value=[int]$declared[0].Groups[1].Value;$script:phase8ConsumerGuardCache[$key]=$value;$value
}
function ConvertTo-Phase8ConsumerEventProof {
 param($Proof)
 if($Proof-is [string]){$parts=$Proof-split ','}elseif($null-ne $Proof){$parts=@([string]$Proof.options,[string]$Proof.events,[string]$Proof.ends,[string]$Proof.digest)}else{throw 'Consumer event proof missing'}
 if($parts.Count-ne 4-or $parts[0]-cne '36254'){throw 'Consumer normalized options differ'}
 $events=ConvertTo-Phase8EditCostNumber $parts[1];$ends=ConvertTo-Phase8EditCostNumber $parts[2];$null=ConvertTo-Phase8EditCostDigest $parts[3]
 if($events-le 0-or 2D*$ends-gt $events){throw 'Consumer normalized event/end counts differ'}
 $parts-join ','
}
function Assert-Phase8ConsumerEventProofs {
 param([object[]]$Rows)
 if(-not $Rows.Count){throw 'Consumer cross-group event proof coverage empty'}
 foreach($fixture in @($Rows.fixture|Sort-Object -Unique)){
  $values=@($Rows|Where-Object fixture -CEQ $fixture|ForEach-Object {ConvertTo-Phase8ConsumerEventProof $_.event_proof}|Sort-Object -Unique)
  if($values.Count-ne 1){throw 'Consumer cross-group event proof differs'}
 }
}
