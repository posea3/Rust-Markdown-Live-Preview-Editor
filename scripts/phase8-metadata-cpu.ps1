#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-leaf-string.ps1)
function Get-Phase8MetadataKinds { @('cpu','parse-allocation','constructor-growth','metadata-cpu','metadata-requests') }
function Get-Phase8MetadataGroups { @('diagnosis-cpu','diagnosis-requests','diagnosis-ordinary','cpu','controls','diagnostics','requests','direct') }
function Get-Phase8MetadataWarmups { param([string]$Kind)
 $null=Get-Phase8MetadataFeatures $Kind
 [int]($Kind-cnotin@('metadata-requests','constructor-growth'))
}
function Assert-Phase8MetadataOutput { param([string]$Repository,[string]$Directory)
 $repo=[IO.Path]::GetFullPath($Repository)
 $p=Assert-Phase8DiagnosticScratchRoot $repo $Directory
 $own=[IO.Path]::GetFullPath((Join-Path $repo target/phase-08-metadata-cpu))
 if(-not $p.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))-or(Test-Path -LiteralPath $p)){throw 'Metadata output requires fresh owned scratch'}
 $p
}
function Get-Phase8MetadataFeatures { param([string]$Kind)
 if($Kind-cnotin @(Get-Phase8MetadataKinds)){throw 'Metadata producer kind differs'}
 if($Kind-ceq'metadata-cpu'){@('consumer-kernel')}
 elseif($Kind-ceq'metadata-requests'){@('consumer-kernel','metadata-profiling')}
 else{Get-Phase8LeafStringFeatures $Kind}
}
function Get-Phase8MetadataExample { param([string]$Kind)
 $null=Get-Phase8MetadataFeatures $Kind
 if($Kind-ceq'metadata-cpu'){'metadata_cpu'}elseif($Kind-ceq'metadata-requests'){'metadata_requests'}else{Get-Phase8LeafStringExample $Kind}
}
function Get-Phase8MetadataRuntime { param([string]$Variant,[string]$Kind,[string]$DiagnosticBaseline,[string]$Candidate)
 $null=Get-Phase8MetadataFeatures $Kind
 Get-Phase8LeafStringRuntime $Variant $(if($Kind-cin@('metadata-cpu','metadata-requests')){'cpu'}else{$Kind}) $DiagnosticBaseline $Candidate
}
function Get-Phase8MetadataCargoArguments { param($Recipe,[string]$Kind,[string]$ManifestPath,[string]$TargetDirectory)
 $features=@(Get-Phase8MetadataFeatures $Kind)
 $a=@('build','--release','--offline','--locked','--message-format=json-render-diagnostics','--manifest-path',$ManifestPath,'--target-dir',$TargetDirectory,'-p','mdedit-markdown','--example',(Get-Phase8MetadataExample $Kind),'--no-default-features')
 if($features.Count){$a+=@('--features',($features-join','))}
 $a+=@('--target',$Recipe.target,'--config',('build.rustc='+($Recipe.compiler_executable.Replace('\','/')|ConvertTo-Json -Compress)))
 foreach($key in $Recipe.settings.Keys){$a+=@('--config',('profile.release.'+$key.Replace('_','-')+'='+($Recipe.settings[$key]|ConvertTo-Json -Compress)))}
 $a
}
function Assert-Phase8MetadataCargoCommand { param($Build,[string]$Kind)
 Assert-Phase8StackFreshBuild $Build
 if($Build.recipe.compiler_executable-cnotmatch '\A[A-Za-z]:[\\/].+\.exe\z'-or $Build.debug-ne0){throw 'Metadata compiler/debug recipe differs'}
 $actual=@($Build.cargo_arguments);$paths=@()
 foreach($key in '--manifest-path','--target-dir'){
  $at=[Array]::IndexOf($actual,$key)
  if($at-lt0-or $at+1-ge$actual.Count-or @($actual|Where-Object {$_-ceq$key}).Count-ne1){throw 'Metadata Cargo path coverage differs'}
  $paths+=@([string]$actual[$at+1])
 }
 $expected=@(Get-Phase8MetadataCargoArguments $Build.recipe $Kind $paths[0] $paths[1])
 if($actual.Count-ne$expected.Count){throw 'Metadata Cargo argument coverage differs'}
 for($i=0;$i-lt$actual.Count;$i++){if($actual[$i]-isnot[string]-or $actual[$i]-cne$expected[$i]){throw 'Metadata exact Cargo command differs'}}
}
function Get-Phase8MetadataArtifact { param([string[]]$Lines,[string]$Kind,$Build)
 Assert-Phase8MetadataCargoCommand $Build $Kind
 if($Kind-cnotin@('metadata-cpu','metadata-requests')){return Get-Phase8LeafStringArtifact $Lines $Kind $Build}
 $example=Get-Phase8MetadataExample $Kind
 Assert-Phase8ConsumerArtifactOrigin $Lines consumer $Build $example
 $features=@(Get-Phase8MetadataFeatures $Kind)
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json -AsHashtable})
 foreach($r in $rows|Where-Object {$_.reason-ceq'compiler-artifact'-and $_.target.name-cin@($example,'mdedit_markdown','mdedit_core','pulldown_cmark')}){
  $want=if($r.target.name-cin@($example,'mdedit_markdown')){$features-join','}else{''}
  if((@($r.features|Sort-Object)-join',')-cne$want-or $r.profile.debuginfo-is[bool]-or [string]$r.profile.debuginfo-cne'0'-or $r.profile.overflow_checks-isnot[bool]-or $r.profile.overflow_checks){throw 'Metadata feature/counter/profile separation differs'}
  $r.features=@()
  if($r.target.name-ceq$example){$r.target.name='owned_payload_profile'}
 }
 Get-Phase8OwnedPayloadArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 25 -Compress}) parse-cpu
}
function Assert-Phase8MetadataBuild { param([string]$Repository,[string]$Manifest,[string]$DiagnosticBaseline,[string]$Candidate)
 $b=Get-Content -LiteralPath $Manifest -Raw|ConvertFrom-Json -AsHashtable
 $runtime=Get-Phase8MetadataRuntime $b.variant $b.kind $DiagnosticBaseline $Candidate
 Assert-Phase8StackFreshBuild $b
 if($b.builder_sha256-cnotmatch'\A[A-F0-9]{64}\z'){throw 'Metadata original builder identity is absent'}
 $builder=Read-Phase8GitBytes $Repository @('show',($b.controller_commit+':scripts/build-phase8-metadata-cpu.ps1')) 'Metadata original builder unavailable'
 Assert-Phase8Identity $b.builder_sha256 $builder 'Metadata original builder bytes differ'
 Assert-Phase8GrowthCopyBuildController $Repository $b.controller_commit ((git -C $Repository rev-parse HEAD).Trim()) $runtime
 if($b.schema-ne2-or $b.runtime_commit-cne$runtime-or $b.features-cne(@(Get-Phase8MetadataFeatures $b.kind)-join',')-or $b.debug-ne0-or $b.overlay_sha256.Count-or $b.lock_sha256-cne'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $b.lock_sha256-cne(Get-FileHash -LiteralPath (Join-Path $Repository Cargo.lock)).Hash){throw 'Metadata frozen build differs'}
 $pins=Get-Phase8StackRuntimePins $Repository $runtime
 if(Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object)){throw 'Metadata source membership differs'}
 foreach($key in $pins.Keys){if($pins[$key]-cne$b.source_sha256[$key]){throw 'Metadata frozen Git bytes differ'}}
 $base=Split-Path $Manifest -Parent
 if((Get-FileHash -LiteralPath (Join-Path $base ($b.kind+'.exe'))).Hash-cne$b.binary_sha256){throw 'Metadata executable differs'}
 $null=Get-Phase8MetadataArtifact ([IO.File]::ReadAllLines((Join-Path $base ($b.kind+'-cargo.jsonl')))) $b.kind $b
 $b
}
function Get-Phase8MetadataShape { param([string]$Fixture)
 $rows=@(Import-Csv -LiteralPath (Join-Path $PSScriptRoot phase8-metadata-shapes.csv))
 $keys=@('fixture','metadata_count','metadata_fingerprint','borrowed','inlined','boxed','input_bytes','boxed_nodes','text_bytes','assemble_batch','assemble_digest','transfer_batch','transfer_digest','clone_batch','clone_digest','drop_batch','drop_digest')
 if($rows.Count-ne9-or (Compare-Object -CaseSensitive @($rows.fixture|Sort-Object) @(Get-Phase8OwnedPayloadFixtures|Sort-Object))){throw 'Metadata independent fixture coverage differs'}
 foreach($r in $rows){
  if(($r.PSObject.Properties.Name-join',')-cne($keys-join',')){throw 'Metadata independent field coverage differs'}
  foreach($key in $keys[1..16]){if($key.EndsWith('digest')-or $key-ceq'metadata_fingerprint'){$null=ConvertTo-Phase8EditCostDigest $r.$key}else{$null=ConvertTo-Phase8EditCostNumber $r.$key}}
  if([decimal]$r.boxed_nodes-gt[decimal]$r.metadata_count){throw 'Metadata box count exceeds operations'}
 }
 $match=@($rows|Where-Object fixture -CEQ $Fixture)
 if($match.Count-ne1){throw 'Metadata fixture differs'}
 $match[0]
}
function Get-Phase8MetadataBatch { param([string]$Fixture,[string]$Route)
 if($Route-cnotin@('assemble','transfer','clone','drop')){throw 'Metadata direct route differs'}
 $base=switch -CaseSensitive($Fixture){mixed-1mb{64}mixed-10mb{8}metadata-dense{4}metadata-scalars{64}default{throw 'Metadata direct fixture differs'}}
 $n=$base*$(if($Route-cin@('transfer','drop')){2}else{1})
 $row=Get-Phase8MetadataShape $Fixture
 if([string]$row.($Route+'_batch')-cne[string]$n){throw 'Metadata fixed batch authority differs'}
 $n
}
function Get-Phase8MetadataSchedule { param([string]$Group)
 if($Group-cnotin@(Get-Phase8MetadataGroups)){throw 'Metadata schedule group differs'}
 if($Group-cin@('cpu','controls','diagnostics')){Get-Phase8LeafStringSchedule $Group;return}
 $seq=0
 if($Group-cin@('diagnosis-requests','requests')){
  $variants=if($Group-ceq'requests'){@('baseline','candidate')}else{@('baseline')}
  foreach($f in Get-Phase8OwnedPayloadFixtures){foreach($v in $variants){$seq++;[pscustomobject][ordered]@{sequence=$seq;fixture=$f;route='all';cycle=0;variant=$v;kind='metadata-requests';iterations=1;warmups=0;directory=('{0}-{1:d2}-{2}-{3}'-f$Group,$seq,$v,$f)}}};return
 }
 if($Group-ceq'diagnosis-ordinary'){
  foreach($f in 'mixed-1mb','mixed-10mb'){foreach($r in 'parse','constructor'){$seq++;[pscustomobject][ordered]@{sequence=$seq;fixture=$f;route=$r;cycle=0;variant='baseline';kind='cpu';iterations=$(if($r-ceq'parse'){16}else{32});warmups=1;directory=('{0}-{1:d2}-baseline-{2}-{3}'-f$Group,$seq,$f,$r)}}};return
 }
 $routes=if($Group-ceq'direct'){@('assemble')}else{@('assemble','transfer','clone','drop')}
 $cycles=if($Group-ceq'direct'){@(1,2,3)}else{@(0)}
 $variants=if($Group-ceq'direct'){@('baseline','candidate','candidate','baseline')}else{@('baseline')}
 foreach($f in 'mixed-1mb','mixed-10mb','metadata-dense','metadata-scalars'){foreach($r in $routes){foreach($cycle in $cycles){foreach($v in $variants){
  $seq++;[pscustomobject][ordered]@{sequence=$seq;fixture=$f;route=$r;cycle=$cycle;variant=$v;kind='metadata-cpu';iterations=(Get-Phase8MetadataBatch $f $r);warmups=1;directory=('{0}-{1:d2}-{2}-{3}-{4}'-f$Group,$seq,$v,$f,$r)}
 }}}}
}
function Assert-Phase8MetadataWork { param([string]$Kind,[string]$Fixture,[string]$Route,[int]$Iterations)
 $null=Get-Phase8MetadataFeatures $Kind;$null=Get-Phase8OwnedPayloadFixture $Fixture
 switch -CaseSensitive($Kind){
  cpu { if(($Route-ceq'parse'-and $Iterations-eq16)-or($Route-ceq'constructor'-and $Iterations-eq32)){return 'cpu'} }
  'metadata-cpu' { if($Iterations-eq(Get-Phase8MetadataBatch $Fixture $Route)){return 'cpu'} }
  'metadata-requests' { if($Route-ceq'all'-and $Iterations-eq1){return 'allocation'} }
  'parse-allocation' { if($Route-ceq'parse'-and $Iterations-eq1){return 'allocation'} }
  'constructor-growth' { if($Route-ceq'growth'-and $Iterations-eq1){return 'growth'} }
 }
 throw 'Metadata producer/work differs'
}
function Assert-Phase8MetadataBuildPair { param([object[]]$Builds)
 if($Builds.Count-lt2-or $Builds.Count%2){throw 'Metadata paired build coverage differs'}
 $paths=@{'--manifest-path'=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);'--target-dir'=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)}
 $controllers=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($b in $Builds){
  Assert-Phase8MetadataCargoCommand $b $b.kind
  if($b.variant-cnotin@('baseline','candidate')-or $b.features-cne(@(Get-Phase8MetadataFeatures $b.kind)-join',')-or $b.runtime_commit-cnotmatch'\A[a-f0-9]{40}\z'-or $b.controller_commit-cnotmatch'\A[a-f0-9]{40}\z'){throw 'Metadata paired manifest identity differs'}
  $null=$controllers.Add($b.controller_commit)
  foreach($key in $paths.Keys){$at=[Array]::IndexOf(@($b.cargo_arguments),$key);$null=$paths[$key].Add($b.cargo_arguments[$at+1])}
 }
 if($controllers.Count-ne1){throw 'Metadata paired controller differs'}
 foreach($key in $paths.Keys){if($paths[$key].Count-ne1){throw 'Metadata variants used different recorded source/cache paths'}}
 foreach($field in 'compiler_sha256','cargo_sha256','target'){
  if(@($Builds|ForEach-Object {$_.recipe.$field}|Sort-Object -Unique).Count-ne1){throw 'Metadata paired compiler/Cargo/target differs'}
 }
 foreach($group in $Builds|Group-Object {$_.kind}){
  $rows=@($group.Group)
  if($rows.Count-ne2-or @($rows.variant|Sort-Object -Unique).Count-ne2-or $rows[0].runtime_commit-ceq$rows[1].runtime_commit){throw 'Metadata per-kind D/E build pair differs'}
 }
 foreach($variant in 'baseline','candidate'){if(@($Builds|Where-Object {$_.variant-ceq$variant}|ForEach-Object {$_.runtime_commit}|Sort-Object -Unique).Count-ne1){throw 'Metadata variant runtime differs'}}
}
function Get-Phase8MetadataRemainingSchedule { param([string]$Group,[int]$StartSequence=1)
 $rows=@(Get-Phase8MetadataSchedule $Group)
 if($StartSequence-lt1-or $StartSequence-gt$rows.Count){throw 'Metadata StartSequence is outside the frozen schedule'}
 @($rows|Where-Object sequence -GE $StartSequence)
}
function Assert-Phase8MetadataSlotBuild {param($Build,$Slot,[string]$DiagnosticBaseline,[string]$Candidate)
 $runtime=Get-Phase8MetadataRuntime $Slot.variant $Slot.kind $DiagnosticBaseline $Candidate
 if($Build.variant-cne$Slot.variant-or $Build.kind-cne$Slot.kind-or $Build.runtime_commit-cne$runtime){throw 'Metadata scheduled build variant/kind/runtime differs'}
}
function Assert-Phase8MetadataCaptureSet {param([object[]]$Entries,[object[]]$Schedule,[string]$DiagnosticBaseline,[string]$Candidate)
 $slots=@{};foreach($s in $Schedule){$slots[$s.variant+'/'+$s.kind]=$s}
 if(-not$Schedule.Count-or $Entries.Count-ne$slots.Count){throw 'Metadata live build set coverage differs'}
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($e in $Entries){
  $key=$e.variant+'/'+$e.kind
  if(-not$slots.ContainsKey($key)-or -not$seen.Add($key)){throw 'Metadata live build set occurrence differs'}
  Assert-Phase8MetadataSlotBuild $e.build $slots[$key] $DiagnosticBaseline $Candidate
 }
 if(@($Schedule.variant|Sort-Object -Unique).Count-eq2){Assert-Phase8MetadataBuildPair @($Entries|ForEach-Object {$_.build})}
}
function Get-Phase8MetadataCaptureBuilds {param([string]$Repository,[string]$BuildDirectory,[object[]]$Schedule,[string]$DiagnosticBaseline,[string]$Candidate,[IO.FileStream]$CaptureLease)
 if($null-eq$CaptureLease){throw 'Metadata live preflight requires the capture lease'}
 $null=Use-Phase8GrowthCopyCapture $Repository $CaptureLease
 $records=@{}
 foreach($s in $Schedule){
  $key=$s.variant+'/'+$s.kind;if($records.ContainsKey($key)){continue}
  $manifest=Join-Path ([IO.Path]::GetFullPath($BuildDirectory)) ($key+'-build.json')
  $b=Assert-Phase8MetadataBuild $Repository $manifest $DiagnosticBaseline $Candidate
  $records[$key]=[pscustomobject]@{variant=$s.variant;kind=$s.kind;manifest=$manifest;manifest_sha256=(Get-FileHash -LiteralPath $manifest).Hash;build=$b}
 }
 Assert-Phase8MetadataCaptureSet @($records.Values) $Schedule $DiagnosticBaseline $Candidate
 $records
}
function Get-Phase8MetadataFailureIdentity { param([string]$Message,[string]$Directory)
 if(-not$Message-or -not$Directory){throw 'Metadata failure identity is empty'}
 $path=$Directory.Replace('\','/').TrimEnd('/')
 'metadata-validation-v1|'+$Message.Replace('\','/').Replace($path,'{capture}',(Get-Phase8DiagnosticScratchComparison))
}
function Assert-Phase8MetadataController { param([string]$Repository,[string]$Commit)
 if((git -C $Repository rev-parse HEAD).Trim()-cne$Commit-or @(git -C $Repository status --porcelain -uno).Count){throw 'Metadata controller requires its clean committed head'}
 $paths=@(Get-Phase8MetadataTools $Repository)
 $tracked=@(git -C $Repository ls-files --error-unmatch -- @paths)
 if($LASTEXITCODE-or (Compare-Object -CaseSensitive @($paths|Sort-Object) @($tracked|Sort-Object))){throw 'Metadata collector/build tools must be committed'}
}
function Save-Phase8MetadataRejection { param([string]$Repository,[string]$Directory,[string]$BuildManifest,$Schedule,[string]$Controller,[string]$Runtime,[string]$ErrorText)
 $out=Assert-Phase8MetadataOutput $Repository $Directory;[IO.Directory]::CreateDirectory($out)|Out-Null
 $available=Test-Path -LiteralPath $BuildManifest -PathType Leaf;$hash=''
 if($available){$bytes=[IO.File]::ReadAllBytes($BuildManifest);[IO.File]::WriteAllBytes((Join-Path $out rejected-build.json),$bytes);$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))}
 [ordered]@{schema=1;status='rejected';run_id=[guid]::NewGuid().ToString('N');controller_commit=$Controller;source_commit=$Runtime;sequence=$Schedule.sequence;fixture=$Schedule.fixture;route=$Schedule.route;variant=$Schedule.variant;kind=$Schedule.kind;iterations=$Schedule.iterations;mode=(Assert-Phase8MetadataWork $Schedule.kind $Schedule.fixture $Schedule.route $Schedule.iterations);policy='optimized';build_manifest=$BuildManifest;manifest_available=[bool]$available;manifest_sha256=$hash;error=$ErrorText}|ConvertTo-Json -Depth 6|Set-Content -LiteralPath (Join-Path $out prelaunch.json)
}
function Expand-Phase8MetadataSource { param([byte[]]$Archive,[string]$Directory)
 $repo=Split-Path $PSScriptRoot -Parent
 $destination=Assert-Phase8DiagnosticScratchRoot $repo $Directory
 $own=[IO.Path]::GetFullPath((Join-Path $repo target/phase-08-metadata-cpu))
 if(-not$destination.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))){throw 'Metadata source destination escaped task root'}
 [IO.Directory]::CreateDirectory($destination)|Out-Null
 if((Get-Item -LiteralPath $destination -Force).Attributes-band[IO.FileAttributes]::ReparsePoint){throw 'Metadata source destination is linked'}
 $pins=[ordered]@{};$seen=[Collections.Generic.HashSet[string]]::new($(if($IsWindows){[StringComparer]::OrdinalIgnoreCase}else{[StringComparer]::Ordinal}))
 $reader=[System.Formats.Tar.TarReader]::new([IO.MemoryStream]::new($Archive,$false),$false)
 try{
  while($null-ne($entry=$reader.GetNextEntry())){
   if($entry.EntryType-in@([System.Formats.Tar.TarEntryType]::Directory,[System.Formats.Tar.TarEntryType]::ExtendedAttributes,[System.Formats.Tar.TarEntryType]::GlobalExtendedAttributes)){continue}
   if($entry.EntryType-notin@([System.Formats.Tar.TarEntryType]::RegularFile,[System.Formats.Tar.TarEntryType]::V7RegularFile)){throw 'Metadata archive contains a link/nonregular source'}
   $name=$entry.Name
   if(-not$name-or [IO.Path]::IsPathRooted($name)-or $name.Contains('\')-or $name-cmatch'\A[A-Za-z]:'-or @($name.Split('/')|Where-Object {$_-cin@('','.','..')}).Count-or -not$seen.Add($name)){throw 'Metadata archive source name is unsafe/duplicate'}
   $path=[IO.Path]::GetFullPath((Join-Path $destination $name))
   if(-not$path.StartsWith($destination+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))){throw 'Metadata source escaped destination'}
   $parent=Split-Path $path -Parent
   $check=$parent
   while($check.Length-ge$destination.Length){
    if((Test-Path -LiteralPath $check)-and (Get-Item -LiteralPath $check -Force).Attributes-band[IO.FileAttributes]::ReparsePoint){throw 'Metadata source parent is linked'}
    if($check-ceq$destination){break};$check=Split-Path $check -Parent
   }
   if((Test-Path -LiteralPath $path)-and (Get-Item -LiteralPath $path -Force).Attributes-band[IO.FileAttributes]::ReparsePoint){throw 'Metadata source file is linked'}
   [IO.Directory]::CreateDirectory($parent)|Out-Null
   $buffer=[IO.MemoryStream]::new();if($null-ne$entry.DataStream){$entry.DataStream.CopyTo($buffer)}
   $content=$buffer.ToArray();$buffer.Dispose()
   [IO.File]::WriteAllBytes($path,$content)
   $pins[$name]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($content))
  }
 }finally{$reader.Dispose()}
 $pins
}
function Get-Phase8MetadataTools { param([string]$Repository,[string]$Commit='')
 $queue=[Collections.Generic.Queue[string]]::new()
 foreach($name in 'build-phase8-metadata-cpu.ps1','capture-phase8-metadata-cpu.ps1','profile-phase8-metadata-cpu.ps1','phase8-metadata-cpu.ps1','phase8-metadata-protocol.ps1','phase8-metadata-run.ps1','phase8-metadata-shapes.csv','phase8-child-payload-operations.csv'){$queue.Enqueue('scripts/'+$name)}
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 while($queue.Count){
  $key=$queue.Dequeue();if(-not$seen.Add($key)){continue}
  $bytes=if($Commit){Read-Phase8GitBytes $Repository @('show',($Commit+':'+$key)) 'Metadata original tool unavailable'}else{[IO.File]::ReadAllBytes((Join-Path $Repository $key))}
  if($key.EndsWith('.ps1')){
   $body=[Text.Encoding]::UTF8.GetString($bytes)
   foreach($m in [regex]::Matches($body,'Join-Path\s+\$PSScriptRoot\s+[''"]?([A-Za-z0-9_-]+\.(?:ps1|csv|cs))[''"]?')){$queue.Enqueue('scripts/'+$m.Groups[1].Value)}
  }
 }
 @($seen|Sort-Object -CaseSensitive)
}
. (Join-Path $PSScriptRoot phase8-metadata-admission.ps1)
. (Join-Path $PSScriptRoot phase8-metadata-protocol.ps1)
