#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-edit-costs-audit.ps1)
function Assert-Phase8ParserStoragePrimaryIdentity {
 param([string]$CpuDirectory,[string]$AllocationDirectory,[string]$DiagnosticDirectory)
 $frozen=Join-Path $DiagnosticDirectory builds/candidate
 foreach($side in @($CpuDirectory,$AllocationDirectory)){
  foreach($file in @('environment.json','Cargo.lock.snapshot','cpu-build.json','cpu-cargo.jsonl','cpu-build.log','allocation-build.json','allocation-cargo.jsonl','allocation-build.log')){
   if((Get-FileHash -LiteralPath (Join-Path $side $file)).Hash-cne (Get-FileHash -LiteralPath (Join-Path $frozen $file)).Hash){throw 'Parser storage canonical frozen candidate identity differs'}
  }
 }
 $log=[IO.File]::ReadAllLines((Join-Path $DiagnosticDirectory primary-capture.log))
 $schedule=@(Get-Phase8EditCostSchedule)
 if($log.Count-ne 49-or $log[-1]-cne 'Completed full24process parser storage schedules'){throw 'Parser storage canonical capture log membership differs'}
 $index=0
 foreach($kind in 'cpu','allocation'){
  $side=if($kind-ceq 'cpu'){$CpuDirectory}else{$AllocationDirectory}
  foreach($entry in $schedule){
   $completed=[regex]::Match($log[$index*2],'^Completed edit-cost process: ([a-f0-9]{32}) / ([0-9]+) scopes \(formal=True\)$')
   $captured=$log[$index*2+1];$dir=Join-Path $side $entry.cohort
   $capture=Get-Content -LiteralPath (Join-Path $dir capture.json) -Raw|ConvertFrom-Json
   $scopes=@([IO.File]::ReadAllLines((Join-Path $dir stdout.log))|Where-Object {$_.StartsWith('ROW,',[StringComparison]::Ordinal)}).Count
   if(-not $completed.Success-or $captured-cne ('Captured '+$kind+'/'+$entry.cohort)-or $capture.run_id-cne $completed.Groups[1].Value-or $scopes-ne [int]$completed.Groups[2].Value){throw 'Parser storage canonical ordered capture/run identity differs'}
   $index++
  }
 }
}
function Get-Phase8ParserStorageStandaloneComparison {
 param([string]$Directory)
 foreach($mode in 'normal','detail'){
  $before=Join-Path $Directory ('baseline-parse-'+$mode);$after=Join-Path $Directory ('candidate-parse-'+$mode)
  $old=@{};foreach($r in Import-Csv (Join-Path $before summary.csv)){$old[$r.fixture+'/'+$r.phase+'/'+$r.stage]=$r}
  $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  foreach($r in Import-Csv (Join-Path $after summary.csv)){
   $key=$r.fixture+'/'+$r.phase+'/'+$r.stage
   if(-not $old.ContainsKey($key)-or -not $seen.Add($key)-or $r.completed_samples-ne '1'-or $old[$key].completed_samples-ne '1'){throw 'Parser storage standalone paired stage membership differs'}
   $a=[decimal]::Parse($old[$key].median_ms,[Globalization.CultureInfo]::InvariantCulture);$b=[decimal]::Parse($r.median_ms,[Globalization.CultureInfo]::InvariantCulture)
   [pscustomobject][ordered]@{mode=$mode;fixture=$r.fixture;phase=$r.phase;stage=$r.stage;metric='wall_ms';baseline=$a;optimized=$b;delta=$b-$a}
  }
  if($seen.Count-ne $old.Count){throw 'Parser storage standalone stage omitted'}
  $old=@{};foreach($r in Import-Csv (Join-Path $before processes.csv)){$old[$r.fixture]=$r}
  $seen.Clear()
  foreach($r in Import-Csv (Join-Path $after processes.csv)){
   if(-not $old.ContainsKey($r.fixture)-or -not $seen.Add($r.fixture)){throw 'Parser storage standalone paired process membership differs'}
   $a=[long]$old[$r.fixture].observed_peak_working_set_bytes;$b=[long]$r.observed_peak_working_set_bytes
   [pscustomobject][ordered]@{mode=$mode;fixture=$r.fixture;phase='process';stage='whole_process';metric='observed_peak_working_set_bytes';baseline=$a;optimized=$b;delta=$b-$a}
  }
  if($seen.Count-ne 6-or $old.Count-ne 6){throw 'Parser storage standalone process omitted'}
 }
}
function Assert-Phase8ParserStorageStandalone {
 param([string]$Directory,[string]$Table)
 $expected=@(Get-Phase8ParserStorageStandaloneComparison $Directory|ConvertTo-Csv -NoTypeInformation)
 $actual=@(Import-Csv -LiteralPath $Table|ConvertTo-Csv -NoTypeInformation)
 if($actual.Count-ne $expected.Count-or (Compare-Object -CaseSensitive $actual $expected)){throw 'Parser storage standalone published observations differ'}
}
function Assert-Phase8ParserStorageSemantics {
 param([object[]]$Captures)
 $fixtures=@('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense')
 $stages=@('syntax_digest_hi','syntax_digest_lo','issues_count','scan_digest_hi','scan_digest_lo','projection_digest_hi','projection_digest_lo','blocks_count','matches_count','delimiters_count','widgets_count','projected_bytes','concealed_ranges','visible_spans','raw_fallback')
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$states=@{}
 if($Captures.Count-ne 24){throw 'Parser storage semantic capture membership differs'}
 foreach($capture in $Captures){
  $key=$capture.variant+'/'+$capture.mode+'/'+$capture.fixture
  if($capture.variant-cnotin @('baseline','candidate')-or $capture.mode-cnotin @('normal','detail')-or $capture.fixture-cnotin $fixtures-or -not $seen.Add($key)){throw 'Parser storage semantic capture identity differs'}
  $setup=@($capture.rows|Where-Object {$_.kind-ceq 'meta-setup'-and $_.stage-cin @('allocation_counter','allocation_detail')})
  if($setup.Count-ne 2-or (Compare-Object -CaseSensitive @($setup.stage|Sort-Object) @('allocation_counter','allocation_detail'))-or @($setup|Where-Object {[string]$_.items-cne $(if($capture.mode-ceq 'detail'){'1'}else{'0'})}).Count){throw 'Parser storage ordinary/profiled mode differs'}
  foreach($phase in 'load','edit'){
   $expected=$stages+$(if($phase-ceq 'edit'){@('caret_count')}else{@()})
   $rows=@($capture.rows|Where-Object {$_.kind-ceq 'meta-sample'-and $_.phase-ceq $phase})
   if($rows.Count-ne $expected.Count-or (Compare-Object -CaseSensitive @($rows.stage|Sort-Object) @($expected|Sort-Object))-or @($rows|Where-Object sample -CNE '0').Count){throw 'Parser storage semantic row membership differs'}
   foreach($r in $rows){$null=ConvertTo-Phase8EditCostNumber ([string]$r.items);if($r.stage-ceq 'raw_fallback'-and $r.items-ne '0'){throw 'Parser storage unexpected raw fallback'}}
   $value=@($rows|Sort-Object stage|ForEach-Object {$_.stage+'='+$_.items})-join '|';$state=$capture.fixture+'/'+$phase
   if($states.ContainsKey($state)-and $states[$state]-cne $value){throw 'Parser storage syntax/scan/projection/caret semantics differ across producers/modes'}
   $states[$state]=$value
  }
 }
 if($states.Count-ne 12){throw 'Parser storage semantic fixture/state coverage differs'}
}
function Get-Phase8ParserStorageCapacity {
 param([long]$Nodes,[ValidateSet('baseline','candidate')][string]$Policy)
 if($Nodes-lt 1){throw 'Parser storage model requires a dummy root'}
 [long]$cap=128
 while($cap-lt $Nodes){
  if($Policy-ceq 'baseline'){if($cap-gt [long]::MaxValue/2){throw 'Parser storage capacity overflows'};$cap*=2}
  else{
   [long]$ceiling=128;while($ceiling-le $cap){if($ceiling-gt [long]::MaxValue/2){throw 'Parser storage capacity overflows'};$ceiling*=2}
   $mid=[long]([decimal]$ceiling*3/4);$cap=if($mid-gt $cap){$mid}else{$ceiling}
  }
 }
 $cap
}
function Get-Phase8ParserStorageArtifact {
 param([string[]]$Lines,[ValidateSet('normal','detail')][string]$Mode)
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json});$finished=@($rows|Where-Object reason -CEQ build-finished)
 if($rows.Count-lt 5-or $finished.Count-ne 1-or $rows[-1].reason-cne 'build-finished'-or $finished[0].success-isnot [bool]-or -not $finished[0].success){throw 'Parser storage Cargo completion differs'}
 $expected=@{phase8_profile=@();mdedit_core=@();mdedit_markdown=@();pulldown_cmark=@()}
 if($Mode-ceq 'detail'){$expected.phase8_profile=@('allocation-profiling','parse-allocation-profiling');$expected.mdedit_markdown=@('parse-allocation-profiling');$expected.pulldown_cmark=@('mdedit-allocation-profiling')}
 foreach($name in $expected.Keys){
  $r=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq $name})
  $kind=if($name-ceq 'phase8_profile'){'example'}else{'lib'}
  if($r.Count-ne 1-or (@($r[0].target.kind)-join ',')-cne $kind-or $r[0].profile.opt_level-cne '3'-or $r[0].profile.test-isnot [bool]-or $r[0].profile.test-or $r[0].profile.debug_assertions-isnot [bool]-or $r[0].profile.debug_assertions-or (@($r[0].features|Sort-Object)-join ',')-cne (@($expected[$name]|Sort-Object)-join ',')){throw "Parser storage dependency recipe/features differ: $name"}
 }
 $artifact=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq 'phase8_profile'})[0]
 if(-not ([IO.Path]::IsPathFullyQualified([string]$artifact.executable)-or [string]$artifact.executable-cmatch '^[A-Za-z]:[\\/]')){throw 'Parser storage example executable differs'}
 [string]$artifact.executable
}
function Assert-Phase8ParserStorageSources {
 param($Build,[string]$Repository,[switch]$Native)
 if($Build.source_commit-cnotmatch '^[a-f0-9]{40}$'-or $Build.source_sha256-isnot [Collections.IDictionary]-or $Build.source_sha256.Count-lt 300-or $Build.binary_sha256-cnotmatch '^[A-F0-9]{64}$'){throw 'Parser storage frozen source identity differs'}
 $paths=@($Build.source_sha256.Keys|Sort-Object)
 if(-not $Native-and (Compare-Object -CaseSensitive $paths @(Get-Phase8EditCostSources $Repository $Build.source_commit|Sort-Object))){throw 'Parser storage source membership differs'}
 foreach($path in $paths){if([IO.Path]::IsPathRooted($path)-or $path-match '(^|[\\/])\.\.([\\/]|$)'){throw 'Parser storage source path differs'}}
 $bytes=Read-Phase8GitBytes $Repository (@('-c','core.autocrlf=false','-c','core.eol=lf','archive','--format=tar',$Build.source_commit,'--')+$paths) 'Parser storage Git source unavailable'
 $stream=[IO.MemoryStream]::new($bytes,$false);$tar=[System.Formats.Tar.TarReader]::new($stream,$false);$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 try{while($null-ne ($entry=$tar.GetNextEntry())){
  if($entry.Name-cin $paths-and $null-ne $entry.DataStream){
   $buffer=[IO.MemoryStream]::new();try{$entry.DataStream.CopyTo($buffer);$data=$buffer.ToArray()}finally{$buffer.Dispose()}
   $sha=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data));$pin=[string]$Build.source_sha256[$entry.Name]
   if($pin-cne $sha){if(-not $Native){throw "Parser storage Git source pin differs: $($entry.Name)"};Assert-Phase8Identity $pin $data 'Parser storage native Git source pin differs'}
   $null=$seen.Add($entry.Name)
  }
 }}finally{$tar.Dispose();$stream.Dispose()}
 if($seen.Count-ne $paths.Count){throw 'Parser storage Git source file missing'}
}
function Test-Phase8ParserStorageDiagnostics {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$boundary=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 if(-not $root.StartsWith($boundary+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Parser storage diagnostic outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Parser storage linked diagnostic ancestor'};if($a.FullName-ceq $boundary){$matched=$true;break}}
 if(-not $matched){throw 'Parser storage diagnostic ancestor differs'}
 $all=@(Get-ChildItem -LiteralPath $root -Recurse -Force)
 if(@($all|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Parser storage linked diagnostic child'}
 $policy=Join-Path $PSScriptRoot phase8-parser-storage-diagnostics-inventory.json
 if('F3C5305E050074DD4C4309C283BF3EF2D5C6AAFF6555C7AF79E9579C3B17FB7E'-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes($policy)))){throw 'Parser storage fixed inventory policy differs'}
 $expected=Get-Content $policy -Raw|ConvertFrom-Json -AsHashtable;$manifest=Get-Content (Join-Path $root raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 $files=@($all|Where-Object {-not $_.PSIsContainer}|ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')}|Where-Object {$_-cnotin @('raw.manifest.json','README.md')})
 if($manifest.schema-ne 1-or $expected.files.Count-ne 261-or $expected.attempts.Count-ne 36-or (Compare-Object -CaseSensitive @($files|Sort-Object) @($expected.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($manifest.files.Keys|Sort-Object) @($expected.files.Keys|Sort-Object))-or ($manifest.attempts|ConvertTo-Json -Depth 5)-cne ($expected.attempts|ConvertTo-Json -Depth 5)){throw 'Parser storage diagnostic retained membership differs'}
 foreach($file in $expected.files.Keys){if($manifest.files[$file]-cne $expected.files[$file]-or (Get-FileHash -LiteralPath (Join-Path $root $file)).Hash-cne $expected.files[$file]){throw 'Parser storage diagnostic raw pin differs'}}
 $catalog=@(Import-Csv (Join-Path $root catalog.csv))
 if($catalog.Count-ne 36-or @($catalog|ForEach-Object {$_.directory+'|'+$_.fixture}|Select-Object -Unique).Count-ne 36){throw 'Parser storage diagnostic attempt keys differ'}
 foreach($attempt in $expected.attempts){
  $row=@($catalog|Where-Object {$_.directory-ceq $attempt.directory-and $_.fixture-ceq $attempt.fixture})
  foreach($field in @('kind','protocol','status','exit_code','source_commit')){if($row.Count-ne 1-or [string]$row[0].$field-cne [string]$attempt.$field){throw 'Parser storage diagnostic retained outcome differs'}}
 }
 $sources=@{baseline='6f24fc822fe169fb592043058bd9951e0ab0b279';candidate='8e7f0f8e41d099925bdba2b75d135c9a0bf1ec76'}
 $semanticCaptures=[Collections.Generic.List[object]]::new()
 foreach($variant in 'baseline','candidate'){
  $hostDir=Join-Path $root ('builds/'+$variant)
  foreach($kind in 'cpu','allocation'){
   $m=Get-Content (Join-Path $hostDir ($kind+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
   if($m.source_commit-cne $sources[$variant]-or $m.protocol-ne 4-or $m.measurement-cne $kind-or $m.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Parser storage host producer differs'}
   Assert-Phase8ParserStorageSources $m $Repository
   $null=Get-Phase8EditCostArtifact ([IO.File]::ReadAllLines((Join-Path $hostDir ($kind+'-cargo.jsonl')))) $kind -Protocol 4
   foreach($fixture in 'mixed-10kb','mixed-1mb'){
    $dir=Join-Path $root ($variant+'-'+$kind+'-'+$fixture);$capture=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable
    if(-not $capture.formal-or $capture.source_commit-cne $m.source_commit-or $capture.binary_sha256-cne $m.binary_sha256){throw 'Parser storage host probe producer differs'}
    $null=Read-Phase8EditCostRecords -Lines ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) -Cpu @(Import-Csv (Join-Path $dir cpu.csv)) -Capture $capture -Process (Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable) -Protocol 4
   }
  }
  $buildDir=Join-Path $root ('builds/'+$variant+'-diagnostics')
  foreach($mode in 'normal','detail'){
   $m=Get-Content (Join-Path $buildDir ($mode+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
   if($m.schema-ne 1-or $m.mode-cne $mode-or $m.source_commit-cne $sources[$variant]-or $m.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Parser storage diagnostic build differs'}
   Assert-Phase8ParserStorageSources $m $Repository
   $recipe=Read-Phase8GitBytes $Repository @('show',($m.source_commit+':'+$m.recipe_path)) 'Parser storage diagnostic recipe unavailable';Assert-Phase8Identity $m.recipe_sha256 $recipe 'Parser storage diagnostic recipe pin differs'
   $null=Get-Phase8ParserStorageArtifact ([IO.File]::ReadAllLines((Join-Path $buildDir ($mode+'-cargo.jsonl')))) $mode
   $dir=Join-Path $root ($variant+'-parse-'+$mode);$capture=Get-Content (Join-Path $dir capture-tools.json) -Raw|ConvertFrom-Json -AsHashtable
   if($capture.mode-cne $mode-or $capture.source_commit-cne $m.source_commit-or $capture.binary_sha256-cne $m.binary_sha256-or $capture.tool_sha256.Count-ne 8){throw 'Parser storage diagnostic capture identity differs'}
   foreach($tool in $capture.tool_sha256.Keys){$blob=Read-Phase8GitBytes $Repository @('show',($m.source_commit+':'+$tool)) 'Parser storage captured tool unavailable';Assert-Phase8Identity $capture.tool_sha256[$tool] $blob 'Parser storage captured tool pin differs';Assert-Phase8Identity $capture.tool_sha256[$tool] ([IO.File]::ReadAllBytes((Join-Path $Repository $tool))) 'Parser storage extraction tool changed'}
   $processes=@(Import-Csv (Join-Path $dir processes.csv))
   if($processes.Count-ne 6-or @($processes|Where-Object {$_.status-cne 'completed'-or $_.exit_code-ne '0'-or $_.samples_requested-ne '1'-or $_.warmups-ne '0'-or $_.layout-cne 'False'}).Count){throw 'Parser storage diagnostic process completion differs'}
   foreach($process in $processes){$semanticCaptures.Add([pscustomobject]@{variant=$variant;mode=$mode;fixture=$process.fixture;rows=@(Import-Csv (Join-Path $dir ($process.fixture+'.csv')))})}
   if($mode-ceq 'detail'){
    $scratch=Join-Path $Repository ('target/phase-08-parser-storage-costs/diagnostic-recompute-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $scratch -Force|Out-Null
    foreach($file in @('processes.csv')+@($processes|ForEach-Object {$_.fixture+'.csv';$_.fixture+'.stages.log'})){Copy-Item -LiteralPath (Join-Path $dir $file) -Destination $scratch}
    foreach($tool in @('scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1','scripts/extract-phase8-ownership.ps1','scripts/extract-phase8-builder.ps1','scripts/extract-phase8-storage.ps1')){& (Join-Path $Repository $tool) -Directory $scratch|Out-Null}
    foreach($file in Get-ChildItem -LiteralPath $scratch -File|Where-Object {$_.Name-cnotin @('processes.csv')-and $_.Name-notlike '*.stages.log'-and $_.Name-cnotin @($processes|ForEach-Object {$_.fixture+'.csv'})}){
     $original=Join-Path $dir $file.Name
     if((Get-Content -LiteralPath $file.FullName -TotalCount 1)-cne (Get-Content -LiteralPath $original -TotalCount 1)){throw 'Parser storage derived counter header differs'}
     # Historical ownership frame tables enumerate a Hashtable. Preserve their
     # captured byte order while comparing every value and duplicate count.
     $actual=@(Import-Csv -LiteralPath $file.FullName|ForEach-Object {$_|ConvertTo-Json -Compress})
     $saved=@(Import-Csv -LiteralPath $original|ForEach-Object {$_|ConvertTo-Json -Compress})
     if($actual.Count-ne $saved.Count-or ($actual.Count-and (Compare-Object -CaseSensitive $actual $saved))){throw ("Parser storage derived counters differ from original raw logs: "+$file.Name)}
    }
    $shapes=@(Import-Csv (Join-Path $scratch init-shape.csv));$init=@(Import-Csv (Join-Path $scratch init-allocations.csv))
    if($shapes.Count-ne 12){throw 'Parser storage constructor frame membership differs'}
    foreach($shape in $shapes){
     if($shape.node_bytes-ne '48'-or [long]$shape.node_capacity-ne (Get-Phase8ParserStorageCapacity ([long]$shape.nodes) $variant)){throw 'Parser storage constructor capacity model differs'}
     $tree=@($init|Where-Object {$_.fixture-ceq $shape.fixture-and $_.phase-ceq $shape.phase-and $_.stage-ceq 'tree_nodes'})
     if($tree.Count-ne 1-or [long]$tree[0].bytes_allocated-ne [long]$shape.node_capacity*48){throw 'Parser storage constructor request model differs'}
    }
   }
  }
 }
 Assert-Phase8ParserStorageSemantics $semanticCaptures
 $native=Get-Content (Join-Path $root builds/native/environment.json) -Raw|ConvertFrom-Json -AsHashtable
 if($native.source_commit-cne $sources.candidate-or $native.features-cne 'native-host-profiling'){throw 'Parser storage native producer differs'}
 Assert-Phase8ParserStorageSources $native $Repository -Native
 foreach($attempt in $catalog|Where-Object kind -CEQ native){
  $dir=Join-Path $root $attempt.directory;$v=Get-Content (Join-Path $dir verification.json) -Raw|ConvertFrom-Json;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json
  if($v.protocol-ne 6-or -not $v.formal-or $v.mapping_proofs-ne 3-or $v.samples-ne 1-or $v.warmups-ne 0-or $p.status-cne 'completed'-or $p.exit_code-ne 0){throw 'Parser storage native mapping outcome differs'}
  if((Get-FileHash (Join-Path $dir build-manifest.json)).Hash-cne (Get-FileHash (Join-Path $root builds/native/environment.json)).Hash){throw 'Parser storage native build binding differs'}
 }
 'Parser storage diagnostics:36 retained attempts /261 pinned files; original raw logs/counters/source models verified'
}
