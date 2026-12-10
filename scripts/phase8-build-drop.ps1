#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-consumer.ps1)
function Assert-Phase8BuildDropOutput {param([string]$Repository,[string]$Directory)
 $repo=[IO.Path]::GetFullPath($Repository);$p=Assert-Phase8DiagnosticScratchRoot $repo $Directory;$own=Join-Path $repo target/phase-08-build-drop-native
 if(-not $p.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))-or (Test-Path -LiteralPath $p)){throw 'Build/drop output requires fresh owned scratch'};$p
}
function Get-Phase8BuildDropBatch {param([string]$Fixture,[string]$Route)
 switch($Fixture+'/'+$Route){'mixed-1mb/build'{16}'mixed-1mb/drop'{64}'mixed-10mb/build'{1}'mixed-10mb/drop'{4}default{throw 'Native build/drop fixture/route differs'}}
}
function Get-Phase8BuildDropFeatures {param([string]$Kind) if($Kind-ceq 'native'){@('consumer-kernel')}else{Get-Phase8ConsumerFeatures $Kind}}
function Get-Phase8BuildDropExample {param([string]$Kind) if($Kind-ceq 'native'){'consumer_native'}else{Get-Phase8ConsumerExample $Kind}}
function Get-Phase8BuildDropOverlays {param([string]$Kind) @()}
function Get-Phase8BuildDropRuntime {param([string]$Variant,[string]$Kind,[string]$DiagnosticBaseline,[string]$Candidate)
 $mapped=if($Kind-ceq 'native'){'consumer'}else{$Kind};Get-Phase8ConsumerRuntime $Variant $mapped $DiagnosticBaseline $Candidate
}
function Get-Phase8BuildDropArtifact {param([string[]]$Lines,[string]$Kind,$Build)
 if($Kind-cne 'native'){return Get-Phase8ConsumerArtifact $Lines $Kind $Build}
 Assert-Phase8ConsumerArtifactOrigin $Lines consumer $Build consumer_native
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json -AsHashtable})
 foreach($r in $rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-cin @('consumer_native','mdedit_markdown','mdedit_core','pulldown_cmark')}){
  $expected=if($r.target.name-cin @('consumer_native','mdedit_markdown')){'consumer-kernel'}else{''}
  if((@($r.features|Sort-Object)-join ',')-cne $expected-or $r.profile.debuginfo-is [bool]-or [string]$r.profile.debuginfo-cne '1'-or $r.profile.overflow_checks-isnot [bool]-or $r.profile.overflow_checks){throw 'Native build/drop exact features/debug/overflow differ'}
  $r.features=@();$r.profile.debuginfo=0;if($r.target.name-ceq 'consumer_native'){$r.target.name='owned_payload_profile'}
 }
 Get-Phase8OwnedPayloadArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 20 -Compress}) parse-cpu
}
function Get-Phase8BuildDropSchedule {param([ValidateSet('diagnosis','native','cpu','controls','diagnostics')][string]$Group)
 if($Group-cin @('cpu','controls','diagnostics')){Get-Phase8ConsumerSchedule $Group;return}
 $seq=0;$variants=if($Group-ceq 'diagnosis'){@('baseline')}else{@('baseline','candidate')}
 foreach($f in 'mixed-1mb','mixed-10mb'){foreach($route in 'build','drop'){foreach($v in $variants){$seq++;[pscustomobject]@{sequence=$seq;fixture=$f;route=$route;cycle=0;variant=$v;kind='native';iterations=(Get-Phase8BuildDropBatch $f $route);warmups=1;directory=('{0}-{1:d2}-{2}-{3}-{4}'-f $Group,$seq,$v,$f,$route)}}}}
}
function Assert-Phase8BuildDropBuild {param([string]$Repository,[string]$Manifest,[string]$DiagnosticBaseline,[string]$Candidate)
 $b=Get-Content $Manifest -Raw|ConvertFrom-Json -AsHashtable;$runtime=Get-Phase8BuildDropRuntime $b.variant $b.kind $DiagnosticBaseline $Candidate
 Assert-Phase8StackFreshBuild $b;Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit ((git -C $Repository rev-parse HEAD).Trim()) $runtime
 if($b.runtime_commit-cne $runtime-or $b.features-cne (@(Get-Phase8BuildDropFeatures $b.kind)-join ',')-or $b.debug-ne [int]($b.kind-ceq 'native')-or $b.overlay_sha256.Count-or $b.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $b.lock_sha256-cne (Get-FileHash (Join-Path $Repository Cargo.lock)).Hash){throw 'Build/drop frozen build differs'}
 $pins=Get-Phase8StackRuntimePins $Repository $runtime;if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Build/drop source membership differs'};foreach($k in $pins.Keys){if($pins[$k]-cne $b.source_sha256[$k]){throw 'Build/drop Git source differs'}}
 $base=Split-Path $Manifest -Parent;if((Get-FileHash (Join-Path $base ($b.kind+'.exe'))).Hash-cne $b.binary_sha256){throw 'Build/drop executable differs'}
 if($b.kind-ceq 'native'){if((Get-FileHash (Join-Path $base native.pdb)).Hash-cne $b.pdb_sha256){throw 'Build/drop PDB differs'};$null=Get-Phase8StackPdbIdentity ([IO.File]::ReadAllBytes((Join-Path $base native.exe))) ([IO.File]::ReadAllBytes((Join-Path $base native.pdb)))}
 $null=Get-Phase8BuildDropArtifact ([IO.File]::ReadAllLines((Join-Path $base ($b.kind+'-cargo.jsonl')))) $b.kind $b;$b
}
function Read-Phase8BuildDropProtocol {param([string[]]$Lines,$Capture,[object[]]$Cpu,$Process)
 $c=$Capture;$id=$c.run_id;$n=Get-Phase8BuildDropBatch $c.fixture $c.route;$f=Get-Phase8OwnedPayloadFixture $c.fixture
 if($c.kind-cne 'native'-or $c.mode-cne 'cpu'-or $c.iterations-ne $n-or $c.policy-cne 'optimized'-or $Lines.Count-ne 5){throw 'Native build/drop batch identity differs'}
 $h=$Lines[0]-split ',';$e=$Lines[2]-split ',';$p=$Lines[3]-split ','
 if($h.Count-ne 14-or ($h[0..9]-join ',')-cne "NATIVE,1,$id,$($c.pid),$($c.fixture),$($c.route),$n,$($f[0]),$($f[1]),36254"-or $Lines[1]-cne "READY,1,$id"-or $Lines[4]-cne "DONE,1,$id"-or $e.Count-ne 6-or ($e[0..3]-join ',')-cne "END,1,$id,$n"-or $e[5]-cne $h[13]-or $p.Count-ne 7-or ($p-join ',')-cne "PROOF,1,$id,$($f[1]),$($h[13]),$($f[0]),$n"){throw 'Native source/work/proof framing differs'}
 $event=ConvertTo-Phase8ConsumerEventProof ($h[9..12]-join ',');$null=ConvertTo-Phase8EditCostDigest $h[13]
 $cc=$c.Clone();$cc.route='parse'
 $wire=@("PAYLOAD,1,$id,$($c.pid),$($c.fixture),parse,optimized,$n,1,$($f[0]),$($f[1]),0,0",$Lines[1],"END,1,$id,$n,$($e[4]),0,0,0,0,0,0,$($f[1])","PROOF,1,$id,$($f[1]),$($h[13]),$($f[0])",$Lines[4])
 $r=Read-Phase8OwnedPayload $wire $cc $Cpu $Process
 $r.route=$c.route;$r|Add-Member variant $c.variant;$r|Add-Member batch_size $n;$r|Add-Member event_proof $event;$r
}
function Read-Phase8BuildDropWorkload {param([string]$Directory)
 $c=Get-Content (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
 if($c.kind-cne 'native'){return Read-Phase8ConsumerWorkload $Directory}
 $p=Get-Content (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable
 if(-not $p.exit_available-or -not $p.stderr_complete-or [string]$p.cleanup_error-or [IO.File]::ReadAllText((Join-Path $Directory stderr.log)).Length){throw 'Native build/drop cleanup/stderr differs'}
 Read-Phase8BuildDropProtocol ([IO.File]::ReadAllLines((Join-Path $Directory stdout.log))) $c @(Import-Csv (Join-Path $Directory cpu.csv)) $p
}
function Save-Phase8BuildDropRejection {param([string]$Repository,[string]$Directory,[string]$BuildManifest,$Schedule,[string]$Controller,[string]$Runtime,[string]$ErrorText)
 $out=Assert-Phase8BuildDropOutput $Repository $Directory;New-Item -ItemType Directory $out|Out-Null
 $exists=Test-Path -LiteralPath $BuildManifest -PathType Leaf;$hash=''
 if($exists){$bytes=[IO.File]::ReadAllBytes($BuildManifest);[IO.File]::WriteAllBytes((Join-Path $out rejected-build.json),$bytes);$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))}
 $r=[ordered]@{schema=1;status='rejected';run_id=[guid]::NewGuid().ToString('N');controller_commit=$Controller;source_commit=$Runtime;sequence=$Schedule.sequence;fixture=$Schedule.fixture;route=$Schedule.route;variant=$Schedule.variant;kind=$Schedule.kind;iterations=$Schedule.iterations;build_manifest=$BuildManifest;manifest_available=[bool]$exists;manifest_sha256=$hash;error=$ErrorText}
 $r|ConvertTo-Json -Depth 5|Set-Content (Join-Path $out prelaunch.json);$r
}

function Read-Phase8BuildDropNativeParts {param([string]$Directory,[switch]$Extract)
 $zip=[IO.Compression.ZipFile]::OpenRead((Join-Path $Directory profile.sleepy))
 try{
  if((Compare-Object -CaseSensitive @($zip.Entries.FullName|Sort-Object) @('Callstacks.txt','IPCounts.txt','Stats.txt','Symbols.txt','Version 0.90 required'))){throw 'Build/drop native native parts/minidump differ'}
  if($Extract){foreach($e in $zip.Entries){$reader=[IO.StreamReader]::new($e.Open());try{[IO.File]::WriteAllText((Join-Path $Directory $e.FullName),$reader.ReadToEnd())}finally{$reader.Dispose()}}}
 }finally{$zip.Dispose()}
}
function Read-Phase8BuildDropValidation {param([string]$Directory,$Capture,$Process,[switch]$ExtractNativeParts)
 if($null-eq $Capture){$Capture=Get-Content (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable}
 if($null-eq $Process){$Process=Get-Content (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable}
 $r=Read-Phase8BuildDropWorkload $Directory;$n=$null
 if($Capture.kind-ceq 'native'){$n=Read-Phase8BuildDropNative $Directory $Capture $Process $r -ExtractParts:$ExtractNativeParts}
 [pscustomobject]@{result=$r;native=$n}
}
function Read-Phase8BuildDropNative {param([string]$Directory,$Capture,$Process,$Result,[switch]$ExtractParts)
 Read-Phase8BuildDropNativeParts $Directory -Extract:$ExtractParts
 $sampler=Get-Content (Join-Path $Directory sampler.json) -Raw|ConvertFrom-Json -AsHashtable
 $authority=Get-Content (Join-Path $PSScriptRoot ../docs/performance/2026-12-07-stack-cpu/native-tools.json) -Raw|ConvertFrom-Json -AsHashtable
 . (Join-Path $PSScriptRoot phase8-secondpass-evidence.ps1)
 Assert-Phase8SecondpassSamplerTools $sampler $authority
 $cpu=@(Import-Csv (Join-Path $Directory cpu.csv));$wait=([decimal]$cpu[0].observer_tick-[decimal]$sampler.start_observer_tick)/[decimal]$Process.stopwatch_frequency
 if($Capture.attach_delay_ms-ne 1000-or $wait-lt 0.9D-or $wait-ge 90D){throw 'Native sampler attach interval differs'}
 Read-Phase8StackNative $Directory $Capture $Process $Result $authority.files['sleepy/app/sleepy.exe'] consumer_native
}
