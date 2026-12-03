#Requires -Version 7.3
param([string]$SmokeDirectory)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo 'scripts/phase8-native-refresh-reuse.ps1'
if(Test-Path -LiteralPath $helper){. $helper}
$root=Join-Path $repo ('target/phase-08-refresh-reuse/protocol-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $root -Force|Out-Null
$names=@('anchor_map','anchor_cursor','anchor_runs','map_check','map_endpoint','map_reservation','map_composition','reservation_source','overlay_lookup','refresh_build','reservation_rebuild','reservation_reuse','composition_reuse','refresh_unchanged')
if((@(Get-Phase8NativeRefreshReuseWork)-join '|')-cne ($names-join '|')){throw 'Refresh wire work membership differs'}
$cases=0
function Good($name,$policy='baseline',$role='stages'){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 $meta=[pscustomobject]@{schema=5;run_id=('a'*32);role=$role;preparation='indexed';anchor_layout='optimized';refresh_reuse=$policy;fixture='mixed-10kb'}
 $frames=@([pscustomobject]@{record='frame';kind='startup';sample='0';source_bytes='1000'},[pscustomobject]@{record='frame';kind='sample';sample='0';source_bytes='1001'},[pscustomobject]@{record='reset';kind='sample';sample='0';source_bytes='1000'})
 $intervals=[Collections.Generic.List[object]]::new();$rows=[Collections.Generic.List[object]]::new();$seq=0
 foreach($frame in $frames){
  if($frame.record-ceq 'frame'){
   $seq++;$rootId=$seq
   $intervals.Add([pscustomobject]@{seq=$seq;parent=0;root=$seq;kind=$frame.kind;sample=$frame.sample;stage='edit_total';wall_ns=10000000})
   if($role-ceq 'stages'){
    foreach($stage in @('table_specs','card_specs','widget_geometry','image_draws','math_draws','reservation_collect')){$seq++;$intervals.Add([pscustomobject]@{seq=$seq;parent=$rootId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage=$stage;wall_ns=2000})}
    for($refresh=0;$refresh-lt 4;$refresh++){
     $seq++;$liveId=$seq;$intervals.Add([pscustomobject]@{seq=$seq;parent=$rootId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage='live_refresh';wall_ns=20000})
     if($refresh-eq 0-or ($refresh-eq 1-and $policy-ceq 'baseline')){foreach($stage in @('parse','scan','blocks','delimiters','projection','caret_stops')){$seq++;$intervals.Add([pscustomobject]@{seq=$seq;parent=$liveId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage=$stage;wall_ns=1000})}}
     if($refresh-lt 3){
      $seq++;$overlayId=$seq;$intervals.Add([pscustomobject]@{seq=$seq;parent=$liveId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage='overlay_build';wall_ns=2000})
      foreach($stage in @('overlay_match','overlay_splice')){$seq++;$intervals.Add([pscustomobject]@{seq=$seq;parent=$overlayId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage=$stage;wall_ns=1000})}
     }
    }
   }
   foreach($stage in $names){
    $calls=if($role-ceq 'total'){0}elseif($stage-ceq 'reservation_rebuild'){[int]($policy-ceq 'baseline')}elseif($stage-ceq 'reservation_reuse'){[int]($policy-ceq 'optimized')}elseif($stage-ceq 'overlay_lookup'){3}elseif($stage-cin @('reservation_source','refresh_build','composition_reuse','refresh_unchanged')){1}else{8}
    $units=if($role-ceq 'total'){0}elseif($stage-ceq 'anchor_cursor'){128}elseif($stage-cin @('map_check','map_reservation')){56}elseif($stage-ceq 'reservation_source'){[long]$frame.source_bytes}elseif($stage-ceq 'overlay_lookup'){49}else{0}
    $ns=if($calls-eq 0){0}elseif($stage-like 'map_*'){100}elseif($stage-cin @('refresh_build','reservation_rebuild')){10000}elseif($stage-cin @('reservation_reuse','composition_reuse')){4000}else{1000}
    $rows.Add([pscustomobject]@{record='work';run_id=$meta.run_id;kind=$frame.kind;sample=$frame.sample;point='frame';stage=$stage;calls=$calls;units=$units;wall_ns=$ns;digest=0;reference_digest=0})
   }
  }
  $rows.Add([pscustomobject]@{record='mapping';run_id=$meta.run_id;kind=$frame.kind;sample=$frame.sample;point=$frame.record;stage='anchors';calls=7;units=0;wall_ns=0;digest='123456';reference_digest='123456'})
 }
 $rows|Export-Csv (Join-Path $dir preparation.csv) -NoTypeInformation
 return @{Directory=$dir;Metadata=$meta;Frames=$frames;Intervals=$intervals.ToArray()}
}
foreach($policy in @('baseline','optimized')){foreach($role in @('stages','total')){
 $request=Good "good-$policy-$role" $policy $role
 $result=Read-Phase8NativeRefreshReuse @request
 if($result.mapping_proofs-ne 3-or $result.summary.Count-ne 28){throw 'Refresh positive membership differs'}
 $script:cases++
}}
$request=Good 'positive-extra-unchanged-retry' 'optimized'
$sampleRoot=@($request.Intervals|Where-Object {$_.parent-eq 0-and $_.kind-ceq 'sample'})[0]
$nextSeq=1+($request.Intervals|Measure-Object seq -Maximum).Maximum
$request.Intervals+=,[pscustomobject]@{seq=$nextSeq;parent=$sampleRoot.seq;root=$sampleRoot.seq;kind='sample';sample='0';stage='live_refresh';wall_ns=10000}
$path=Join-Path $request.Directory preparation.csv;$rows=@(Import-Csv $path)
foreach($r in $rows){if($r.kind-ceq 'sample'-and $r.stage-ceq 'refresh_unchanged'){$r.calls='2';$r.wall_ns='2000'}}
$rows|Export-Csv $path -NoTypeInformation
Read-Phase8NativeRefreshReuse @request|Out-Null;$cases++

# Replay the real optimized sample: the old sum-only bound accepted a 539ms
# reuse helper inside a 42ms refresh after these two durations were swapped.
$canonical=Join-Path $repo 'docs/performance/2026-12-03-refresh-reuse/native-0-stages-optimized'
$dir=Join-Path $root actual-swapped-timers;New-Item -ItemType Directory $dir|Out-Null
$rows=@(Import-Csv (Join-Path $canonical preparation.csv))
$fresh=@($rows|Where-Object {$_.kind-ceq 'sample'-and $_.stage-ceq 'refresh_build'})[0]
$reuse=@($rows|Where-Object {$_.kind-ceq 'sample'-and $_.stage-ceq 'reservation_reuse'})[0]
$swap=$fresh.wall_ns;$fresh.wall_ns=$reuse.wall_ns;$reuse.wall_ns=$swap
$rows|Export-Csv (Join-Path $dir preparation.csv) -NoTypeInformation
$request=@{Directory=$dir;Metadata=(Get-Content (Join-Path $canonical metadata.json) -Raw|ConvertFrom-Json);Frames=@(Import-Csv (Join-Path $canonical frames.csv));Intervals=@(Import-Csv (Join-Path $canonical intervals.csv))}
$failure=$null;try{Read-Phase8NativeRefreshReuse @request|Out-Null}catch{$failure=$_.Exception.Message}
if(-not $failure-or $failure-notlike '*Refresh*'){throw "Refresh swapped actual timers accepted/wrong failure: $failure"};$cases++

foreach($case in @('schema','policy','anchors','preparation','missing-work','order','duplicate','missing-reset','mapping','tail','total-work','branch-count','parser-count','overlay-count','baseline-reuse','optimized-rebuild','unit','zero-time','wall','no-live-parent','omitted-builds','overflow','negative','old-map-child','branch-child-wall','branch-swap','build-class-wall','reuse-class-wall','unchanged-class-wall','reuse-class-child')){
 $policy=if($case-cin @('branch-swap','build-class-wall','reuse-class-wall','unchanged-class-wall','reuse-class-child')){'optimized'}else{'baseline'}
 $request=Good $case $policy;$path=Join-Path $request.Directory preparation.csv;$rows=@(Import-Csv $path)
 switch($case){
  schema{$request.Metadata.schema=4}
  policy{$request.Metadata.refresh_reuse='unknown'}
  anchors{$request.Metadata.anchor_layout='baseline'}
  preparation{$request.Metadata.preparation='legacy'}
  missing-work{$rows=$rows[1..($rows.Count-1)]}
  order{$swap=$rows[9];$rows[9]=$rows[10];$rows[10]=$swap}
  duplicate{$rows+=,$rows[-1]}
  missing-reset{$rows=$rows[0..($rows.Count-2)]}
  mapping{$rows[-1].reference_digest='999'}
  total-work{$request.Metadata.role='total'}
  branch-count{$rows[13].calls='2'}
  parser-count{$request.Intervals=@($request.Intervals|Where-Object {$_.stage-cne 'projection'})}
  overlay-count{$request.Intervals=@($request.Intervals|Where-Object {$_.stage-cne 'overlay_build'})}
  baseline-reuse{$rows[11].calls='1';$rows[11].wall_ns='1000';$rows[10].calls='0';$rows[10].wall_ns='0'}
  optimized-rebuild{$request.Metadata.refresh_reuse='optimized'}
  unit{$rows[9].units='1'}
  zero-time{$rows[9].calls='0'}
  wall{$rows[9].wall_ns='10000000'}
  no-live-parent{$request.Intervals=@($request.Intervals|Where-Object {$_.stage-cne 'live_refresh'})}
  omitted-builds{foreach($i in @(9,10)){$rows[$i].calls='0';$rows[$i].wall_ns='0'};$rows[13].calls='3'}
  overflow{$rows[9].calls='18446744073709551616'}
  negative{$rows[9].wall_ns='-1'}
  old-map-child{$rows[6].calls='0';$rows[6].wall_ns='0'}
  branch-child-wall{foreach($i in @(9,10,12,13)){$rows[$i].wall_ns='1'}}
  branch-swap{$swap=$rows[9].wall_ns;$rows[9].wall_ns=$rows[11].wall_ns;$rows[11].wall_ns=$swap}
  build-class-wall{$rows[9].wall_ns='50000'}
  reuse-class-wall{$rows[11].wall_ns='50000'}
  unchanged-class-wall{$rows[13].wall_ns='50000'}
  reuse-class-child{$rows[9].wall_ns='18000';$rows[11].wall_ns='1';$rows[12].wall_ns='1'}
 }
 $rows|Export-Csv $path -NoTypeInformation
 if($case-ceq 'tail'){[IO.File]::WriteAllText($path,([IO.File]::ReadAllText($path)).TrimEnd("`r","`n"))}
 $failure=$null;try{Read-Phase8NativeRefreshReuse @request|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Refresh*'){throw "Refresh invalid fixture accepted/wrong failure: $case / $failure"}
 $cases++
}
if($SmokeDirectory){
 $dir=Join-Path $root native5;Copy-Item -LiteralPath $SmokeDirectory -Destination $dir -Recurse -Force
 & (Join-Path $repo scripts/extract-phase8-native.ps1) -Directory $dir -AllowDevelopment|Out-Null
 $v=Get-Content (Join-Path $dir verification.json) -Raw|ConvertFrom-Json
 if($v.protocol-ne 5-or $v.refresh_reuse-cne 'baseline'-or $v.mapping_proofs-ne 7){throw 'Refresh actual smoke differs'};$cases++
 foreach($version in @(2,3,4)){
  $dir=Join-Path $root "downgrade-$version";Copy-Item -LiteralPath $SmokeDirectory -Destination $dir -Recurse -Force
  foreach($file in @('metadata.json','capture.json')){$path=Join-Path $dir $file;$v=Get-Content $path -Raw|ConvertFrom-Json;$v.schema=$version;$v|ConvertTo-Json|Set-Content $path}
  $failure=$null;try{& (Join-Path $repo scripts/extract-phase8-native.ps1) -Directory $dir -AllowDevelopment|Out-Null}catch{$failure=$_.Exception.Message}
  if(-not $failure-or $failure-notlike '*protocol*'-or (Test-Path (Join-Path $dir verification.json))){throw "Refresh downgrade certified: $version/$failure"};$cases++
 }
}
# Check the actual evidence bytes under both Git text-conversion modes. This
# catches a valid local archive that cannot survive check-in or Windows checkout.
$checkoutPaths=[Collections.Generic.List[string]]::new()
foreach($archive in @('2026-12-03-refresh-reuse','2026-12-03-refresh-reuse-corrected')){
 $relative='docs/performance/'+$archive
 $manifest=Join-Path $repo ($relative+'/raw-captures.csv')
 if(-not (Test-Path -LiteralPath $manifest)){if($archive-ceq '2026-12-03-refresh-reuse'){throw 'Refresh original archive missing'};continue}
 $validation=Get-Content (Join-Path $repo ($relative+'/validation.json')) -Raw|ConvertFrom-Json
 $environment=Get-Content (Join-Path $repo ($relative+'/environment.json')) -Raw|ConvertFrom-Json
 $pins=@(Import-Csv -LiteralPath $manifest|ForEach-Object {[pscustomobject]@{path=$relative+'/'+$_.cohort+'/'+$_.file;sha256=$_.sha256}})
 $pins+=@([pscustomobject]@{path=$relative+'/environment.json';sha256=$validation.environment_sha256},[pscustomobject]@{path=$relative+'/raw-captures.csv';sha256=$validation.raw_manifest_sha256},[pscustomobject]@{path=$relative+'/Cargo.lock.snapshot';sha256=$environment.lock_sha256})
 foreach($pin in $pins){
  if($pin.path-cnotmatch '^docs/performance/[A-Za-z0-9./_-]+$'-or $pin.path.Contains('..')-or (Get-FileHash -LiteralPath (Join-Path $repo $pin.path)).Hash-cne $pin.sha256){throw "Refresh checkout raw/root pin differs: $($pin.path)"}
  $checkoutPaths.Add($pin.path)
 }
}
Push-Location -LiteralPath $repo
try{
 $unfiltered=@($checkoutPaths|git hash-object --no-filters --stdin-paths)
 if($LASTEXITCODE-ne 0-or $unfiltered.Count-ne $checkoutPaths.Count){throw 'Refresh unfiltered Git byte check failed'}
 foreach($mode in @('false','true')){
  $filtered=@($checkoutPaths|git -c "core.autocrlf=$mode" hash-object --stdin-paths)
  if($LASTEXITCODE-ne 0-or $filtered.Count-ne $checkoutPaths.Count){throw 'Refresh filtered Git byte check failed'}
  for($i=0;$i-lt $checkoutPaths.Count;$i++){if($filtered[$i]-cne $unfiltered[$i]){throw "Refresh archive bytes change with core.autocrlf=${mode}: $($checkoutPaths[$i])"}}
 }
 $attributes=@($checkoutPaths|git check-attr --stdin text)
 if($LASTEXITCODE-ne 0-or $attributes.Count-ne $checkoutPaths.Count-or @($attributes|Where-Object {-not $_.EndsWith(': text: unset',[StringComparison]::Ordinal)}).Count){throw 'Refresh archive checkout text conversion is not disabled'}
}finally{Pop-Location}
$cases++
Write-Output "PASS: $cases refresh reuse graph/detail/checkout cases ($root)"
