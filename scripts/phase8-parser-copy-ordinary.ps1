#Requires -Version 7.3
function Assert-Phase8ParserCopyOrdinaryBuild {
 param($Build,[string]$Repository)
 if($Build.schema-ne 1-or $Build.kernel_kind-cne 'ordinary-parse'-or $Build.mode-cne 'cpu'-or $Build.features-cne ''-or $Build.source_commit-cnotin @('b263f6db7b7f84f200f526e9175b8f9a2e5a2ff3','990c6d87f217169762f51a061abe4400a8ee3942')-or $Build.harness_commit-cnotmatch '^[a-f0-9]{40}$'-or $Build.recipe_path-cne 'scripts/build-phase8-parser-copy-ordinary.ps1'-or $Build.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Parser copy ordinary build identity differs'}
 Assert-Phase8ParserStorageSources $Build $Repository
 $files=@('crates/mdedit-markdown/examples/parser_cpu_profile.rs','scripts/build-phase8-parser-copy-ordinary.ps1','scripts/phase8-parser-copy-ordinary.ps1','scripts/phase8-parser-copy-kernels.ps1','scripts/profile-phase8-parser-copy-kernels.ps1')
 if(Compare-Object -CaseSensitive @($Build.harness_sha256.Keys|Sort-Object) @($files|Sort-Object)){throw 'Parser copy ordinary harness membership differs'}
 foreach($file in $files){$data=Read-Phase8GitBytes $Repository @('show',($Build.harness_commit+':'+$file)) 'Parser copy ordinary harness unavailable';$sha=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data));if($sha-cne $Build.harness_sha256[$file]){throw 'Parser copy ordinary harness source differs'}}
 if($Build.recipe_sha256-cne $Build.harness_sha256[$Build.recipe_path]){throw 'Parser copy ordinary recipe differs'}
}

function Get-Phase8ParserCopyOrdinaryRows {
 param([string]$Directory)
 foreach($variant in 'baseline','candidate'){foreach($fixture in 'mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense'){
  $dir=Join-Path $Directory ($variant+'-'+$fixture);$m=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable
  $r=Read-Phase8ParserCopyKernel ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) $m @(Import-Csv (Join-Path $dir cpu.csv)) (Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable)
  [pscustomobject][ordered]@{variant=$variant;fixture=$fixture;mode='ordinary-cpu';iterations=$r.iterations;warmups=$r.warmups;proof_scope='syntax-snapshot-debug';process_ns=$r.process_ns;work_wall_ns=$r.work_wall_ns;observed_peak_working_set_bytes=$r.observed_peak_working_set_bytes;syntax_digest=$r.syntax_digest;product_commit=$m.source_commit;harness_commit=$m.harness_commit;run_id=$m.run_id}
 }}
}
function Test-Phase8ParserCopyOrdinaryArchive {
 param([string]$Directory,[string]$Repository,[string]$OriginalDiagnostics)
 $root=[IO.Path]::GetFullPath($Directory);$boundary=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 if(-not $root.StartsWith($boundary+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Parser copy ordinary archive outside repository'}
 $matched=$false;for($a=Get-Item -LiteralPath $root -Force;$null-ne $a;$a=$a.Parent){if($a.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Parser copy ordinary linked ancestor'};if($a.FullName-ceq $boundary){$matched=$true;break}}
 if(-not $matched){throw 'Parser copy ordinary ancestor differs'}
 $all=@(Get-ChildItem -LiteralPath $root -Recurse -Force);if(@($all|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Parser copy ordinary linked child'}
 $policy=Join-Path $PSScriptRoot phase8-parser-copy-ordinary-inventory.json
 if('85FE4A14895F27C33F6D825C529EDC3DD01F135EE9B0F7F53365DA23026365B8'-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes($policy)))){throw 'Parser copy ordinary fixed policy differs'}
 $expected=Get-Content $policy -Raw|ConvertFrom-Json -AsHashtable;$manifest=Get-Content (Join-Path $root raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 $files=@($all|Where-Object {-not $_.PSIsContainer}|ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')}|Where-Object {$_-cnotin @('raw.manifest.json','README.md')})
 if($manifest.schema-ne 1-or $expected.files.Count-ne 107-or $expected.attempts.Count-ne 12-or (Compare-Object -CaseSensitive @($files|Sort-Object) @($expected.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($manifest.files.Keys|Sort-Object) @($expected.files.Keys|Sort-Object))-or ($manifest.attempts|ConvertTo-Json -Depth 6)-cne ($expected.attempts|ConvertTo-Json -Depth 6)){throw 'Parser copy ordinary fixed membership differs'}
 foreach($file in $expected.files.Keys){if($manifest.files[$file]-cne $expected.files[$file]-or (Get-FileHash (Join-Path $root $file)).Hash-cne $expected.files[$file]){throw 'Parser copy ordinary raw pin differs'}}
 $catalog=@(Import-Csv (Join-Path $root catalog.csv));if($catalog.Count-ne 12-or @($catalog.directory|Select-Object -Unique).Count-ne 12){throw 'Parser copy ordinary attempt membership differs'}
 foreach($attempt in $expected.attempts){$r=@($catalog|Where-Object directory -CEQ $attempt.directory);foreach($field in 'source_commit','harness_commit','run_id','status','exit_code'){if($r.Count-ne 1-or [string]$r[0].$field-cne [string]$attempt.$field){throw 'Parser copy ordinary attempt identity differs'}}}
 $log=[IO.File]::ReadAllLines((Join-Path $root capture.log));if($log.Count-ne 13-or $log[-1]-cne 'Completed ordinary12 parser CPU processes'){throw 'Parser copy ordinary capture log differs'}
 $index=0;$previous=0L;$digests=@{};$ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($variant in 'baseline','candidate'){
  $buildDir=Join-Path $root ('builds/'+$variant);$build=Get-Content (Join-Path $buildDir cpu-build.json) -Raw|ConvertFrom-Json -AsHashtable
  Assert-Phase8ParserCopyOrdinaryBuild $build $Repository
  if($build.harness_commit-cne 'c08d9609b60dbd336ad2d65b2d50b84ff84a8383'-or $build.source_commit-cne $(if($variant-ceq 'baseline'){'b263f6db7b7f84f200f526e9175b8f9a2e5a2ff3'}else{'990c6d87f217169762f51a061abe4400a8ee3942'})-or (Get-FileHash (Join-Path $buildDir Cargo.lock.snapshot)).Hash-cne $build.lock_sha256){throw 'Parser copy ordinary canonical producer differs'}
  $null=Get-Phase8ParserCopyOrdinaryArtifact ([IO.File]::ReadAllLines((Join-Path $buildDir cpu-cargo.jsonl)))
  foreach($fixture in 'mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense'){
   $dir=Join-Path $root ($variant+'-'+$fixture);$m=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
   $policyName=if($variant-ceq 'baseline'){'baseline'}else{'optimized'}
   if($m.kernel_kind-cne 'ordinary-parse'-or $m.mode-cne 'cpu'-or $m.route-cne 'parse'-or $m.fixture-cne $fixture-or $m.policy-cne $policyName-or $m.iterations-ne 16-or $m.source_commit-cne $build.source_commit-or $m.harness_commit-cne $build.harness_commit-or $m.binary_sha256-cne $build.binary_sha256-or $m.build_manifest_sha256-cne (Get-FileHash (Join-Path $buildDir cpu-build.json)).Hash-or $m.tool_sha256.Count-ne 2-or -not $ids.Add($m.run_id)-or [long]$p.process_creation_100ns-lt $previous){throw 'Parser copy ordinary captured producer/lifetime differs'}
   foreach($tool in $m.tool_sha256.Keys){Assert-Phase8Identity $m.tool_sha256[$tool] (Read-Phase8GitBytes $Repository @('show',($build.harness_commit+':'+$tool)) 'Parser copy ordinary observer unavailable') 'Parser copy ordinary observer pin differs'}
   $r=Read-Phase8ParserCopyKernel ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) $m @(Import-Csv (Join-Path $dir cpu.csv)) $p
   $oldProof=([IO.File]::ReadAllLines((Join-Path $OriginalDiagnostics ('baseline-kernel-cpu-'+$fixture+'-parse/stdout.log'))))[-2]-split ','
   if($oldProof[3]-cne (Get-Phase8ParserCopyFixture $fixture)[1]-or ($digests.ContainsKey($fixture)-and $digests[$fixture]-cne $r.syntax_digest)-or $r.requests-ne 0-or $r.bytes_allocated-ne 0-or $log[$index]-cne ('Captured parser copy cpu/'+$fixture+'/parse/'+$policyName+'/'+$m.run_id)-or (Get-Item (Join-Path $dir stderr.log)).Length-ne 0){throw 'Parser copy ordinary semantic/ordered run differs'}
   $digests[$fixture]=$r.syntax_digest;$previous=[long]$p.process_exit_100ns;$index++
  }
 }
 'Parser copy ordinary audit:12 counter-free parse processes /107 pinned files verified'
}
