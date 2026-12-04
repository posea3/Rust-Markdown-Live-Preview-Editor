#Requires -Version 7.3
param([string]$SmokeDirectory)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo 'scripts/phase8-native-anchor-layout.ps1'
if(Test-Path $helper){. $helper}
$root=Join-Path $repo ('target/phase-08-anchor-layout/protocol-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $root -Force|Out-Null
$cases=0;$failures=0
function Reject($name,$action){$message=$null;try{& $action|Out-Null}catch{$message=$_.Exception.Message};if(-not $message-or $message-notlike '*Anchor*'){$script:failures++;Write-Output "FAIL $name / $message"};$script:cases++}
function Graph {
 $state=@{id=1;nodes=[Collections.Generic.List[object]]::new()}
 function Node($stage,$parent,$depth){$state.id++;$state.nodes.Add([pscustomobject]@{id=$state.id;depth=$depth;row=[pscustomobject]@{stage=$stage;parent=[string]$parent}});return $state.id}
 foreach($stage in @('asset_ready','layout_refresh','widget_sync','widget_reservations','accessibility','display_index','table_specs','table_buffers','card_specs','card_buffers','text_areas','text_prepare','selection_geometry','widget_geometry','image_draws','math_draws','image_batches','caret_geometry','rect_batches','surface_acquire','queue_submit','present')){
  $id=Node $stage 1 1
  if($stage-ceq 'layout_refresh'){
   $live=Node live_refresh $id 2
   foreach($parse in @('parse','scan','blocks','delimiters','projection','caret_stops')){$null=Node $parse $live 3}
   $overlay=Node overlay_build $live 3;$null=Node overlay_match $overlay 4;$null=Node overlay_splice $overlay 4
   foreach($child in @('display_copy','buffer_update','caret_map','layout_shape','caret_geometry_refresh','ime_area')){$null=Node $child $id 2}
  }elseif($stage-ceq 'widget_reservations'){$null=Node reservation_collect $id 2;$null=Node reservation_commit $id 2}
 }
 return $state.nodes.ToArray()
}
$g=@(Graph);Assert-Phase8NativeAnchorLayoutGraph -Children $g -Root 1;$cases++
$created=[DateTimeOffset]'2026-12-02T00:00:00.1234567Z';$exited=[DateTimeOffset]'2026-12-02T00:00:01.2345678Z'
$m=[pscustomobject]@{process_creation_100ns=[string]$created.ToFileTime();thread_creation_100ns=[string]$created.AddTicks(1).ToFileTime()};$p=[pscustomobject]@{process_exit_100ns=[string]$exited.ToFileTime()}
$life=Get-Phase8NativeAnchorLifetime -Metadata $m -Process $p -StartedUtc '2026-12-02T00:00:00.1234566Z'
if($life.lifetime_ms-ne [decimal]'1111.1111'-or $life.creation.UtcDateTime.ToString('o')-cne '2026-12-02T00:00:00.1234567Z'-or $life.exit.UtcDateTime.ToString('o')-cne '2026-12-02T00:00:01.2345678Z'){throw 'Anchor lifetime precision differs'};$cases++
foreach($case in @('zero-exit','early-exit','late-capture','late-thread')){
 $p=[pscustomobject]@{process_exit_100ns=[string]$exited.ToFileTime()};$start='2026-12-02T00:00:00.1234566Z'
 $m.thread_creation_100ns=[string]$created.AddTicks(1).ToFileTime()
 if($case-ceq 'zero-exit'){$p.process_exit_100ns='0'}elseif($case-ceq 'early-exit'){$p.process_exit_100ns=[string]$created.AddTicks(-1).ToFileTime()}elseif($case-ceq 'late-thread'){$m.thread_creation_100ns=[string]$exited.AddTicks(1).ToFileTime()}else{$start='2026-12-02T00:00:00.1234568Z'}
 Reject $case {Get-Phase8NativeAnchorLifetime -Metadata $m -Process $p -StartedUtc $start}
}
foreach($ticks in @(500000,812500)){
 $spanRows=@([pscustomobject]@{observer_tick='10000000'},[pscustomobject]@{observer_tick=[string](10000000+$ticks)})
 try{Assert-Phase8NativeAnchorObserverSpan -Rows $spanRows -Frequency 10000000 -ElapsedMs 50 -Lifetime ([pscustomobject]@{lifetime_ms=60;thread_lifetime_ms=55})}catch{$failures++;Write-Output "FAIL observer-positive-$ticks / $($_.Exception.Message)"};$cases++
}
foreach($case in @('elapsed','process','thread','frequency')){
 $spanRows=@([pscustomobject]@{observer_tick='10000000'},[pscustomobject]@{observer_tick='10812501'})
 $period=[pscustomobject]@{lifetime_ms=60;thread_lifetime_ms=55};$seen=50;$hz=10000000
 if($case-ceq 'process'){$period.lifetime_ms=40;$period.thread_lifetime_ms=100;$seen=100;$spanRows[-1].observer_tick='10712501'}
 if($case-ceq 'thread'){$period.lifetime_ms=100;$period.thread_lifetime_ms=40;$seen=100;$spanRows[-1].observer_tick='10712501'}
 if($case-ceq 'frequency'){$hz=0}
 Reject "observer-$case" {Assert-Phase8NativeAnchorObserverSpan -Rows $spanRows -Frequency $hz -ElapsedMs $seen -Lifetime $period}
}
foreach($case in @('missing-live','missing-copy','missing-text','parser-parent','parser-order','missing-overlay','overlay-order','missing-collect','collect-order','extra-child','depth')){
 $g=@(Graph)
 switch($case){
  missing-live{$g=@($g|Where-Object {$_.row.stage-cne 'live_refresh'})}
  missing-copy{$g=@($g|Where-Object {$_.row.stage-cne 'display_copy'})}
  missing-text{$g=@($g|Where-Object {$_.row.stage-cnotin @('table_specs','table_buffers','card_specs','card_buffers','text_areas','text_prepare')})}
  parser-parent{@($g|Where-Object {$_.row.stage-ceq 'parse'})[0].row.parent='1'}
  parser-order{@($g|Where-Object {$_.row.stage-ceq 'parse'})[0].row.stage='scan'}
  missing-overlay{$g=@($g|Where-Object {$_.row.stage-cne 'overlay_splice'})}
  overlay-order{@($g|Where-Object {$_.row.stage-ceq 'overlay_match'})[0].row.stage='overlay_splice'}
  missing-collect{$g=@($g|Where-Object {$_.row.stage-cne 'reservation_collect'})}
  collect-order{@($g|Where-Object {$_.row.stage-ceq 'reservation_collect'})[0].row.stage='reservation_commit'}
  extra-child{@($g|Where-Object {$_.row.stage-ceq 'display_copy'})[0].row.stage='unexpected'}
  depth{@($g|Where-Object {$_.row.stage-ceq 'overlay_match'})[0].depth=5}
 }
 Reject $case {Assert-Phase8NativeAnchorLayoutGraph -Children $g -Root 1}
}
$first=@(Graph|Where-Object {$_.row.stage-cnotin @('queue_submit','present')});$retry=@(Graph|Where-Object {$_.row.stage-cnotin @('table_specs','table_buffers','card_specs','card_buffers','text_areas','text_prepare')});foreach($n in $retry){$n.id+=1000;if($n.row.parent-cne '1'){$n.row.parent=[string]([int]$n.row.parent+1000)}}
Assert-Phase8NativeAnchorLayoutGraph -Children @($first+$retry) -Root 1;$cases++
function Good($name,$role='stages'){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 $meta=[pscustomobject]@{schema=4;run_id=('a'*32);role=$role;preparation='indexed';anchor_layout='baseline';fixture='mixed-10kb'}
 $frames=@([pscustomobject]@{record='frame';kind='startup';sample='0';source_bytes='1000'},[pscustomobject]@{record='frame';kind='sample';sample='0';source_bytes='1001'},[pscustomobject]@{record='reset';kind='sample';sample='0';source_bytes='1000'})
 $intervals=@();$rows=[Collections.Generic.List[object]]::new();$seq=0
 foreach($f in $frames){
  if($f.record-ceq 'frame'){
   $seq++;$intervals+=,[pscustomobject]@{seq=$seq;parent=0;kind=$f.kind;sample=$f.sample;wall_ns=10000000}
   if($role-ceq 'stages'){foreach($stage in @('table_specs','card_specs','widget_geometry','image_draws','math_draws','reservation_collect','overlay_match')){$intervals+=,[pscustomobject]@{seq=100;parent=$seq;root=$seq;kind=$f.kind;sample=$f.sample;stage=$stage;wall_ns=2000}}}
   foreach($stage in @('anchor_map','anchor_cursor','anchor_runs','map_check','map_endpoint','map_reservation','map_composition','reservation_source','overlay_lookup')){
    $calls=if($role-ceq 'total'){0}elseif($stage-cin @('reservation_source','overlay_lookup')){1}else{8}
    $units=if($role-ceq 'total'){0}elseif($stage-ceq 'anchor_cursor'){128}elseif($stage-cin @('map_check','map_reservation')){56}elseif($stage-ceq 'reservation_source'){[long]$f.source_bytes}elseif($stage-ceq 'overlay_lookup'){49}else{0}
    $ns=if($role-ceq 'total'){0}elseif($stage-like 'map_*'){100}else{1000}
    $rows.Add([pscustomobject]@{record='work';run_id=$meta.run_id;kind=$f.kind;sample=$f.sample;point='frame';stage=$stage;calls=$calls;units=$units;wall_ns=$ns;digest=0;reference_digest=0})
   }
  }
  $rows.Add([pscustomobject]@{record='mapping';run_id=$meta.run_id;kind=$f.kind;sample=$f.sample;point=$f.record;stage='anchors';calls=7;units=0;wall_ns=0;digest='123456';reference_digest='123456'})
 }
 $rows|Export-Csv (Join-Path $dir preparation.csv) -NoTypeInformation
 return @{Directory=$dir;Metadata=$meta;Frames=$frames;Intervals=$intervals}
}
foreach($role in @('stages','total')){$request=Good "good-$role" $role;$result=Read-Phase8NativeAnchorLayout @request;if($result.mapping_proofs-ne 3-or $result.summary.Count-ne 18){throw 'Anchor positive membership differs'};$cases++}
foreach($case in @('policy','preparation','schema','missing-work','order','duplicate','missing-reset','mismatch','tail','total-work','map-child-wall','map-child-calls','map-child-zero','missing-successful-map-work','source-bytes','source-wall','source-reuse','overlay-wall','zero-calls-time')){
 $request=Good $case;$path=Join-Path $request.Directory preparation.csv;$r=@(Import-Csv $path)
 switch($case){
  policy{$request.Metadata.anchor_layout='unknown'}
  preparation{$request.Metadata.preparation='legacy'}
  schema{$request.Metadata.schema=3}
  missing-work{$r=$r[1..($r.Count-1)]}
  order{$swap=$r[3];$r[3]=$r[4];$r[4]=$swap}
  duplicate{$r+=,$r[-1]}
  missing-reset{$r=$r[0..($r.Count-2)]}
  mismatch{$r[-1].reference_digest='999'}
  total-work{$request.Metadata.role='total'}
  map-child-wall{$r[3].wall_ns='5000'}
  map-child-calls{$r[3].calls='7'}
  map-child-zero{$r[4].units='1'}
  missing-successful-map-work{foreach($i in @(4,5,6)){$r[$i].calls='0';$r[$i].units='0';$r[$i].wall_ns='0'}}
  source-bytes{$r[7].units='999'}
  source-wall{$r[7].wall_ns='5000'}
  source-reuse{$request.Metadata.anchor_layout='optimized';$r[7].calls='2';$r[7].units='2000'}
  overlay-wall{$r[8].wall_ns='5000'}
  zero-calls-time{$r[8].calls='0';$r[8].units='0'}
 }
 $r|Export-Csv $path -NoTypeInformation
 if($case-ceq 'tail'){[IO.File]::WriteAllText($path,([IO.File]::ReadAllText($path)).TrimEnd("`r","`n"))}
 Reject $case {Read-Phase8NativeAnchorLayout @request}
}
if($SmokeDirectory){
 $dir=Join-Path $root native4;New-Item -ItemType Directory $dir|Out-Null;Copy-Item -Path (Join-Path $SmokeDirectory '*') -Destination $dir -Recurse -Force
 & (Join-Path $repo 'scripts/extract-phase8-native.ps1') -Directory $dir -AllowDevelopment|Out-Null
 $v=Get-Content (Join-Path $dir verification.json) -Raw|ConvertFrom-Json
 if($v.protocol-ne 4-or $v.anchor_layout-cne 'baseline'-or $v.mapping_proofs-ne 7){throw 'Anchor actual protocol4 smoke differs'};$cases++
 foreach($version in @(2,3)){
  $dir=Join-Path $root "downgrade-$version";New-Item -ItemType Directory $dir|Out-Null;Copy-Item -Path (Join-Path $SmokeDirectory '*') -Destination $dir -Recurse -Force
  foreach($file in @('metadata.json','capture.json')){$path=Join-Path $dir $file;$v=Get-Content $path -Raw|ConvertFrom-Json;$v.schema=$version;$v|ConvertTo-Json|Set-Content $path}
  $message=$null;try{& (Join-Path $repo 'scripts/extract-phase8-native.ps1') -Directory $dir -AllowDevelopment|Out-Null}catch{$message=$_.Exception.Message}
  if(-not $message-or $message-notlike '*protocol*'-or (Test-Path (Join-Path $dir verification.json))){throw "Anchor actual downgrade accepted: $version/$message"};$cases++
 }
}
if($failures){throw "$failures Anchor regressions failed"}
Write-Output "PASS: $cases anchor-layout graph/detail cases ($root)"
