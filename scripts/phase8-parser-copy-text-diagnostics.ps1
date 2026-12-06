#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-parser-storage-diagnostics.ps1)
. (Join-Path $PSScriptRoot phase8-parser-copy-kernels.ps1)
. (Join-Path $PSScriptRoot phase8-diagnostic-scratch.ps1)
function Assert-Phase8ParserCopyTextInventory {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$boundary=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 if(-not $root.StartsWith($boundary+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Parser copy diagnostic outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Parser copy linked diagnostic ancestor'};if($a.FullName-ceq $boundary){$matched=$true;break}}
 if(-not $matched){throw 'Parser copy diagnostic ancestor differs'}
 $all=@(Get-ChildItem -LiteralPath $root -Recurse -Force)
 if(@($all|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Parser copy linked diagnostic child'}
 $policy=Join-Path $PSScriptRoot phase8-parser-copy-text-diagnostics-inventory.json
 if('ADAC0D95F4998514A3E6A0698A429FDF50522BCE129AFBAEEF80D442DF247805'-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes($policy)))){throw 'Parser copy fixed inventory policy differs'}
 $expected=Get-Content $policy -Raw|ConvertFrom-Json -AsHashtable;$m=Get-Content (Join-Path $root raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 $files=@($all|Where-Object {-not $_.PSIsContainer}|ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')}|Where-Object {$_-cnotin @('raw.manifest.json','README.md')})
 if($m.schema-ne 1-or $expected.files.Count-ne 773-or $expected.attempts.Count-ne 102-or (Compare-Object -CaseSensitive @($files|Sort-Object) @($expected.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($m.files.Keys|Sort-Object) @($expected.files.Keys|Sort-Object))-or ($m.attempts|ConvertTo-Json -Depth 6)-cne ($expected.attempts|ConvertTo-Json -Depth 6)){throw 'Parser copy retained diagnostic membership differs'}
 foreach($file in $expected.files.Keys){if($m.files[$file]-cne $expected.files[$file]-or (Get-FileHash -LiteralPath (Join-Path $root $file)).Hash-cne $expected.files[$file]){throw 'Parser copy diagnostic raw pin differs'}}
 $catalog=@(Import-Csv (Join-Path $root catalog.csv))
 if($catalog.Count-ne 102-or @($catalog|ForEach-Object {$_.directory+'|'+$_.fixture}|Select-Object -Unique).Count-ne 102){throw 'Parser copy diagnostic attempt keys differ'}
 foreach($attempt in $expected.attempts){
  $row=@($catalog|Where-Object {$_.directory-ceq $attempt.directory-and $_.fixture-ceq $attempt.fixture})
  foreach($field in @('kind','protocol','mode','route','policy','iterations','status','exit_code','source_commit','run_id')){if($row.Count-ne 1-or [string]$row[0].$field-cne [string]$attempt.$field){throw 'Parser copy diagnostic retained outcome differs'}}
 }
 return $catalog
}
function Get-Phase8ParserCopyTextKernels {
 param([string]$Directory)
 foreach($d in Get-ChildItem -LiteralPath $Directory -Directory -Filter '*-kernel-*'|Sort-Object Name){
  $m=Get-Content (Join-Path $d.FullName capture.json) -Raw|ConvertFrom-Json -AsHashtable
  $p=Get-Content (Join-Path $d.FullName process.json) -Raw|ConvertFrom-Json -AsHashtable
  $r=Read-Phase8ParserCopyKernel ([IO.File]::ReadAllLines((Join-Path $d.FullName stdout.log))) $m @(Import-Csv (Join-Path $d.FullName cpu.csv)) $p
  [pscustomobject][ordered]@{directory=$d.Name;variant=($d.Name-split '-')[0];fixture=$r.fixture;mode=$r.mode;route=$r.route;policy=$r.policy;iterations=$r.iterations;warmups=$r.warmups;parse_work_measured=($r.route-ceq 'parse');proof_scope='syntax-root-debug';work_wall_ns=$r.work_wall_ns;process_ns=$r.process_ns;requests=$r.requests;bytes_allocated=$r.bytes_allocated;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;syntax_digest=$r.syntax_digest;growth=($r.growth-join '|')}
 }
}
function Get-Phase8ParserCopyTextOwnedFields {
 param([string]$Directory)
 foreach($fixture in 'mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense'){
  $lines=[IO.File]::ReadAllLines((Join-Path $Directory ('candidate-parse-detail/'+$fixture+'.stages.log')))
  $frames=@($lines|Where-Object {$_-clike 'owned-link-text,*'})
  if($frames.Count-ne 2){throw 'Parser copy owned text frame membership differs'}
  foreach($call in 1,2){
   $frame=@($frames|Where-Object {($_-split ',')[1]-ceq [string]$call})
   if($frame.Count-ne 1){throw 'Parser copy owned text call identity differs'};$p=$frame[0]-split ','
   if($p.Count-ne 6){throw 'Parser copy owned text frame width differs'};foreach($i in 2..5){$null=ConvertTo-Phase8EditCostNumber $p[$i]}
   if([long]$p[4]-gt 15L*[long]$p[2]-or ([long]$p[2]-eq 0-and [long]$p[4]-ne 0)-or ([long]$p[3]-eq 0-and [long]$p[5]-ne 0)){throw 'Parser copy owned text bounds differ'}
   [pscustomobject][ordered]@{fixture=$fixture;phase=$(if($call-eq 1){'load'}else{'edit'});nonempty_inline_fields=[long]$p[2];nonempty_heap_fields=[long]$p[3];inline_value_bytes=[long]$p[4];heap_value_bytes=[long]$p[5]}
  }
 }
}
function Assert-Phase8ParserCopyTextTable {
 param([object[]]$Expected,[string]$Path)
 $actual=@(Import-Csv -LiteralPath $Path|ConvertTo-Csv -NoTypeInformation);$rows=@($Expected|ConvertTo-Csv -NoTypeInformation)
 if($actual.Count-ne $rows.Count-or (Compare-Object -CaseSensitive $actual $rows)){throw 'Parser copy published observation table differs'}
}
function Get-Phase8ParserCopyTextRegressions {
 param([string]$Directory,[string]$CpuDirectory=(Join-Path (Split-Path $Directory -Parent) '2026-12-06-parser-copy-text-cpu'),[string]$AllocationDirectory=(Join-Path (Split-Path $Directory -Parent) '2026-12-06-parser-copy-text-allocation'))
 $rows=@(Get-Phase8ParserStorageStandaloneComparison $Directory)
 $kernels=@(Get-Phase8ParserCopyTextKernels $Directory)
 foreach($after in $kernels|Where-Object {$_.variant-ceq 'candidate'}){
  $before=@($kernels|Where-Object {$_.variant-ceq 'baseline'-and $_.fixture-ceq $after.fixture-and $_.mode-ceq $after.mode-and $_.route-ceq $after.route-and $_.policy-ceq 'baseline'})
  if($before.Count-ne 1){throw 'Parser copy paired kernel membership differs'}
  foreach($metric in 'process_ns','work_wall_ns','requests','bytes_allocated','observed_peak_working_set_bytes'){
   $a=[long]$before[0].$metric;$b=[long]$after.$metric
   $label=if($after.mode-ceq 'cpu'-and $after.route-ceq 'parse'){'kernel-work-cpu'}else{'kernel-'+$after.mode}
   $rows+=[pscustomobject][ordered]@{mode=$label;fixture=$after.fixture;phase=$after.route;stage=('batch'+$after.iterations);metric=$metric;baseline=$a;optimized=$b;delta=($b-$a)}
  }
  if($after.route-ceq 'growth'){
   $a=$before[0].growth-split '\|';$b=$after.growth-split '\|'
   $metrics=@{4='initial_capacity';5='final_capacity';6='nodes';7='growth_calls';8='address_changes';9='live_nodes_at_growth';10='relocated_live_bytes';11='requested_capacity_bytes';12='initial_wall_ns';13='growth_wall_ns'}
   foreach($index in $metrics.Keys|Sort-Object){$old=[long]$a[$index];$new=[long]$b[$index];$rows+=[pscustomobject][ordered]@{mode='kernel-growth';fixture=$after.fixture;phase='growth';stage='batch1';metric=$metrics[$index];baseline=$old;optimized=$new;delta=($new-$old)}}
  }
 }
 $ordinaryPath=Join-Path (Split-Path $Directory -Parent) '2026-12-06-parser-copy-text-ordinary'
 $ordinary=@(Get-Phase8ParserCopyOrdinaryRows $ordinaryPath)
 foreach($after in $ordinary|Where-Object variant -CEQ candidate){
  $before=@($ordinary|Where-Object {$_.variant-ceq 'baseline'-and $_.fixture-ceq $after.fixture})
  if($before.Count-ne 1){throw 'Parser copy ordinary regression pair differs'}
  foreach($metric in 'process_ns','work_wall_ns','observed_peak_working_set_bytes'){$a=[long]$before[0].$metric;$b=[long]$after.$metric;$rows+=[pscustomobject][ordered]@{mode='ordinary-cpu';fixture=$after.fixture;phase='parse';stage='batch16';metric=$metric;baseline=$a;optimized=$b;delta=($b-$a)}}
 }
 $rejected=@(Get-Phase8ParserCopyTextRejectedObservations $Directory)
 foreach($after in $rejected|Where-Object policy -CEQ optimized){
  $key=$after.cohort-replace '-optimized$','';$before=@($rejected|Where-Object {$_.measurement-ceq $after.measurement-and $_.cohort-ceq ($key+'-baseline')})
  if($before.Count-ne 1){throw 'Parser copy rejected A observation pair differs'}
  foreach($metric in 'median_process_ns','median_wall_ns','median_requests','median_bytes_allocated','observed_peak_working_set_bytes'){$a=[long]$before[0].$metric;$b=[long]$after.$metric;$rows+=[pscustomobject][ordered]@{mode=('rejected-a-'+$after.measurement);fixture=$after.fixture;phase=$after.role;stage=$key;metric=$metric;baseline=$a;optimized=$b;delta=($b-$a)}}
 }
 foreach($kind in 'cpu','allocation'){
  $path=if($kind-ceq 'cpu'){$CpuDirectory}else{$AllocationDirectory};$primary=@(Import-Csv (Join-Path $path roots.csv))
  foreach($after in $primary|Where-Object policy -CEQ optimized){
   $key=$after.cohort-replace '-optimized$','';$before=@($primary|Where-Object {$_.cohort-ceq ($key+'-baseline')})
   if($before.Count-ne 1){throw 'Parser copy paired primary membership differs'}
   foreach($metric in 'process_ns','wall_ns','requests','bytes_allocated','observed_peak_working_set_bytes','projection_capacity','stop_capacity','widget_heap_bytes','display_capacity','reveal_heap_bytes','extension_heap_bytes','reveal_slots','scan_match_slots'){
    $a=[long]$before[0].$metric;$b=[long]$after.$metric
    $rows+=[pscustomobject][ordered]@{mode=('primary-'+$kind);fixture=$after.fixture;phase=$after.role;stage=$key;metric=$metric;baseline=$a;optimized=$b;delta=($b-$a)}
   }
  }
 }
 $rows|Where-Object {[decimal]$_.delta-gt 0}
}
function Get-Phase8ParserCopyTextRejectedObservations {
 param([string]$Directory)
 foreach($outcome in Import-Csv (Join-Path $Directory attempt-a-outcomes.csv)){
  $dir=Join-Path $Directory ('rejected-a-'+$outcome.measurement+'/'+$outcome.cohort)
  $m=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json
  $cpu=@(Import-Csv (Join-Path $dir cpu.csv));$rows=@()
  foreach($line in [IO.File]::ReadAllLines((Join-Path $dir stdout.log))){
   $p=$line-split ',';if($p[0]-cne 'ROW'-or $p[5]-cne 'sample'-or $p[7]-cne 'edit_total'){continue}
   $begin=@($cpu|Where-Object {$_.seq-ceq $p[3]-and $_.point-ceq 'BEGIN'});$end=@($cpu|Where-Object {$_.seq-ceq $p[3]-and $_.point-ceq 'END'})
   if($begin.Count-ne 1-or $end.Count-ne 1){throw 'Parser copy rejected A root occurrence differs'}
   $rows+=@{cpu_ns=100L*([long]$end[0].user_100ns+[long]$end[0].kernel_100ns-[long]$begin[0].user_100ns-[long]$begin[0].kernel_100ns);wall_ns=[long]$p[8];requests=([long]$p[9]+[long]$p[11]);bytes=[long]$p[12]}
  }
  if($rows.Count-ne $m.samples){throw 'Parser copy rejected A sample count differs'}
  $index=[int][Math]::Floor($rows.Count/2)
  $process=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json
  [pscustomobject][ordered]@{measurement=$outcome.measurement;cohort=$outcome.cohort;fixture=$m.fixture;role=$m.role;policy=$m.policy;run_id=$outcome.run_id;validated=$outcome.validated;error=$outcome.error;median_process_ns=@($rows.cpu_ns|Sort-Object)[$index];median_wall_ns=@($rows.wall_ns|Sort-Object)[$index];median_requests=@($rows.requests|Sort-Object)[$index];median_bytes_allocated=@($rows.bytes|Sort-Object)[$index];observed_peak_working_set_bytes=$process.observed_peak_working_set_bytes}
 }
}
function Test-Phase8ParserCopyTextDiagnostics {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$catalog=@(Assert-Phase8ParserCopyTextInventory $root $Repository)
 $sources=@{baseline='b263f6db7b7f84f200f526e9175b8f9a2e5a2ff3';candidate='990c6d87f217169762f51a061abe4400a8ee3942';'primary-b'='9d6726ae70ba6f619bcfa97b3aea5861d73caf7c'}
 $lock='A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'
 $builds=@{}
 foreach($variant in 'baseline','candidate','primary-b'){
  $hostDir=Join-Path $root ('builds/'+$variant)
  foreach($kind in 'cpu','allocation'){
   $m=Get-Content (Join-Path $hostDir ($kind+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
   if($m.source_commit-cne $sources[$variant]-or $m.protocol-ne 5-or $m.measurement-cne $kind-or $m.lock_sha256-cne $lock-or $m.recipe_sha256-cne $m.source_sha256['scripts/build-phase8-edit-costs.ps1']-or (Get-FileHash (Join-Path $hostDir Cargo.lock.snapshot)).Hash-cne $lock){throw 'Parser copy host producer differs'}
   Assert-Phase8ParserStorageSources $m $Repository
   $null=Get-Phase8EditCostArtifact ([IO.File]::ReadAllLines((Join-Path $hostDir ($kind+'-cargo.jsonl')))) $kind -Protocol 5
   $builds[$variant+'/'+$kind]=$m
  }
 }
 # The B producer changes only calibration excitation, never parser/reference work.
 foreach($kind in 'cpu','allocation'){
  $old=$builds['candidate/'+$kind].source_sha256;$new=$builds['primary-b/'+$kind].source_sha256
  if(Compare-Object -CaseSensitive @($old.Keys|Sort-Object) @($new.Keys|Sort-Object)){throw 'Parser copy B source membership differs'}
  $changes=@($old.Keys|Where-Object {$old[$_]-cne $new[$_]})
  if($changes.Count-ne 1-or $changes[0]-cne 'examples/ime-lab/src/edit_costs/driver.rs'){throw 'Parser copy B changed work algorithms'}
 }
 $semantic=[Collections.Generic.List[object]]::new()
 foreach($variant in 'baseline','candidate'){
  $kernelDir=Join-Path $root ('builds/'+$variant+'-kernels')
  foreach($mode in 'cpu','allocation','growth'){
   $m=Get-Content (Join-Path $kernelDir ($mode+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
   if($m.source_commit-cne $sources[$variant]-or $m.mode-cne $mode-or $m.lock_sha256-cne $lock-or $m.features-cne (@(Get-Phase8ParserCopyKernelFeatures $mode)-join ',')-or $m.recipe_path-cne 'scripts/build-phase8-parser-copy-kernels.ps1'-or (Get-FileHash (Join-Path $kernelDir Cargo.lock.snapshot)).Hash-cne $lock){throw 'Parser copy kernel build differs'}
   Assert-Phase8Identity $m.recipe_sha256 (Read-Phase8GitBytes $Repository @('show',($m.source_commit+':'+$m.recipe_path)) 'Parser copy kernel recipe unavailable') 'Parser copy kernel recipe differs'
   Assert-Phase8ParserStorageSources $m $Repository
   $null=Get-Phase8ParserCopyKernelArtifact ([IO.File]::ReadAllLines((Join-Path $kernelDir ($mode+'-cargo.jsonl')))) $mode
   $builds[$variant+'/kernel/'+$mode]=$m
  }
  $buildDir=Join-Path $root ('builds/'+$variant+'-diagnostics')
  foreach($mode in 'normal','detail'){
   $m=Get-Content (Join-Path $buildDir ($mode+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
   if($m.schema-ne 1-or $m.mode-cne $mode-or $m.source_commit-cne $sources[$variant]-or $m.lock_sha256-cne $lock-or $m.recipe_path-cne 'scripts/build-phase8-parser-storage-diagnostics.ps1'-or (Get-FileHash (Join-Path $buildDir Cargo.lock.snapshot)).Hash-cne $lock){throw 'Parser copy standalone build differs'}
   Assert-Phase8Identity $m.recipe_sha256 (Read-Phase8GitBytes $Repository @('show',($m.source_commit+':'+$m.recipe_path)) 'Parser copy standalone recipe unavailable') 'Parser copy standalone recipe differs'
   Assert-Phase8ParserStorageSources $m $Repository
   $null=Get-Phase8ParserStorageArtifact ([IO.File]::ReadAllLines((Join-Path $buildDir ($mode+'-cargo.jsonl')))) $mode
   $dir=Join-Path $root ($variant+'-parse-'+$mode);$capture=Get-Content (Join-Path $dir capture-tools.json) -Raw|ConvertFrom-Json -AsHashtable
   if($capture.mode-cne $mode-or $capture.source_commit-cne $m.source_commit-or $capture.binary_sha256-cne $m.binary_sha256-or $capture.tool_sha256.Count-ne 8){throw 'Parser copy standalone capture differs'}
   foreach($tool in $capture.tool_sha256.Keys){$blob=Read-Phase8GitBytes $Repository @('show',($m.source_commit+':'+$tool)) 'Parser copy captured tool unavailable';Assert-Phase8Identity $capture.tool_sha256[$tool] $blob 'Parser copy captured tool pin differs';Assert-Phase8Identity $capture.tool_sha256[$tool] ([IO.File]::ReadAllBytes((Join-Path $Repository $tool))) 'Parser copy extraction tool changed'}
   $processes=@(Import-Csv (Join-Path $dir processes.csv))
   if($processes.Count-ne 6-or @($processes|Where-Object {$_.status-cne 'completed'-or $_.exit_code-ne '0'-or $_.samples_requested-ne '1'-or $_.warmups-ne '0'-or $_.layout-cne 'False'}).Count){throw 'Parser copy standalone process guard differs'}
   foreach($p in $processes){$semantic.Add([pscustomobject]@{variant=$variant;mode=$mode;fixture=$p.fixture;rows=@(Import-Csv (Join-Path $dir ($p.fixture+'.csv')))})}
   if($mode-ceq 'detail'){
    Invoke-Phase8DiagnosticScratch $Repository (Join-Path $Repository target/phase8-audit-scratch/parser-copy) { param($scratch)
    $inputs=@('processes.csv')+@($processes|ForEach-Object {$_.fixture+'.csv';$_.fixture+'.stages.log'})
    foreach($file in $inputs){Copy-Item -LiteralPath (Join-Path $dir $file) -Destination $scratch}
    foreach($tool in 'allocations','init-allocations','ownership','builder','storage'){& (Join-Path $Repository ('scripts/extract-phase8-'+$tool+'.ps1')) -Directory $scratch|Out-Null}
    foreach($file in Get-ChildItem -LiteralPath $scratch -File|Where-Object {$_.Name-cnotin $inputs-and $_.Name-cne '.phase8-diagnostic-scratch'}){
     $original=Join-Path $dir $file.Name
     if((Get-Content $file.FullName -TotalCount 1)-cne (Get-Content $original -TotalCount 1)){throw 'Parser copy derived counter header differs'}
     $a=@(Import-Csv $file.FullName|ForEach-Object {$_|ConvertTo-Json -Compress});$b=@(Import-Csv $original|ForEach-Object {$_|ConvertTo-Json -Compress})
     if($a.Count-ne $b.Count-or ($a.Count-and (Compare-Object -CaseSensitive $a $b))){throw 'Parser copy derived counter multiset differs'}
    }
    $shape=@(Import-Csv (Join-Path $scratch init-shape.csv));$init=@(Import-Csv (Join-Path $scratch init-allocations.csv))
    if($shape.Count-ne 12){throw 'Parser copy constructor frame membership differs'}
    foreach($s in $shape){$tree=@($init|Where-Object {$_.fixture-ceq $s.fixture-and $_.phase-ceq $s.phase-and $_.stage-ceq 'tree_nodes'});if($s.node_bytes-ne '48'-or [long]$s.node_capacity-ne (Get-Phase8ParserStorageCapacity ([long]$s.nodes) candidate)-or $tree.Count-ne 1-or [long]$tree[0].bytes_allocated-ne [long]$s.node_capacity*48){throw 'Parser copy constructor capacity/request model differs'}}
    }
   }
  }
 }
 Assert-Phase8ParserStorageSemantics $semantic
 $kernels=@(Get-Phase8ParserCopyTextKernels $root)
 if($kernels.Count-ne 48){throw 'Parser copy kernel occurrence count differs'}
 $digests=@{}
 foreach($r in $kernels){
  $dir=Join-Path $root $r.directory;$m=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable;$build=$builds[$r.variant+'/kernel/'+$r.mode]
  if(-not $m.formal-or $m.source_commit-cne $build.source_commit-or $m.binary_sha256-cne $build.binary_sha256-or $m.tool_sha256.Count-ne 2){throw 'Parser copy kernel captured producer differs'}
  foreach($tool in $m.tool_sha256.Keys){Assert-Phase8Identity $m.tool_sha256[$tool] (Read-Phase8GitBytes $Repository @('show',($m.source_commit+':'+$tool)) 'Parser copy kernel tool unavailable') 'Parser copy kernel tool pin differs'}
  if($digests.ContainsKey($r.fixture)-and $digests[$r.fixture]-cne $r.syntax_digest){throw 'Parser copy kernel semantic proof differs'};$digests[$r.fixture]=$r.syntax_digest
  if($r.route-ceq 'growth'){
   $g=$r.growth-split '\|';$model=Get-Phase8ParserCopyGrowthModel ([long]$g[6]) -Pr39:($r.policy-ceq 'pr39')
   if([long]$g[5]-ne $model.capacity-or [long]$g[7]-ne $model.calls-or [long]$g[9]-ne $model.live_nodes-or [long]$g[11]-ne $model.requested_capacity_bytes){throw 'Parser copy independent growth model differs'}
  }elseif($r.iterations-ne $(if($r.route-ceq 'parse'){16}else{32})-or $r.warmups-ne 1){throw 'Parser copy fixed batch schedule differs'}
 }
 # A is retained but never supplies accepted-pair authority. Exactly one fixed
 # calibration rejection is required; no validation threshold is relaxed.
 $rejected=0
 foreach($r in $catalog|Where-Object kind -CEQ rejected-primary){
  $dir=Join-Path $root $r.directory;$m=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable
  if($m.source_commit-cne $sources.candidate-or $m.binary_sha256-cne $builds['candidate/'+$r.mode].binary_sha256){throw 'Parser copy rejected A producer differs'}
  try{$null=Read-Phase8EditCostRecords ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) @(Import-Csv (Join-Path $dir cpu.csv)) $m (Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable) -Protocol 5;if($r.validated-cne 'True'){throw 'Parser copy rejected A expected invalid transcript became valid'}}
  catch{if($r.directory-cne 'rejected-a-allocation/control-10kb-optimized'-or $_.Exception.Message-cne 'Edit-cost CPU calibration differs'){throw};$rejected++}
 }
 if($rejected-ne 1){throw 'Parser copy rejected A failure inventory differs'}
 foreach($kind in 'cpu','allocation'){
  $dir=Join-Path $root ('baseline-probe-'+$kind);$m=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable
  if(-not $m.formal-or $m.source_commit-cne $sources.baseline-or $m.binary_sha256-cne $builds['baseline/'+$kind].binary_sha256){throw 'Parser copy original host probe producer differs'}
  $null=Read-Phase8EditCostRecords ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) @(Import-Csv (Join-Path $dir cpu.csv)) $m (Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable) -Protocol 5
 }
 $native=Get-Content (Join-Path $root builds/native/environment.json) -Raw|ConvertFrom-Json -AsHashtable
 if($native.source_commit-cne $sources.candidate-or $native.features-cne 'native-host-profiling'){throw 'Parser copy native producer differs'}
 Assert-Phase8ParserStorageSources $native $Repository -Native
 foreach($r in $catalog|Where-Object kind -CEQ native){
  $dir=Join-Path $root $r.directory;$v=Get-Content (Join-Path $dir verification.json) -Raw|ConvertFrom-Json;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json
  if($v.protocol-ne 6-or -not $v.formal-or $v.mapping_proofs-ne 3-or $v.samples-ne 1-or $v.warmups-ne 0-or $p.status-cne 'completed'-or $p.exit_code-ne 0-or (Get-FileHash (Join-Path $dir build-manifest.json)).Hash-cne (Get-FileHash (Join-Path $root builds/native/environment.json)).Hash){throw 'Parser copy native mapping/build proof differs'}
 }
 $null=Get-Phase8ParserCopyTextOwnedFields $root
 'Parser copy diagnostics:102 retained attempts /773 pinned files; original counters, modes, sources, growth and rejected A verified'
}

function Assert-Phase8ParserCopyTextPrimaryIdentity {
 param([string]$CpuDirectory,[string]$AllocationDirectory,[string]$DiagnosticDirectory)
 $frozen=Join-Path $DiagnosticDirectory builds/primary-b
 $rawPins=@{cpu='3500F8102EEC020235B0DA24EC139422C079F9195918DD6F43DB2EC81B7D2136';allocation='5417F6A4A95127389A4B9D13F62C4F04A9481AB3E466DD33341138577C50DB72'}
 foreach($kind in 'cpu','allocation'){
  $side=if($kind-ceq 'cpu'){$CpuDirectory}else{$AllocationDirectory}
  if((Get-FileHash -LiteralPath (Join-Path $side raw.manifest.json)).Hash-cne $rawPins[$kind]){throw 'Parser copy canonical raw manifest differs'}
 }
 foreach($side in @($CpuDirectory,$AllocationDirectory)){
  foreach($file in @('environment.json','Cargo.lock.snapshot','cpu-build.json','cpu-cargo.jsonl','cpu-build.log','allocation-build.json','allocation-cargo.jsonl','allocation-build.log')){
   if((Get-FileHash -LiteralPath (Join-Path $side $file)).Hash-cne (Get-FileHash -LiteralPath (Join-Path $frozen $file)).Hash){throw 'Parser copy canonical frozen candidate identity differs'}
  }
 }
 $log=[IO.File]::ReadAllLines((Join-Path $DiagnosticDirectory primary-b-capture.log))
 $schedule=@(Get-Phase8EditCostSchedule)
 if($log.Count-ne 49-or $log[-1]-cne 'Completed full24process parser copy text schedules'){throw 'Parser copy canonical capture log membership differs'}
 $index=0
 foreach($kind in 'cpu','allocation'){
  $side=if($kind-ceq 'cpu'){$CpuDirectory}else{$AllocationDirectory}
  foreach($entry in $schedule){
   $completed=[regex]::Match($log[$index*2],'^Completed edit-cost process: ([a-f0-9]{32}) / ([0-9]+) scopes \(formal=True\)$')
   $captured=$log[$index*2+1];$dir=Join-Path $side $entry.cohort
   $capture=Get-Content -LiteralPath (Join-Path $dir capture.json) -Raw|ConvertFrom-Json
   $scopes=@([IO.File]::ReadAllLines((Join-Path $dir stdout.log))|Where-Object {$_.StartsWith('ROW,',[StringComparison]::Ordinal)}).Count
   if(-not $completed.Success-or $captured-cne ('Captured '+$kind+'/'+$entry.cohort)-or $capture.run_id-cne $completed.Groups[1].Value-or $scopes-ne [int]$completed.Groups[2].Value){throw 'Parser copy canonical ordered capture/run identity differs'}
   $index++
  }
 }
}
