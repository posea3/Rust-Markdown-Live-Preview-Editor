#Requires -Version 7.3
param([string]$Evidence,[switch]$InputOnly,[switch]$ReviewOnly)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo 'scripts/phase8-native-refresh-reuse-evidence.ps1')
$fixtureHelper=Join-Path $PSScriptRoot 'support/native-refresh-reuse-fixture.ps1'
if(Test-Path -LiteralPath $fixtureHelper){. $fixtureHelper}
$root=Join-Path $repo ('target/phase-08-refresh-reuse/audit-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $root -Force|Out-Null
$source=if($Evidence){[IO.Path]::GetFullPath($Evidence)}else{Join-Path $root 'synthetic'}
if(-not $Evidence){New-Phase8RefreshReuseFixture -Directory $source -Repository $repo}
function Copy-Evidence($name){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null;Copy-Item -Path (Join-Path $source '*') -Destination $dir -Force -Recurse
 $marker=Join-Path $source '.native-refresh-reuse-archive'
 if(Test-Path -LiteralPath $marker -PathType Leaf){Copy-Item -LiteralPath $marker -Destination (Join-Path $dir '.native-refresh-reuse-archive') -Force}
 return $dir
}
function Repin($dir){
 $path=Join-Path $dir 'raw-captures.csv';$raw=@(Import-Csv $path);foreach($r in $raw){$r.sha256=(Get-FileHash (Join-Path $dir ($r.cohort+'/'+$r.file))).Hash};$raw|Export-Csv $path -NoTypeInformation
 $path=Join-Path $dir 'validation.json';$v=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$v.raw_manifest_sha256=(Get-FileHash (Join-Path $dir 'raw-captures.csv')).Hash;$v|ConvertTo-Json -Depth 12|Set-Content $path
}
function Audit($dir){& (Join-Path $repo 'docs/performance/2026-12-03-refresh-reuse/audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null}
# Positive fixture is complete before invoking the real archive command.
$dir=Copy-Evidence initial
Audit $dir
$v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($v.cohorts-ne 12-or $v.accepted_cohorts-ne 12-or $v.accepted_samples-ne 20-or $v.accepted_warmups-ne 4-or $v.mapping_proofs-ne 60-or -not $v.optimization_accepted-or -not $v.paired_reuse_path_passed){throw 'Refresh archive/gate membership differs'}
if(-not $Evidence-and $v.ui_cpu_reduction_percent-ne 50){throw 'Refresh synthetic literal gate differs'}
$cases=1
$reviewFailures=0
function Check-Review($name,$action){try{& $action;$script:cases++;Write-Output "PASS review-$name"}catch{$script:reviewFailures++;Write-Output "FAIL review-${name}: $($_.Exception.Message)"}}
function Expect-Rejection($dir,$pattern){$message=$null;try{Audit $dir}catch{$message=$_.Exception.Message};if(-not $message-or $message-notlike $pattern){throw "Expected rejection $pattern, got $message"}}
function Expect-Extract-Rejection($dir,$pattern){
 $message=$null;try{& (Join-Path $repo scripts/extract-phase8-native.ps1) -Directory $dir|Out-Null}catch{$message=$_.Exception.Message}
 if(-not $message-or $message-notlike $pattern-or (Test-Path (Join-Path $dir verification.json))){throw "Expected extract rejection $pattern, got $message"}
}
if($InputOnly){return}
foreach($case in @('stale-tool-input','missing-marker-input')){Check-Review $case {
 $dir=Copy-Evidence $case
 if($case-ceq 'stale-tool-input'){$path=Join-Path $dir validation.json;$v=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$v.tool_sha256['scripts/extract-phase8-native.ps1']='0'*64;$v|ConvertTo-Json -Depth 12|Set-Content $path}else{
  $marker=Join-Path $dir '.native-refresh-reuse-archive'
  # Dotfiles are hidden on Unix. Make this owned fixture hidden on Windows too.
  if($IsWindows){[IO.File]::SetAttributes($marker,[IO.FileAttributes]::Hidden)}
  Remove-Item -LiteralPath $marker -Force
 }
 # Expected child failures must not leak into an invoking CI shell's exit code.
 $previousExitCode=$global:LASTEXITCODE
 try{
  & (Get-Command pwsh).Source -NoProfile -File $PSCommandPath -Evidence $dir -InputOnly *> (Join-Path $root ($case+'.log'))
  $inputExitCode=$global:LASTEXITCODE
 }finally{$global:LASTEXITCODE=$previousExitCode}
 if($inputExitCode-eq 0){throw 'Archive input was silently repaired before positive audit'}
}}
foreach($case in @('late-thread','observer-span','missing-successful-map-work','stripped-downgrade-field','stripped-downgrade-producer')){Check-Review $case {
 $dir=Copy-Evidence $case;$cohort=Join-Path $dir $(if($case-ceq 'missing-successful-map-work'){'native-0-stages-optimized'}else{'native-0-total-optimized'})
 switch($case){
  late-thread{$path=Join-Path $cohort metadata.json;$m=Get-Content $path -Raw|ConvertFrom-Json;$p=Get-Content (Join-Path $cohort process.json) -Raw|ConvertFrom-Json;$m.thread_creation_100ns=[string]([long]$p.process_exit_100ns+1);$m|ConvertTo-Json|Set-Content $path}
  observer-span{$path=Join-Path $cohort native.csv;$r=@(Import-Csv $path);$m=Get-Content (Join-Path $cohort metadata.json) -Raw|ConvertFrom-Json;$r[-1].observer_tick=[string]([long]$r[-1].observer_tick+[long]$m.stopwatch_frequency*100000);$r|Export-Csv $path -NoTypeInformation}
  missing-successful-map-work{$path=Join-Path $cohort preparation.csv;$r=@(Import-Csv $path);foreach($row in $r){if($row.kind-ceq 'sample'-and $row.stage-cin @('map_endpoint','map_reservation','map_composition')){$row.calls='0';$row.units='0';$row.wall_ns='0'}};$r|Export-Csv $path -NoTypeInformation}
  default{
   foreach($file in @('capture.json','metadata.json')){$path=Join-Path $cohort $file;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$m.schema=4;if($case-ceq 'stripped-downgrade-producer'){$m.Remove('refresh_reuse')};$m|ConvertTo-Json|Set-Content $path}
   $path=Join-Path $cohort preparation.csv;Import-Csv $path|Where-Object {$_.record-ceq 'mapping'-or $_.stage-cin @('anchor_map','anchor_cursor','anchor_runs','map_check','map_endpoint','map_reservation','map_composition','reservation_source','overlay_lookup')}|Export-Csv (Join-Path $cohort stripped.csv) -NoTypeInformation;Move-Item -LiteralPath (Join-Path $cohort stripped.csv) -Destination $path -Force
  }
 }
 $pattern=switch($case){late-thread{'*lifetime*'} observer-span{'*observer*span*'} missing-successful-map-work{'*map*call*'} default{'*protocol*'}}
 Expect-Extract-Rejection $cohort $pattern
 if($case-notlike 'stripped-*'){Repin $dir;Expect-Rejection $dir $pattern}
}}
if($ReviewOnly){if($reviewFailures){throw "$reviewFailures final-review regressions failed"};Write-Output "PASS: $cases focused final-review cases ($root)";return}
foreach($case in @('missing','order','source','tool','mapping','peer-mapping','unit','stage','strategy','manifest','replay','missing-reset','stale','refresh-policy','refresh-work','refresh-child-wall')){
 $dir=Copy-Evidence $case
 switch($case){
  missing{$path=Join-Path $dir 'cohorts.csv';$r=@(Import-Csv $path);$r[1..($r.Count-1)]|Export-Csv $path -NoTypeInformation}
  order{$path=Join-Path $dir 'cohorts.csv';$r=@(Import-Csv $path);$swap=$r[0];$r[0]=$r[1];$r[1]=$swap;$r|Export-Csv $path -NoTypeInformation}
  source{$path=Join-Path $dir 'environment.json';$e=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$e.source_sha256['examples/ime-lab/src/main.rs']='0'*64;$e|ConvertTo-Json -Depth 12|Set-Content $path;$hash=(Get-FileHash $path).Hash;$path=Join-Path $dir 'validation.json';$v=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$v.environment_sha256=$hash;$v|ConvertTo-Json -Depth 12|Set-Content $path}
  tool{$path=Join-Path $dir 'validation.json';$e=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$e.tool_sha256['scripts/extract-phase8-native.ps1']='0'*64;$e|ConvertTo-Json -Depth 12|Set-Content $path}
  mapping{$path=Join-Path $dir 'native-0-stages-optimized/preparation.csv';$r=@(Import-Csv $path);$r[-1].reference_digest='999';$r|Export-Csv $path -NoTypeInformation;Repin $dir}
  peer-mapping{$path=Join-Path $dir 'native-0-stages-optimized/preparation.csv';$r=@(Import-Csv $path);$r[-1].digest='999';$r[-1].reference_digest='999';$r|Export-Csv $path -NoTypeInformation;Repin $dir}
  unit{$path=Join-Path $dir 'native-0-stages-optimized/preparation.csv';$r=@(Import-Csv $path);$r[1].units=[string]([long]$r[1].calls*65);$r|Export-Csv $path -NoTypeInformation;Repin $dir}
  stage{$path=Join-Path $dir 'native-0-stages-optimized/native.csv';$r=@(Import-Csv $path);foreach($row in $r){if($row.stage-ceq 'table_specs'){$row.stage='table_buffers'}elseif($row.stage-ceq 'table_buffers'){$row.stage='table_specs'}};$r|Export-Csv $path -NoTypeInformation;Repin $dir}
  strategy{$path=Join-Path $dir 'native-0-total-optimized/capture.json';$c=Get-Content $path -Raw|ConvertFrom-Json;$c.preparation='legacy';$c|ConvertTo-Json|Set-Content $path;Repin $dir}
  manifest{[IO.File]::AppendAllText((Join-Path $dir 'native-0-total-optimized/build-manifest.json'),' ');Repin $dir}
  replay{foreach($file in (Get-Phase8RefreshReuseRawFiles)){Copy-Item -LiteralPath (Join-Path $dir ('native-0-total-baseline/'+$file)) -Destination (Join-Path $dir ('native-1-total-baseline/'+$file)) -Force};Repin $dir}
  missing-reset{$path=Join-Path $dir 'native-0-stages-optimized/preparation.csv';$r=@(Import-Csv $path);$r[0..($r.Count-2)]|Export-Csv $path -NoTypeInformation;Repin $dir}
  stale{Audit $dir;[IO.File]::WriteAllText((Join-Path $dir 'native-0-total-baseline/native.csv'),'torn')}
  refresh-policy{$path=Join-Path $dir 'native-0-total-baseline/capture.json';$c=Get-Content $path -Raw|ConvertFrom-Json;$c.refresh_reuse='optimized';$c|ConvertTo-Json|Set-Content $path;Repin $dir}
  refresh-work{$path=Join-Path $dir 'native-0-stages-optimized/preparation.csv';$r=@(Import-Csv $path);foreach($row in $r){if($row.kind-ceq 'sample'-and $row.stage-ceq 'reservation_reuse'){$row.calls='0';$row.wall_ns='0'}};$r|Export-Csv $path -NoTypeInformation;Repin $dir}
  refresh-child-wall{$path=Join-Path $dir 'native-0-stages-optimized/preparation.csv';$r=@(Import-Csv $path);foreach($row in $r){if($row.kind-ceq 'sample'-and $row.stage-cin @('refresh_build','reservation_reuse')){$row.wall_ns='1'}};$r|Export-Csv $path -NoTypeInformation;Repin $dir}
 }
 $failure=$null;try{Audit $dir}catch{$failure=$_.Exception.Message}
 if(-not $failure){throw "Preparation archive corruption accepted: $case"}
 foreach($name in @('verification.json','comparison.csv','pairs.csv','process-observations.csv','scope-gaps.csv','preparation-comparison.csv','refresh-pairs.csv','refresh-breakdown.csv')){if(Test-Path (Join-Path $dir $name)){throw "Preparation stale aggregate survives: $case/$name"}}
 foreach($s in (Get-Phase8RefreshReuseSchedule)){foreach($name in @('verification.json','intervals.csv','summary.csv','preparation-summary.csv')){if(Test-Path (Join-Path $dir ($s.cohort+'/'+$name))){throw "Preparation stale per-run success survives: $case/$($s.cohort)/$name"}}}
 $cases++;Write-Output "PASS $case"
}
$dir=Copy-Evidence derived;Audit $dir;$expected=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
foreach($name in @('verification.json','comparison.csv','pairs.csv','preparation-comparison.csv','refresh-pairs.csv','refresh-breakdown.csv','native-0-stages-optimized/preparation-summary.csv')){[IO.File]::WriteAllText((Join-Path $dir $name),'forged success')};Audit $dir
$actual=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($actual.ui_cpu_reduction_percent-ne $expected.ui_cpu_reduction_percent-or -not $actual.optimization_accepted){throw 'Preparation derived gate was trusted instead of recomputed'};$cases++
$dir=Copy-Evidence censored;$path=Join-Path $dir 'native-1-total-baseline/process.json';$p=Get-Content $path -Raw|ConvertFrom-Json;$p.status='timeout';$p.exit_code=1;$p.done=$false;$p.elapsed_ms=90000;$p.error='Native deadline';$m=Get-Content (Join-Path $dir 'native-1-total-baseline/metadata.json') -Raw|ConvertFrom-Json;$p.process_exit_100ns=[string]([long]$m.process_creation_100ns+900000000);$p|ConvertTo-Json|Set-Content $path
$path=Join-Path $dir 'cohorts.csv';$r=@(Import-Csv $path);$r[-1].status='timeout';$r[-1].accepted='False';$r[-1].reason='Native deadline';$r|Export-Csv $path -NoTypeInformation;Repin $dir;Audit $dir
$v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($v.censored_cohorts-ne 1-or $v.accepted_cohorts-ne 11-or $v.optimization_accepted-or (Test-Path (Join-Path $dir 'native-1-total-baseline/verification.json'))){throw 'Preparation censored process promoted to optimization evidence'};$cases++
Check-Review wrong-root {
 $dir=Join-Path $root wrong-root;$other=Join-Path $dir my-other-results;New-Item -ItemType Directory $other -Force|Out-Null;$sentinel=Join-Path $other summary.csv;[IO.File]::WriteAllText($sentinel,'original data')
 try{Audit $dir}catch{}
 if(-not(Test-Path $sentinel)-or [IO.File]::ReadAllText($sentinel)-cne 'original data'){throw 'Unrelated original data deleted'}
}
Check-Review extra-directory {
 $dir=Copy-Evidence extra-directory;$other=Join-Path $dir my-other-results;New-Item -ItemType Directory $other|Out-Null;$sentinel=Join-Path $other summary.csv;[IO.File]::WriteAllText($sentinel,'original data')
 try{Audit $dir}catch{}
 if(-not(Test-Path $sentinel)-or [IO.File]::ReadAllText($sentinel)-cne 'original data'){throw 'Extra sibling data deleted'}
}
Check-Review protocol4-ownership {
 $dir=Join-Path $root protocol4-ownership;New-Item -ItemType Directory $dir|Out-Null;[IO.File]::WriteAllText((Join-Path $dir '.native-anchor-layout-archive'),'mdedit-native-anchor-layout-v1');$sentinel=Join-Path $dir verification.json;[IO.File]::WriteAllText($sentinel,'original protocol4 result')
 Expect-Rejection $dir '*ownership*';if([IO.File]::ReadAllText($sentinel)-cne 'original protocol4 result'){throw 'Old protocol archive modified'}
}
foreach($point in @('frame','before')){Check-Review "peer-$point" {
 $dir=Copy-Evidence "peer-$point";$cohort=Join-Path $dir native-0-total-optimized;$path=Join-Path $cohort contexts.csv;$rows=@(Import-Csv $path);foreach($r in $rows){if($r.kind-ceq 'sample'-and $r.point-ceq $point){$r.reservations_digest='123'}};$rows|Export-Csv $path -NoTypeInformation
 if($point-ceq 'frame'){
  $path=Join-Path $cohort frames.csv;$rows=@(Import-Csv $path);foreach($r in $rows){if($r.kind-ceq 'sample'-and $r.record-ceq 'frame'){$r.display_digest='789';$r.reference_digest='789'}};$rows|Export-Csv $path -NoTypeInformation
  $path=Join-Path $cohort preparation.csv;$rows=@(Import-Csv $path);foreach($r in $rows){if($r.kind-ceq 'sample'-and $r.point-ceq 'frame'-and $r.record-ceq 'mapping'){$r.digest='789';$r.reference_digest='789'}};$rows|Export-Csv $path -NoTypeInformation
 }
 Repin $dir;Expect-Rejection $dir '*peer*'
}}
Check-Review fractional-overlap {
 $dir=Copy-Evidence fractional-overlap;$first=Join-Path $dir control-10kb-baseline;$m=Get-Content (Join-Path $first metadata.json) -Raw|ConvertFrom-Json;$p=Get-Content (Join-Path $first process.json) -Raw|ConvertFrom-Json
 $next=[DateTimeOffset]::FromFileTime([long]$m.process_creation_100ns).AddMilliseconds([double]$p.elapsed_ms-850)
 $second=Join-Path $dir control-10kb-optimized;$path=Join-Path $second capture.json;$c=Get-Content $path -Raw|ConvertFrom-Json;$c.started_utc=$next.ToString('o');$c|ConvertTo-Json|Set-Content $path
 $path=Join-Path $second metadata.json;$m=Get-Content $path -Raw|ConvertFrom-Json;$m.process_creation_100ns=[string]$next.AddMilliseconds(10).ToFileTime();$m.thread_creation_100ns=[string]$next.AddMilliseconds(20).ToFileTime();$m|ConvertTo-Json|Set-Content $path;Repin $dir;Expect-Rejection $dir '*overlap*'
}
Check-Review back-to-back {
 $dir=Copy-Evidence back-to-back;$json=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText((Join-Path $dir 'control-10kb-baseline/capture.json')))
 try{$last=[DateTimeOffset]::Parse($json.RootElement.GetProperty('started_utc').GetString())}finally{$json.Dispose()}
 foreach($s in (Get-Phase8RefreshReuseSchedule)){
  $cohort=Join-Path $dir $s.cohort;$path=Join-Path $cohort capture.json;$c=Get-Content $path -Raw|ConvertFrom-Json;$c.started_utc=$last.ToString('o');$c|ConvertTo-Json|Set-Content $path
  $path=Join-Path $cohort metadata.json;$m=Get-Content $path -Raw|ConvertFrom-Json;$p=Get-Content (Join-Path $cohort process.json) -Raw|ConvertFrom-Json;$span=[long]$p.process_exit_100ns-[long]$m.process_creation_100ns;$m.process_creation_100ns=[string]$last.AddMilliseconds(10).ToFileTime();$m.thread_creation_100ns=[string]$last.AddMilliseconds(20).ToFileTime();$m|ConvertTo-Json|Set-Content $path
  $p.process_exit_100ns=[string]([long]$m.process_creation_100ns+$span);$p|ConvertTo-Json|Set-Content (Join-Path $cohort process.json);$last=[DateTimeOffset]::FromFileTime([long]$p.process_exit_100ns).AddMilliseconds(1)
 };Repin $dir;Audit $dir
}
Check-Review exit-overlap {
 $dir=Copy-Evidence exit-overlap;$next=Get-Content (Join-Path $dir 'control-10kb-optimized/capture.json') -Raw|ConvertFrom-Json;$json=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText((Join-Path $dir 'control-10kb-optimized/capture.json')))
 try{$overlap=[DateTimeOffset]::Parse($json.RootElement.GetProperty('started_utc').GetString()).AddTicks(1).ToFileTime()}finally{$json.Dispose()}
 $path=Join-Path $dir 'control-10kb-baseline/process.json';$p=Get-Content $path -Raw|ConvertFrom-Json;$p.process_exit_100ns=[string]$overlap;$p|ConvertTo-Json|Set-Content $path;Repin $dir;Expect-Rejection $dir '*overlap*'
}
foreach($version in @(2,3,4)){Check-Review "downgrade-$version" {
 $dir=Copy-Evidence "downgrade-$version";$cohort=Join-Path $dir native-0-total-optimized
 foreach($file in @('capture.json','metadata.json')){$path=Join-Path $cohort $file;$c=Get-Content $path -Raw|ConvertFrom-Json;$c.schema=$version;$c|ConvertTo-Json|Set-Content $path}
 $message=$null;try{& (Join-Path $repo scripts/extract-phase8-native.ps1) -Directory $cohort|Out-Null}catch{$message=$_.Exception.Message};if(-not $message-or $message-notlike '*protocol*'){throw "Protocol downgrade certified: $message"}
}}
foreach($outcome in @('memory','shutdown','bad-memory','bad-shutdown')){Check-Review $outcome {
 $dir=Copy-Evidence $outcome;$path=Join-Path $dir 'native-1-total-baseline/process.json';$p=Get-Content $path -Raw|ConvertFrom-Json;$p.exit_code=1
 if($outcome-like '*memory'){$p.status='memory';$p.error='Native working-set guard';$p.done=$false;$p.observed_peak_working_set_bytes=if($outcome-ceq 'memory'){1500000001}else{1500000000}}else{$p.status='timeout';$p.error='Native shutdown deadline (5 seconds)';$p.done=$outcome-ceq 'shutdown'}
 if($outcome-like '*shutdown'-and [double]$p.elapsed_ms-lt 6000){$p.elapsed_ms=6000;$m=Get-Content (Join-Path $dir 'native-1-total-baseline/metadata.json') -Raw|ConvertFrom-Json;$p.process_exit_100ns=[string]([long]$m.process_creation_100ns+60000000)}
 $p|ConvertTo-Json|Set-Content $path;$path=Join-Path $dir cohorts.csv;$r=@(Import-Csv $path);$r[-1].status=$p.status;$r[-1].accepted='False';$r[-1].reason=$p.error;$r|Export-Csv $path -NoTypeInformation;Repin $dir
 if($outcome-like 'bad-*'){Expect-Rejection $dir '*guard*outcome*'}else{Audit $dir;$v=Get-Content (Join-Path $dir verification.json) -Raw|ConvertFrom-Json;if($v.optimization_accepted-or $v.censored_cohorts-ne 1-or (Test-Path (Join-Path $dir 'native-1-total-baseline/verification.json'))){throw 'Guard outcome promoted'}}
}}
if($reviewFailures){throw "$reviewFailures final-review regressions failed"}
Write-Output "PASS: $cases refresh-reuse archive integrity cases ($root)"
