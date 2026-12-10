#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-build-drop.ps1)
function Assert-Phase8BuilderAssemblyOutput {param([string]$Repository,[string]$Directory)
 $repo=[IO.Path]::GetFullPath($Repository);$p=Assert-Phase8DiagnosticScratchRoot $repo $Directory;$own=Join-Path $repo target/phase-08-builder-assembly
 if(-not $p.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))-or (Test-Path -LiteralPath $p)){throw 'Assembly output requires fresh owned scratch'};$p
}
function Get-Phase8BuilderAssemblyScopes {@('frames','tag_payload','leaf_payload','child_push_shallow','child_push_deep','child_finish','other','total')}
function Get-Phase8BuilderAssemblyBatch {param([string]$Fixture,[string]$Route)
 if($Route-cne 'build'){throw 'Assembly native route differs'};Get-Phase8BuildDropBatch $Fixture $Route
}
function Get-Phase8BuilderAssemblyFeatures {param([string]$Kind)
 switch -CaseSensitive($Kind){native{@('builder-stack-labels','consumer-kernel')}'native-control'{@('consumer-kernel')}'builder-requests'{@('builder-assembly-profiling','consumer-kernel')}default{Get-Phase8BuildDropFeatures $Kind}}
}
function Get-Phase8BuilderAssemblyExample {param([string]$Kind)
 if($Kind-cin @('native','native-control')){'consumer_native'}elseif($Kind-ceq 'builder-requests'){'builder_requests'}else{Get-Phase8BuildDropExample $Kind}
}
function Get-Phase8BuilderAssemblyCargoArguments {param($Recipe,[string]$Kind,[string]$ManifestPath,[string]$TargetDirectory)
 $a=@('build','--release','--offline','--locked','--message-format=json-render-diagnostics','--manifest-path',$ManifestPath,'--target-dir',$TargetDirectory,'-p','mdedit-markdown','--example',(Get-Phase8BuilderAssemblyExample $Kind),'--no-default-features')
 $features=@(Get-Phase8BuilderAssemblyFeatures $Kind);if($features.Count){$a+=@('--features',($features-join ','))}
 $a+=@('--target',$Recipe.target,'--config',('build.rustc='+($Recipe.compiler_executable.Replace('\','/')|ConvertTo-Json -Compress)))
 foreach($key in $Recipe.settings.Keys){$a+=@('--config',('profile.release.'+$key.Replace('_','-')+'='+($Recipe.settings[$key]|ConvertTo-Json -Compress)))};$a
}
function Assert-Phase8BuilderAssemblyCargoCommand {param($Build,[string]$Kind)
 Assert-Phase8StackFreshBuild @{schema=2;recipe=$Build.recipe;debug=[int]($Kind-cin @('native','native-control'))}
 if($Build.recipe.compiler_executable-cnotmatch '\A[A-Za-z]:[\\/].+\.exe\z'){throw 'Assembly compiler command path differs'}
 $actualArguments=@($Build.cargo_arguments);$paths=@()
 foreach($key in '--manifest-path','--target-dir'){$at=[Array]::IndexOf($actualArguments,$key);if($at-lt 0-or $at+1-ge $actualArguments.Count-or @($actualArguments|Where-Object {$_-ceq $key}).Count-ne 1){throw 'Assembly command path coverage differs'};$paths+=@([string]$actualArguments[$at+1])}
 $expected=@(Get-Phase8BuilderAssemblyCargoArguments $Build.recipe $Kind $paths[0] $paths[1])
 if($actualArguments.Count-ne $expected.Count){throw 'Assembly exact Cargo command differs'}
 for($i=0;$i-lt $actualArguments.Count;$i++){if($actualArguments[$i]-isnot [string]-or $actualArguments[$i]-cne $expected[$i]){throw 'Assembly exact Cargo command differs'}}
}
function Move-Phase8BuilderAssemblyWindow {param([string]$State,[string]$Line,[string]$RunId)
 if($State-cnotin @('before-ready','working','proof','done')-or $State-ceq 'done'){throw 'Assembly output after DONE/invalid state'}
 if($Line-ceq "READY,1,$RunId"){if($State-cne 'before-ready'){throw 'Assembly duplicate/out-of-order READY'};return 'working'}
 if($Line.StartsWith("END,1,$RunId,",[StringComparison]::Ordinal)){if($State-cne 'working'){throw 'Assembly duplicate/out-of-order END'};return 'proof'}
 if($Line-ceq "DONE,1,$RunId"){if($State-cne 'proof'){throw 'Assembly DONE before END'};return 'done'};$State
}
function Assert-Phase8BuilderAssemblyGuard {param([double]$Elapsed,[long]$Peak,[bool]$Done,[double]$DoneAt)
 if($Elapsed-ge 90-or $Peak-gt 1500000000-or ($Done-and $Elapsed-$DoneAt-ge 5)){throw 'Assembly deadline/memory/shutdown guard'}
}
function Get-Phase8BuilderAssemblyFailureIdentity {param([string]$Message,[string]$Directory)
 if(-not $Message-or -not $Directory){throw 'Assembly failure identity missing'}
 $path=$Directory.Replace('\','/').TrimEnd('/');$normalized=$Message.Replace('\','/').Replace($path,'{capture}',(Get-Phase8DiagnosticScratchComparison))
 'assembly-validation-v1|'+$normalized
}
function Get-Phase8BuilderAssemblyOverlays {param([string]$Kind) @()}
function Get-Phase8BuilderAssemblyRuntime {param([string]$Variant,[string]$Kind,[string]$DiagnosticBaseline,[string]$Candidate)
 if($Kind-cnotin @('cpu','native','native-control','builder-requests','parse-allocation','constructor-growth')){throw 'Assembly kind differs'}
 $mapped=if($Kind-cin @('native','native-control','builder-requests')){'native'}else{$Kind};Get-Phase8BuildDropRuntime $Variant $mapped $DiagnosticBaseline $Candidate
}
function Get-Phase8BuilderAssemblySchedule {param([ValidateSet('diagnosis-native','diagnosis-requests','cpu','controls','diagnostics','requests','native')][string]$Group)
 if($Group-cin @('cpu','controls','diagnostics')){Get-Phase8BuildDropSchedule $Group;return}
 $seq=0
 if($Group-ceq 'diagnosis-native'){
  foreach($f in 'mixed-1mb','mixed-10mb'){foreach($kind in 'native-control','native'){$seq++;[pscustomobject]@{sequence=$seq;fixture=$f;route='build';cycle=0;variant='baseline';kind=$kind;iterations=(Get-Phase8BuildDropBatch $f build);warmups=1;directory=('{0}-{1:d2}-baseline-{2}-{3}'-f $Group,$seq,$f,$kind)}}};return
 }
 $fixtures=if($Group-ceq 'native'){@('mixed-1mb','mixed-10mb')}else{@(Get-Phase8OwnedPayloadFixtures)}
 $variants=if($Group-ceq 'diagnosis-requests'){@('baseline')}else{@('baseline','candidate')}
 foreach($f in $fixtures){foreach($v in $variants){$seq++;$native=$Group-ceq 'native';[pscustomobject]@{sequence=$seq;fixture=$f;route=$(if($native){'build'}else{'assembly'});cycle=0;variant=$v;kind=$(if($native){'native'}else{'builder-requests'});iterations=$(if($native){Get-Phase8BuildDropBatch $f build}else{1});warmups=1;directory=('{0}-{1:d2}-{2}-{3}'-f $Group,$seq,$v,$f)}}}
}
function Get-Phase8BuilderAssemblyArtifact {param([string[]]$Lines,[string]$Kind,$Build)
 Assert-Phase8BuilderAssemblyCargoCommand $Build $Kind
 if($Kind-cnotin @('native','native-control','builder-requests')){return Get-Phase8BuildDropArtifact $Lines $Kind $Build}
 $example=Get-Phase8BuilderAssemblyExample $Kind;Assert-Phase8ConsumerArtifactOrigin $Lines consumer $Build $example
 $features=@(Get-Phase8BuilderAssemblyFeatures $Kind);$buildArguments=@($Build.cargo_arguments);$at=[Array]::IndexOf($buildArguments,'--features')
 if($at-lt 0-or $at+1-ge $buildArguments.Count-or @($buildArguments|Where-Object {$_-ceq '--features'}).Count-ne 1-or $buildArguments[$at+1]-cne ($features-join ',')-or @($buildArguments|Where-Object {$_-ceq '--no-default-features'}).Count-ne 1){throw 'Assembly feature command differs'}
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json -AsHashtable});$debug=[int]($Kind-cne 'builder-requests')
 foreach($r in $rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-cin @($example,'mdedit_markdown','mdedit_core','pulldown_cmark')}){
  $expected=if($r.target.name-cin @($example,'mdedit_markdown')){$features-join ','}else{''}
  if((@($r.features|Sort-Object)-join ',')-cne $expected-or $r.profile.debuginfo-is [bool]-or [string]$r.profile.debuginfo-cne [string]$debug-or $r.profile.overflow_checks-isnot [bool]-or $r.profile.overflow_checks){throw 'Assembly exact feature/debug/counter separation differs'}
  $r.features=@();$r.profile.debuginfo=0;if($r.target.name-ceq $example){$r.target.name='owned_payload_profile'}
 }
 Get-Phase8OwnedPayloadArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 20 -Compress}) parse-cpu
}
function Assert-Phase8BuilderAssemblyBuild {param([string]$Repository,[string]$Manifest,[string]$DiagnosticBaseline,[string]$Candidate)
 $b=Get-Content $Manifest -Raw|ConvertFrom-Json -AsHashtable;$runtime=Get-Phase8BuilderAssemblyRuntime $b.variant $b.kind $DiagnosticBaseline $Candidate
 Assert-Phase8StackFreshBuild $b;Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit ((git -C $Repository rev-parse HEAD).Trim()) $runtime
 $symbol=$b.kind-cin @('native','native-control')
 if($b.runtime_commit-cne $runtime-or $b.features-cne (@(Get-Phase8BuilderAssemblyFeatures $b.kind)-join ',')-or $b.debug-ne [int]$symbol-or $b.overlay_sha256.Count-or $b.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $b.lock_sha256-cne (Get-FileHash (Join-Path $Repository Cargo.lock)).Hash){throw 'Assembly frozen build differs'}
 $pins=Get-Phase8StackRuntimePins $Repository $runtime;if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object))){throw 'Assembly source membership differs'};foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Assembly Git source differs'}}
 $base=Split-Path $Manifest -Parent;if((Get-FileHash (Join-Path $base ($b.kind+'.exe'))).Hash-cne $b.binary_sha256){throw 'Assembly executable differs'}
 if($symbol){if((Get-FileHash (Join-Path $base ($b.kind+'.pdb'))).Hash-cne $b.pdb_sha256){throw 'Assembly PDB differs'};$null=Get-Phase8StackPdbIdentity ([IO.File]::ReadAllBytes((Join-Path $base ($b.kind+'.exe')))) ([IO.File]::ReadAllBytes((Join-Path $base ($b.kind+'.pdb'))))}
 $null=Get-Phase8BuilderAssemblyArtifact ([IO.File]::ReadAllLines((Join-Path $base ($b.kind+'-cargo.jsonl')))) $b.kind $b;$b
}
function ConvertTo-Phase8BuilderAssemblySigned {param([string]$Value)
 if($Value-cnotmatch '\A(?:0|[1-9][0-9]*|-[1-9][0-9]*)\z'){throw 'Assembly signed count differs'}
 $n=0D;if(-not [decimal]::TryParse($Value,[Globalization.NumberStyles]::AllowLeadingSign,[Globalization.CultureInfo]::InvariantCulture,[ref]$n)-or $n-lt [long]::MinValue-or $n-gt [long]::MaxValue){throw 'Assembly signed count bound differs'};$n
}
function Get-Phase8BuilderAssemblyOperationProfile {param([string]$Fixture)
 $rows=@(Import-Csv (Join-Path $PSScriptRoot phase8-builder-assembly-operations.csv))
 if($rows.Count-ne 9-or (Compare-Object -CaseSensitive @($rows.fixture|Sort-Object) @(Get-Phase8OwnedPayloadFixtures|Sort-Object))){throw 'Assembly independent operation coverage differs'}
 $row=@($rows|Where-Object fixture -CEQ $Fixture);if($row.Count-ne 1){throw 'Assembly independent operation fixture differs'};$row[0]
}
function Read-Phase8BuilderAssemblyProtocol {param([string[]]$Lines,$Capture,[object[]]$Cpu,$Process)
 $c=$Capture;$id=$c.run_id;$f=Get-Phase8OwnedPayloadFixture $c.fixture
 if($c.kind-cne 'builder-requests'-or $c.mode-cne 'allocation'-or $c.route-cne 'assembly'-or $c.policy-cne 'optimized'-or $c.iterations-ne 1-or $Lines.Count-ne 13){throw 'Assembly identity/work differs'}
 $h=$Lines[0]-split ',';$e=$Lines[2]-split ','
 if($h.Count-ne 16-or ($h[0..11]-join ',')-cne "ASSEMBLY,1,$id,$($c.pid),$($c.fixture),assembly,optimized,1,1,$($f[0]),$($f[1]),36254"-or $Lines[1]-cne "READY,1,$id"-or $e.Count-ne 6-or ($e[0..3]-join ',')-cne "END,1,$id,1"-or $e[5]-cne $h[15]-or $Lines[11]-cne "PROOF,1,$id,$($f[1]),$($h[15]),$($f[0]),1"-or $Lines[12]-cne "DONE,1,$id"){throw 'Assembly source/options/work/proof differs'}
 $event=ConvertTo-Phase8ConsumerEventProof ($h[11..14]-join ',');$null=ConvertTo-Phase8EditCostDigest $h[15]
 $events=ConvertTo-Phase8EditCostNumber $h[12];$ends=ConvertTo-Phase8EditCostNumber $h[13]
 $expected=Get-Phase8BuilderAssemblyOperationProfile $c.fixture
 if($h[12]-cne $expected.events-or $h[13]-cne $expected.ends-or $h[14]-cne $expected.digest){throw 'Assembly independent raw event proof differs'}
 $names=@(Get-Phase8BuilderAssemblyScopes);$rows=@();$fields=@('operations','allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
 for($i=0;$i-lt 8;$i++){
  $s=$Lines[$i+3]-split ',';if($s.Count-ne 11-or ($s[0..3]-join ',')-cne "SCOPE,1,$id,$($names[$i])"){throw 'Assembly scope framing/order differs'}
  $r=[ordered]@{scope=$names[$i]};for($j=0;$j-lt 7;$j++){$r[$fields[$j]]=if($j-eq 6){ConvertTo-Phase8BuilderAssemblySigned $s[$j+4]}else{ConvertTo-Phase8EditCostNumber $s[$j+4]}};$rows+=@([pscustomobject]$r)
 }
 foreach($field in $fields){$sum=0D;foreach($r in $rows[0..6]){$sum+=$r.$field};if($sum-ne $rows[7].$field){throw 'Assembly scope sum differs'}}
 foreach($r in $rows[0..5]){if($r.operations-eq 0){foreach($field in $fields[1..6]){if($r.$field-ne 0){throw 'Assembly uncalled scope has allocator activity'}}}}
 for($i=0;$i-lt 8;$i++){if($rows[$i].operations-ne (ConvertTo-Phase8EditCostNumber $expected.($names[$i]))){throw 'Assembly independent depth/operation binding differs'}}
 $cc=$c.Clone();$cc.route='parse';$cc.mode='cpu'
 $wire=@("PAYLOAD,1,$id,$($c.pid),$($c.fixture),parse,optimized,1,1,$($f[0]),$($f[1]),0,0",$Lines[1],"END,1,$id,1,$($e[4]),0,0,0,0,0,0,$($f[1])","PROOF,1,$id,$($f[1]),$($h[15]),$($f[0])",$Lines[12])
 $r=Read-Phase8OwnedPayload $wire $cc $Cpu $Process;$r.route='assembly';$r.mode='allocation';$r.requests=$rows[7].allocations+$rows[7].reallocations;$r.bytes_allocated=$rows[7].bytes_allocated
 $r|Add-Member variant $c.variant;$r|Add-Member metrics $rows;$r|Add-Member event_proof $event;$r
}
function Read-Phase8BuilderAssemblyWorkload {param([string]$Directory)
 $c=Get-Content (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
 if($c.kind-cnotin @('native','native-control','builder-requests')){return Read-Phase8BuildDropWorkload $Directory}
 $p=Get-Content (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable
 if(-not $p.exit_available-or -not $p.stderr_complete-or [string]$p.cleanup_error-or [IO.File]::ReadAllText((Join-Path $Directory stderr.log)).Length){throw 'Assembly cleanup/stderr differs'}
 $lines=[IO.File]::ReadAllLines((Join-Path $Directory stdout.log));$cpu=@(Import-Csv (Join-Path $Directory cpu.csv))
 if($c.kind-ceq 'builder-requests'){Read-Phase8BuilderAssemblyProtocol $lines $c $cpu $p}else{$cc=$c.Clone();$cc.kind='native';Read-Phase8BuildDropProtocol $lines $cc $cpu $p}
}
function Get-Phase8BuilderAssemblyBuckets {param([string[]]$Symbols,[string[]]$Counts,[string[]]$Stacks)
 $s=Read-Phase8StackSamples $Symbols $Counts $Stacks build consumer_native
 $b=[ordered]@{metadata_backing=0D;tag_node=0D;leaf_node=0D;child_push=0D;child_finish=0D;other=0D}
 foreach($line in $Stacks){
  $parts=$line-split ' ';$frames=@($parts[1..($parts.Count-1)]|ForEach-Object {$s.symbols[$_.ToLowerInvariant()]})
  $root=-1;for($i=0;$i-lt $frames.Count;$i++){if($frames[$i].module-ceq 'consumer_native'-and $frames[$i].name.Contains('mdedit_stack_build_work')){$root=$i;break}}
  if($root-lt 0){continue};$family='other'
  for($i=0;$i-lt $root;$i++){
   $f=$frames[$i];if($f.module-cne 'consumer_native'){continue};$name=$f.name
   if($name-cmatch 'mdedit_markdown::syntax::.*::with_metadata(?:<|$)'){$family='metadata_backing';break}
   if($name-cmatch 'mdedit_markdown::pulldown::node_from_tag(?:<|$)'){$family='tag_node';break}
   if($name-cmatch 'mdedit_markdown::pulldown::node_from_event(?:<|$)'){$family='leaf_node';break}
   if($name-cmatch 'mdedit_markdown::pulldown::buffered::Children::push(?:<|$)|mdedit_markdown::syntax::.*::push_child(?:<|$)'){$family='child_push';break}
   if($name-cmatch 'mdedit_markdown::pulldown::buffered::Children::finish(?:_policy|_legacy)?(?:<|$)'){$family='child_finish';break}
  }
  $b[$family]+=ConvertTo-Phase8StackWeight $parts[0]
 }
 $sum=0D;foreach($value in $b.Values){$sum+=$value};if($sum-ne $s.work_weight){throw 'Assembly native bucket partition differs'};[pscustomobject]$b
}
function Read-Phase8BuilderAssemblyNative {param([string]$Directory,$Capture,$Process,$Result,[switch]$ExtractParts)
 $n=Read-Phase8BuildDropNative $Directory $Capture $Process $Result -ExtractParts:$ExtractParts
 $b=Get-Phase8BuilderAssemblyBuckets ([IO.File]::ReadAllLines((Join-Path $Directory Symbols.txt))) ([IO.File]::ReadAllLines((Join-Path $Directory IPCounts.txt))) ([IO.File]::ReadAllLines((Join-Path $Directory Callstacks.txt)))
 if($Capture.kind-ceq 'native'-and $n.tagged_seconds-eq $b.other){throw 'Assembly labelled project coverage missing'}
 $n|Add-Member buckets $b;$n
}
function Read-Phase8BuilderAssemblyValidation {param([string]$Directory,$Capture,$Process,[switch]$ExtractNativeParts)
 if($null-eq $Capture){$Capture=Get-Content (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable}
 if($null-eq $Process){$Process=Get-Content (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable}
 $r=Read-Phase8BuilderAssemblyWorkload $Directory;$n=$null
 if($Capture.kind-cin @('native','native-control')){$n=Read-Phase8BuilderAssemblyNative $Directory $Capture $Process $r -ExtractParts:$ExtractNativeParts}
 [pscustomobject]@{result=$r;native=$n}
}
function Save-Phase8BuilderAssemblyRejection {param([string]$Repository,[string]$Directory,[string]$BuildManifest,$Schedule,[string]$Controller,[string]$Runtime,[string]$ErrorText)
 $out=Assert-Phase8BuilderAssemblyOutput $Repository $Directory;New-Item -ItemType Directory $out|Out-Null
 $exists=Test-Path -LiteralPath $BuildManifest -PathType Leaf;$hash=''
 if($exists){$bytes=[IO.File]::ReadAllBytes($BuildManifest);[IO.File]::WriteAllBytes((Join-Path $out rejected-build.json),$bytes);$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))}
 $r=[ordered]@{schema=1;status='rejected';run_id=[guid]::NewGuid().ToString('N');controller_commit=$Controller;source_commit=$Runtime;sequence=$Schedule.sequence;fixture=$Schedule.fixture;route=$Schedule.route;variant=$Schedule.variant;kind=$Schedule.kind;iterations=$Schedule.iterations;build_manifest=$BuildManifest;manifest_available=[bool]$exists;manifest_sha256=$hash;error=$ErrorText}
 $r|ConvertTo-Json -Depth 5|Set-Content (Join-Path $out prelaunch.json);$r
}
