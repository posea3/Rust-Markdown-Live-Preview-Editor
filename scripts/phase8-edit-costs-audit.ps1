#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-edit-costs-evidence.ps1)
. (Join-Path $PSScriptRoot phase8-edit-costs-provenance.ps1)
function Get-Phase8EditCostStageColumns {
 param([ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 'cohort','measurement','fixture','role','policy','allocation_measured','seq','parent','kind','sample','stage','wall_ns','user_ns','kernel_ns','process_ns','observer_ns','allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated','source_calls','source_input_bytes','source_chunks','source_wall_ns','source_generation','source_overflowed'
 if($Protocol-ge 2){'work_generation','grapheme_passes','grapheme_bytes','boundary_emits','owner_queries','reveal_groups','reveal_slots','work_overflowed'}
 if($Protocol-ge 3){'inline_groups','markdown_generation','parse_events','parse_nodes','scan_candidates','scan_accepted','scan_match_slots','markdown_overflowed'}
}
function Get-Phase8EditCostToolFiles {
 param([ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 @('scripts/build-phase8-edit-costs.ps1','scripts/profile-phase8-edit-costs.ps1','scripts/phase8-edit-costs.ps1','scripts/phase8-edit-costs-provenance.ps1','scripts/phase8-edit-costs-evidence.ps1','scripts/phase8-edit-costs-audit.ps1','scripts/phase8-evidence-identities.ps1','scripts/phase8-native-models.ps1','scripts/phase8-native-models.cs','scripts/tests/phase8-edit-costs.ps1','scripts/tests/phase8-edit-costs-reader.ps1','scripts/tests/phase8-edit-costs-provenance.ps1','scripts/tests/phase8-edit-costs-evidence.ps1','scripts/tests/phase8-edit-costs-audit.ps1','scripts/tests/fixtures/edit-costs-source-86f84.json','docs/performance/2026-12-04-edit-source-cpu/audit-evidence.ps1')
 @('scripts/tests/phase8-edit-costs-boundary.ps1','scripts/tests/phase8-edit-costs-runner.ps1','scripts/tests/phase8-edit-costs-proof-states.ps1','scripts/tests/phase8-edit-costs-publication.ps1','scripts/tests/phase8-edit-costs-parent-counters.ps1','scripts/phase8-edit-costs-diagnostics.ps1','scripts/phase8-edit-costs-diagnostics-inventory.json','scripts/tests/phase8-edit-costs-diagnostics.ps1')
 if($Protocol-ge 3){'scripts/tests/phase8-group-parse-scan-protocol.ps1','scripts/tests/phase8-group-parse-scan-evidence.ps1','scripts/tests/phase8-group-parse-scan-audit.ps1','docs/performance/2026-12-04-group-parse-scan-cpu/audit-evidence.ps1','scripts/phase8-group-parse-scan-diagnostics.ps1','scripts/phase8-group-parse-scan-diagnostics-inventory.json','scripts/tests/phase8-group-parse-scan-diagnostics.ps1'}
 if($Protocol-ge 3){'scripts/tests/phase8-group-parse-scan-review.ps1'}
 if($Protocol-eq 4){'scripts/tests/phase8-parser-storage-protocol.ps1','scripts/tests/phase8-parser-storage-evidence.ps1','scripts/phase8-parser-storage-evidence.ps1','scripts/build-phase8-parser-storage-diagnostics.ps1'}
 if($Protocol-eq 4){'scripts/tests/phase8-parser-storage-build.ps1','scripts/tests/phase8-parser-storage-review.ps1'}
 if($Protocol-eq 5){'scripts/tests/phase8-parser-copy-text-protocol.ps1','scripts/tests/phase8-parser-copy-text-evidence.ps1','scripts/tests/phase8-parser-copy-text-markers.ps1','scripts/tests/phase8-parser-copy-kernels.ps1','scripts/phase8-parser-copy-text-evidence.ps1','scripts/phase8-parser-copy-kernels.ps1','scripts/build-phase8-parser-copy-kernels.ps1','scripts/profile-phase8-parser-copy-kernels.ps1','scripts/phase8-parser-storage-diagnostics.ps1'}
 if($Protocol-eq 5){'scripts/phase8-parser-copy-text-diagnostics.ps1','scripts/phase8-parser-copy-text-diagnostics-inventory.json','scripts/tests/phase8-parser-copy-text-diagnostics.ps1','scripts/tests/phase8-parser-copy-text-audit.ps1','scripts/tests/phase8-parser-copy-text-review.ps1','docs/performance/2026-12-06-parser-copy-text-cpu/audit-evidence.ps1','scripts/profile-phase8.ps1','scripts/phase8-csv-records.ps1','scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1','scripts/extract-phase8-ownership.ps1','scripts/extract-phase8-builder.ps1','scripts/extract-phase8-storage.ps1','scripts/phase8-storage-models.ps1'}
 if($Protocol-eq 5){'scripts/phase8-parser-copy-ordinary.ps1','scripts/build-phase8-parser-copy-ordinary.ps1','scripts/tests/phase8-parser-copy-text-final.ps1'}
 if($Protocol-eq 5){'scripts/phase8-parser-copy-ordinary-inventory.json','scripts/tests/phase8-parser-copy-ordinary.ps1','scripts/phase8-diagnostic-scratch.ps1','scripts/tests/phase8-diagnostic-scratch.ps1','scripts/tests/phase8-diagnostic-case.ps1'}
 if($Protocol-eq 4){'scripts/phase8-parser-storage-diagnostics.ps1','scripts/phase8-parser-storage-diagnostics-inventory.json','scripts/tests/phase8-parser-storage-diagnostics.ps1','scripts/tests/phase8-parser-storage-audit.ps1','docs/performance/2026-12-06-parser-storage-cpu/audit-evidence.ps1','scripts/profile-phase8.ps1','scripts/phase8-csv-records.ps1','scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1','scripts/extract-phase8-ownership.ps1','scripts/extract-phase8-builder.ps1','scripts/extract-phase8-storage.ps1','scripts/phase8-storage-models.ps1'}
 if($Protocol-ge 2){'scripts/tests/phase8-grapheme-reveal-protocol.ps1','scripts/tests/phase8-grapheme-reveal-evidence.ps1','scripts/tests/phase8-grapheme-reveal-audit.ps1','docs/performance/2026-12-04-grapheme-reveal-cpu/audit-evidence.ps1'}
 if($Protocol-ge 2){'scripts/tests/phase8-grapheme-reveal-review.ps1'}
 if($Protocol-ge 2){'scripts/phase8-grapheme-reveal-diagnostics.ps1','scripts/phase8-grapheme-reveal-diagnostics-inventory.json','scripts/tests/phase8-grapheme-reveal-diagnostics.ps1'}
}
function Get-Phase8EditCostRawFiles {
 @('.edit-cost-archive','environment.json','cpu-build.json','allocation-build.json','cpu-cargo.jsonl','allocation-cargo.jsonl','cpu-build.log','allocation-build.log','Cargo.lock.snapshot')
 foreach($s in @(Get-Phase8EditCostSchedule)){foreach($name in @('.edit-cost-run','capture.json','process.json','cpu.csv','stdout.log','stderr.log')){$s.cohort+'/'+$name}}
}
function Assert-Phase8EditCostOwnedRoot {
 param([string]$Directory,[string]$Measurement,[string]$Repository,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 $root=[IO.Path]::GetFullPath($Directory)
 $boundary=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 if(-not $root.StartsWith($boundary+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Edit-cost archive outside repository boundary'}
 $item=Get-Item -LiteralPath $root -Force -ErrorAction SilentlyContinue
 if(-not $item-or -not $item.PSIsContainer){throw 'Edit-cost archive root missing'}
 $matchedAncestor=$false
 for($parent=$item;$null-ne $parent;$parent=$parent.Parent){
  if($parent.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Edit-cost linked archive ancestor'}
  if($parent.FullName.TrimEnd([IO.Path]::DirectorySeparatorChar)-ceq $boundary){$matchedAncestor=$true;break}
 }
 if(-not $matchedAncestor){throw 'Edit-cost declared repository is not an actual archive ancestor'}
 foreach($child in @(Get-ChildItem -LiteralPath $root -Force -Recurse)){if($child.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Edit-cost linked archive child'}}
 $marker=Join-Path $root '.edit-cost-archive'
 if(-not (Test-Path -LiteralPath $marker -PathType Leaf)-or [IO.File]::ReadAllText($marker)-cne ('phase8-edit-costs-v'+$Protocol+'/'+$Measurement)){throw 'Edit-cost archive ownership differs'}
 return $root
}
function Remove-Phase8EditCostCertificates {
 param([string[]]$Directories,[switch]$BestEffort)
 # This is the only authoritative record. Invalidate it before either side.
 foreach($name in @('pair-complete.json','.pair-complete.json.pending')){
  $path=Join-Path $Directories[0] $name
  if(Test-Path -LiteralPath $path){if((Get-Item -LiteralPath $path -Force).PSIsContainer){if($BestEffort){continue};throw 'Edit-cost pair output is a directory'};Remove-Item -LiteralPath $path -Force}
 }
 foreach($root in $Directories){foreach($name in @('verification.json','comparison.json','roots.csv','stages.csv','proofs.csv','cohorts.csv')){
  foreach($file in @($name,('.'+$name+'.pending'))){$path=Join-Path $root $file;if(Test-Path -LiteralPath $path){if((Get-Item -LiteralPath $path -Force).PSIsContainer){if($BestEffort){continue};throw 'Edit-cost derived output is a directory'};Remove-Item -LiteralPath $path -Force}}
 }}
}
function Read-Phase8EditCostArchive {
 param([string]$Directory,[string]$Measurement,[string]$Repository,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 $raw=@(Get-Phase8EditCostRawFiles);$derived=@('verification.json','comparison.json','roots.csv','stages.csv','proofs.csv','cohorts.csv')
 $allowed=@($raw)+@('raw.manifest.json','validation.json')+$derived+@($derived|ForEach-Object {'.'+$_+'.pending'})
 if($Measurement-ceq 'cpu'){$allowed+=@('audit-evidence.ps1','pair-complete.json','.pair-complete.json.pending')}
 $actual=@(Get-ChildItem -LiteralPath $Directory -Force -Recurse -File|ForEach-Object {[IO.Path]::GetRelativePath($Directory,$_.FullName).Replace('\','/')})
 if(@($actual|Where-Object {$_-cnotin $allowed}).Count-or @($raw|Where-Object {$_-cnotin $actual}).Count){throw 'Edit-cost archive file membership differs'}
 $dirs=@(Get-ChildItem -LiteralPath $Directory -Force -Recurse -Directory|ForEach-Object {[IO.Path]::GetRelativePath($Directory,$_.FullName).Replace('\','/')})
 if((Compare-Object @($dirs|Sort-Object) @((Get-Phase8EditCostSchedule).cohort|Sort-Object))){throw 'Edit-cost archive directory membership differs'}
 $manifest=Get-Content (Join-Path $Directory raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 if($manifest.schema-ne 1-or $manifest.measurement-cne $Measurement-or $manifest.files-isnot [Collections.IDictionary]-or (Compare-Object @($manifest.files.Keys|Sort-Object) @($raw|Sort-Object))){throw 'Edit-cost raw manifest membership differs'}
 foreach($file in $raw){if($manifest.files[$file]-cnotmatch '^[A-F0-9]{64}$'-or $manifest.files[$file]-cne (Get-FileHash -LiteralPath (Join-Path $Directory $file)).Hash){throw "Edit-cost raw pin differs: $file"}}
 $validation=Get-Content (Join-Path $Directory validation.json) -Raw|ConvertFrom-Json -AsHashtable;$tools=@(Get-Phase8EditCostToolFiles -Protocol $Protocol)
 if($validation.schema-ne 1-or $validation.tool_sha256-isnot [Collections.IDictionary]-or (Compare-Object @($validation.tool_sha256.Keys|Sort-Object) @($tools|Sort-Object))){throw 'Edit-cost current tool inventory differs'}
 foreach($tool in $tools){Assert-Phase8Identity $validation.tool_sha256[$tool] ([IO.File]::ReadAllBytes((Join-Path $Repository $tool))) "Edit-cost current tool differs: $tool"}
 $env=Get-Content (Join-Path $Directory environment.json) -Raw|ConvertFrom-Json -AsHashtable
 $builds=@{}
 foreach($kind in @('cpu','allocation')){
  $build=Get-Content (Join-Path $Directory ($kind+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
  if($build.schema-ne 1-or $build.protocol-ne $Protocol-or $build.measurement-cne $kind-or $build.features-cne (@(Get-Phase8EditCostFeatures $kind)-join ',')-or $build.binary_sha256-cnotmatch '^[A-F0-9]{64}$'-or $build.source_commit-cne $env.source_commit-or $build.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $build.lock_sha256-cne (Get-FileHash (Join-Path $Directory Cargo.lock.snapshot)).Hash-or $build.lock_sha256-cne $env.lock_sha256-or $build.recipe_sha256-cne $build.source_sha256['scripts/build-phase8-edit-costs.ps1']){throw 'Edit-cost frozen build/lock/recipe differs'}
  Assert-Phase8EditCostProducer $build $Repository -Protocol $Protocol
  $null=Get-Phase8EditCostArtifact -Lines ([IO.File]::ReadAllLines((Join-Path $Directory ($kind+'-cargo.jsonl')))) -Measurement $kind -Protocol $Protocol
  $builds[$kind]=$build
 }
 if($env.schema-ne 1-or -not $env.cpu-or -not $env.rustc-or -not $env.os-or $env.logical_processors-lt 1-or $env.logical_processors-gt 1024-or (Compare-Object @($builds.cpu.source_sha256.Keys|Sort-Object) @($builds.allocation.source_sha256.Keys|Sort-Object))){throw 'Edit-cost environment/source identities differ'}
 foreach($file in $builds.cpu.source_sha256.Keys){if($builds.cpu.source_sha256[$file]-cne $builds.allocation.source_sha256[$file]){throw 'Edit-cost build sources differ'}}
 $roots=[Collections.Generic.List[object]]::new();$stages=[Collections.Generic.List[object]]::new();$proofs=[Collections.Generic.List[object]]::new();$lifetimes=[Collections.Generic.List[object]]::new()
 function EditMedian($Values){$values=@($Values|ForEach-Object {[long]$_}|Sort-Object);return $values[[int][Math]::Floor($values.Count/2)]}
 foreach($s in @(Get-Phase8EditCostSchedule)){
  $dir=Join-Path $Directory $s.cohort;$captureText=[IO.File]::ReadAllText((Join-Path $dir capture.json))
  $m=$captureText|ConvertFrom-Json -AsHashtable;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
  foreach($field in @('fixture','role','policy','samples','warmups')){if([string]$m[$field]-cne [string]$s.$field){throw 'Edit-cost captured schedule differs'}}
  $features=if($Measurement-ceq 'cpu'){'edit-cost-profiling'}else{'edit-cost-allocation-profiling'}
  if($m.formal-isnot [bool]-or -not $m.formal-or $m.measurement-cne $Measurement-or $m.features-cne $features-or $m.source_commit-cne $env.source_commit-or $m.binary_sha256-cne $builds[$Measurement].binary_sha256-or $p.logical_processors-ne $env.logical_processors-or [IO.File]::ReadAllText((Join-Path $dir '.edit-cost-run'))-cne $m.run_id-or (Get-Item -LiteralPath (Join-Path $dir stderr.log)).Length-ne 0){throw 'Edit-cost captured build/run identity differs'}
  $text=[Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes((Join-Path $dir stdout.log)))
  if(-not $text.EndsWith("`n")){throw 'Edit-cost torn final wire record'}
  $r=Read-Phase8EditCostRecords -Lines ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) -Cpu @(Import-Csv -LiteralPath (Join-Path $dir cpu.csv)) -Capture $m -Process $p -Protocol $Protocol
  if($Protocol-eq 4-and $Measurement-ceq 'allocation'-and $s.policy-ceq 'baseline'){
   . (Join-Path $PSScriptRoot phase8-parser-storage-evidence.ps1)
   Assert-Phase8ParserStorageBaselineOccurrence $r.rows $s.cohort $s.fixture $s.role
  }
  if($Protocol-eq 5-and $Measurement-ceq 'allocation'-and $s.policy-ceq 'baseline'){
   . (Join-Path $PSScriptRoot phase8-parser-copy-text-evidence.ps1)
   Assert-Phase8ParserCopyTextBaselineOccurrence $r.rows $s.cohort $s.fixture $s.role
  }
  $json=[Text.Json.JsonDocument]::Parse($captureText)
  try{$started=[DateTimeOffset]::Parse($json.RootElement.GetProperty('started_utc').GetString(),[Globalization.CultureInfo]::InvariantCulture).ToFileTime()}finally{$json.Dispose()}
  if($started-gt [long]$p.process_creation_100ns){throw 'Edit-cost capture starts after process creation'}
  $lifetimes.Add([pscustomobject]@{run_id=$m.run_id;pid=$p.pid;started=$started;creation=[long]$p.process_creation_100ns;exited=[long]$p.process_exit_100ns;cohort=$s.cohort;measurement=$Measurement})
  foreach($row in $r.rows){$entry=[ordered]@{cohort=$s.cohort;measurement=$Measurement;fixture=$s.fixture;role=$s.role;policy=$s.policy;allocation_measured=($Measurement-ceq 'allocation')};foreach($prop in $row.PSObject.Properties){$entry[$prop.Name]=$prop.Value};$entry.Remove('BEGIN');$entry.Remove('END');$stages.Add([pscustomobject]$entry)}
  foreach($proof in $r.proofs){$entry=[ordered]@{cohort=$s.cohort;measurement=$Measurement;policy=$s.policy;fixture=$s.fixture};foreach($prop in $proof.PSObject.Properties){$entry[$prop.Name]=$prop.Value};$proofs.Add([pscustomobject]$entry)}
  $samples=@($r.rows|Where-Object {$_.stage-ceq 'edit_total'-and $_.kind-ceq 'sample'})
  $edits=@($r.proofs|Where-Object {$_.point-ceq 'edit'-and $_.kind-ceq 'sample'})
  $semantic=@($edits|ForEach-Object {$identity=@($_.source_digest,$_.display_digest,$_.projection_digest,$_.caret_digest,$_.stops,$_.widgets);if($Protocol-ge 3){$identity+=$_.extension_digest};$identity-join '|'}|Select-Object -Unique)
  if($samples.Count-ne $s.samples-or $edits.Count-ne $s.samples-or $semantic.Count-ne 1){throw 'Edit-cost sample semantic membership differs'}
  $root=[ordered]@{cohort=$s.cohort;measurement=$Measurement;fixture=$s.fixture;role=$s.role;policy=$s.policy;semantics=$semantic[0];observed_peak_working_set_bytes=[long]$p.observed_peak_working_set_bytes}
  foreach($field in @('process_ns','wall_ns','bytes_allocated','source_calls','source_input_bytes','source_chunks')){$root[$field]=EditMedian @($samples|ForEach-Object {$_.$field})}
  $root.requests=EditMedian @($samples|ForEach-Object {[long]$_.allocations+[long]$_.reallocations})
  foreach($field in @('projection_capacity','stop_capacity','widget_heap_bytes','display_capacity')+$(if($Protocol-ge 2){@('reveal_heap_bytes')+$(if($Protocol-ge 3){@('extension_heap_bytes')}else{@()})}else{@()})){$root[$field]=EditMedian @($edits|ForEach-Object {$_.$field})}
  if($Protocol-ge 2){foreach($field in @('owner_queries','reveal_groups')+$(if($Protocol-ge 3){@('parse_events','parse_nodes','scan_candidates','scan_accepted','inline_groups','reveal_slots','scan_match_slots')}else{@()})){$root[$field]=EditMedian @($samples|ForEach-Object {$_.$field})}}
  $roots.Add([pscustomobject]$root)
 }
 [pscustomobject]@{roots=$roots.ToArray();stages=$stages.ToArray();proofs=$proofs.ToArray();lifetimes=$lifetimes.ToArray();environment_sha256=(Get-FileHash (Join-Path $Directory environment.json)).Hash;builds=$builds;raw_files=$raw.Count;tools=$tools.Count}
}
function Invoke-Phase8EditCostAudit {
 param([string]$CpuDirectory,[string]$AllocationDirectory,[string]$Repository,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 # Validate both complete trees and ownership before invalidating either root.
 $left=Assert-Phase8EditCostOwnedRoot $CpuDirectory cpu $Repository -Protocol $Protocol;$right=Assert-Phase8EditCostOwnedRoot $AllocationDirectory allocation $Repository -Protocol $Protocol
 if($left-ceq $right-or $left.StartsWith($right+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)-or $right.StartsWith($left+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Edit-cost archive roots overlap'}
 $dirs=@($left,$right)
 try{
  Remove-Phase8EditCostCertificates $dirs
  $cpu=Read-Phase8EditCostArchive $left cpu $Repository -Protocol $Protocol;$allocation=Read-Phase8EditCostArchive $right allocation $Repository -Protocol $Protocol
  if($cpu.environment_sha256-cne $allocation.environment_sha256-or $cpu.builds.cpu.binary_sha256-cne $allocation.builds.cpu.binary_sha256-or $cpu.builds.allocation.binary_sha256-cne $allocation.builds.allocation.binary_sha256){throw 'Edit-cost experiments use different frozen producers'}
  $ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$lives=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);$previous=0L
  foreach($life in @($cpu.lifetimes)+@($allocation.lifetimes)){
   if(-not $ids.Add($life.run_id)-or -not $lives.Add(([string]$life.pid+'|'+$life.creation))-or $life.started-lt $previous-or $life.creation-lt $previous){throw 'Edit-cost reused/overlapping process lifetime'}
   $previous=$life.exited
  }
  Assert-Phase8EditCostProofAgreement (@($cpu.proofs)+@($allocation.proofs)) -Protocol $Protocol
  if($Protocol-eq 4){
   . (Join-Path $PSScriptRoot phase8-parser-storage-evidence.ps1)
   Assert-Phase8ParserStorageBaseline (@($cpu.roots)+@($allocation.roots))
  }
  if($Protocol-eq 5){
   . (Join-Path $PSScriptRoot phase8-parser-copy-text-evidence.ps1)
   Assert-Phase8ParserCopyTextBaseline (@($cpu.roots)+@($allocation.roots))
  }
  $comparison=Get-Phase8EditCostComparison (@($cpu.roots)+@($allocation.roots)) -Protocol $Protocol
  for($i=0;$i-lt 2;$i++){
   $data=@($cpu,$allocation)[$i];$dir=$dirs[$i]
   $data.roots|Export-Csv -LiteralPath (Join-Path $dir '.roots.csv.pending') -NoTypeInformation
   $data.stages|Select-Object -Property @(Get-Phase8EditCostStageColumns -Protocol $Protocol)|Export-Csv -LiteralPath (Join-Path $dir '.stages.csv.pending') -NoTypeInformation
   $data.proofs|Export-Csv -LiteralPath (Join-Path $dir '.proofs.csv.pending') -NoTypeInformation
   Get-Phase8EditCostSchedule|Export-Csv -LiteralPath (Join-Path $dir '.cohorts.csv.pending') -NoTypeInformation
   $comparison|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $dir '.comparison.json.pending')
   @{schema=2;protocol=$Protocol;state='prepared';authoritative=$false;measurement=@('cpu','allocation')[$i];prepared_cohorts=12;raw_files=$data.raw_files;tools=$data.tools;source_commit=$data.builds.cpu.source_commit;environment_sha256=$data.environment_sha256}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $dir '.verification.json.pending')
  }
  foreach($dir in $dirs){foreach($name in @('roots.csv','stages.csv','proofs.csv','cohorts.csv','comparison.json')){Move-Item -LiteralPath (Join-Path $dir ('.'+$name+'.pending')) -Destination (Join-Path $dir $name)}}
  # Per-side records are explicitly non-authoritative. Only the final atomic
  # pair record can certify them, including after an uncatchable interruption.
  foreach($dir in $dirs){Move-Item -LiteralPath (Join-Path $dir '.verification.json.pending') -Destination (Join-Path $dir verification.json)}
  $hashes=@{}
  for($i=0;$i-lt 2;$i++){foreach($file in @(Get-Phase8EditCostPairFiles)){$hashes[(@('cpu','allocation')[$i]+'/'+$file)]=(Get-FileHash -LiteralPath (Join-Path $dirs[$i] $file)).Hash}}
  @{schema=1;complete=$true;authoritative=$true;cohorts=24;optimization_accepted=$comparison.optimization_accepted;cpu_speedup_claim=$comparison.cpu_speedup_claim;environment_sha256=$cpu.environment_sha256;files=$hashes}|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $left '.pair-complete.json.pending')
  Move-Item -LiteralPath (Join-Path $left '.pair-complete.json.pending') -Destination (Join-Path $left pair-complete.json)
  $null=Assert-Phase8EditCostPairCompletion $left $right
  return $comparison
 }catch{Remove-Phase8EditCostCertificates $dirs -BestEffort;throw "Edit-cost audit failed: $($_.Exception.Message)"}
}
function Get-Phase8EditCostPairFiles {
 @(Get-Phase8EditCostRawFiles)+@('raw.manifest.json','validation.json','roots.csv','stages.csv','proofs.csv','cohorts.csv','comparison.json','verification.json')
}
function Assert-Phase8EditCostPairCompletion {
 param([string]$CpuDirectory,[string]$AllocationDirectory)
 $certificate=Get-Content -LiteralPath (Join-Path $CpuDirectory pair-complete.json) -Raw|ConvertFrom-Json -AsHashtable
 $files=@(Get-Phase8EditCostPairFiles);$expected=@(foreach($kind in @('cpu','allocation')){foreach($file in $files){$kind+'/'+$file}})
 if($certificate.schema-ne 1-or $certificate.complete-isnot [bool]-or -not $certificate.complete-or $certificate.authoritative-isnot [bool]-or -not $certificate.authoritative-or $certificate.cohorts-ne 24-or (Compare-Object -CaseSensitive @($certificate.files.Keys|Sort-Object) @($expected|Sort-Object))){throw 'Edit-cost authoritative pair record differs'}
 foreach($kind in @('cpu','allocation')){
  $dir=if($kind-ceq 'cpu'){$CpuDirectory}else{$AllocationDirectory}
  $prepared=Get-Content -LiteralPath (Join-Path $dir verification.json) -Raw|ConvertFrom-Json -AsHashtable
  if($prepared.state-cne 'prepared'-or $prepared.authoritative-isnot [bool]-or $prepared.authoritative-or $prepared.environment_sha256-cne $certificate.environment_sha256){throw 'Edit-cost per-side prepared record differs'}
  foreach($file in $files){if($certificate.files[$kind+'/'+$file]-cne (Get-FileHash -LiteralPath (Join-Path $dir $file)).Hash){throw 'Edit-cost pair output/data binding differs'}}
 }
 return $certificate
}
