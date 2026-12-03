#Requires -Version 7.3
param([string]$SmokeDirectory)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo 'scripts/phase8-native-first-refresh.ps1'
if(Test-Path -LiteralPath $helper){. $helper}
$root=Join-Path $repo ('target/phase-08-first-refresh/protocol-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $root -Force|Out-Null
$names=@('anchor_map','anchor_cursor','anchor_runs','map_check','map_endpoint','map_reservation','map_composition','reservation_source','overlay_lookup','refresh_build','reservation_rebuild','reservation_reuse','composition_reuse','refresh_unchanged','source_prepare','source_reuse','source_release','source_snapshot','source_check','refresh_projection')
if((@(Get-Phase8NativeFirstRefreshWork)-join '|')-cne ($names-join '|')){throw 'First-refresh wire work order differs'}
$cases=0
function Good($name,$policy='baseline',$action='edit',$role='stages'){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 $meta=[pscustomobject]@{schema=6;run_id=('a'*32);fixture='mixed-10kb';role=$role;preparation='indexed';anchor_layout='optimized';refresh_reuse='optimized';first_refresh=$policy;action=$action;source_bytes=1000}
 $frames=@([pscustomobject]@{record='frame';kind='startup';sample='0';source_bytes=1000},[pscustomobject]@{record='frame';kind='sample';sample='0';source_bytes=(1000+[int]($action-ceq 'edit'))},[pscustomobject]@{record='reset';kind='sample';sample='0';source_bytes=1000})
 $intervals=[Collections.Generic.List[object]]::new();$rows=[Collections.Generic.List[object]]::new();$seq=0
 foreach($frame in $frames){
  if($frame.record-ceq 'frame'){
   $hit=$policy-ceq 'optimized'-and $action-ceq 'selection'-and $frame.kind-cne 'startup'
   $seq++;$rootId=$seq;$intervals.Add([pscustomobject]@{seq=$seq;parent=0;root=$seq;kind=$frame.kind;sample=$frame.sample;stage='edit_total';wall_ns=10000000})
   if($role-ceq 'stages'){
    foreach($stage in @('table_specs','card_specs','widget_geometry','image_draws','math_draws','reservation_collect')){$seq++;$intervals.Add([pscustomobject]@{seq=$seq;parent=$rootId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage=$stage;wall_ns=2000})}
    for($refresh=0;$refresh-lt 4;$refresh++){
     $seq++;$liveId=$seq;$intervals.Add([pscustomobject]@{seq=$seq;parent=$rootId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage='live_refresh';wall_ns=20000})
     if($refresh-eq 0){foreach($stage in $(if($hit){@('projection','caret_stops')}else{@('parse','scan','blocks','delimiters','projection','caret_stops')})){$seq++;$intervals.Add([pscustomobject]@{seq=$seq;parent=$liveId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage=$stage;wall_ns=1000})}}
     if($refresh-lt 3){$seq++;$overlayId=$seq;$intervals.Add([pscustomobject]@{seq=$seq;parent=$liveId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage='overlay_build';wall_ns=2000});foreach($stage in @('overlay_match','overlay_splice')){$seq++;$intervals.Add([pscustomobject]@{seq=$seq;parent=$overlayId;root=$rootId;kind=$frame.kind;sample=$frame.sample;stage=$stage;wall_ns=1000})}}
    }
   }
   foreach($stage in $names){
    $calls=switch($stage){
     refresh_build{[int](-not $hit)} reservation_rebuild{0} reservation_reuse{1} composition_reuse{1} refresh_unchanged{1}
     source_prepare{[int](-not $hit)} source_reuse{[int]$hit} source_release{[int]($policy-ceq 'baseline'-or ($frame.kind-cne 'startup'-and $action-ceq 'edit'))} source_snapshot{[int](-not $hit)} source_check{1} refresh_projection{[int]$hit}
     reservation_source{1} overlay_lookup{3} default{8}
    }
    $units=switch($stage){
     anchor_cursor{128} map_check{56} map_reservation{56} reservation_source{[long]$frame.source_bytes} overlay_lookup{49}
     source_release{if($policy-ceq 'optimized'){1000}else{[long]$frame.source_bytes}}
     {$_-cin @('source_prepare','source_reuse','source_snapshot','source_check')}{[long]$frame.source_bytes}
     default{0}
    }
    $ns=switch($stage){refresh_build{14000} refresh_projection{10000} reservation_reuse{4000} composition_reuse{4000} refresh_unchanged{1000} source_prepare{6000} source_reuse{100} source_release{500} source_snapshot{100} source_check{500} {$_-like 'map_*'}{100} default{1000}}
    if($role-ceq 'total'){$calls=0};if($calls-eq 0){$units=0;$ns=0}
    $rows.Add([pscustomobject]@{record='work';run_id=$meta.run_id;kind=$frame.kind;sample=$frame.sample;point='frame';stage=$stage;calls=$calls;units=$units;wall_ns=$ns;digest=0;reference_digest=0})
   }
  }
  $rows.Add([pscustomobject]@{record='mapping';run_id=$meta.run_id;kind=$frame.kind;sample=$frame.sample;point=$frame.record;stage='anchors';calls=7;units=0;wall_ns=0;digest='123456';reference_digest='123456'})
 }
 $rows|Export-Csv (Join-Path $dir preparation.csv) -NoTypeInformation
 return @{Directory=$dir;Metadata=$meta;Frames=$frames;Intervals=$intervals.ToArray()}
}
foreach($policy in @('baseline','optimized')){foreach($action in @('edit','selection')){foreach($role in @('stages','total')){
 $request=Good "good-$policy-$action-$role" $policy $action $role
 $v=Read-Phase8NativeFirstRefresh @request
 if($v.mapping_proofs-ne 3-or $v.summary.Count-ne 40){throw 'First-refresh positive membership differs'};$cases++
}}}
foreach($case in @('schema','policy','action','preparation','anchors','refresh','missing','order','duplicate','tail','source-hit','prepare-on-hit','hit-on-edit','release','release-bytes','check-calls','snapshot-calls','snapshot-wall','prepare-wall','unit-overflow','projection-count','parser-count','overlay-count','branch-swap','release-wall','snapshot-unit','prepare-child-wall','old-map-child','mapping','total-work')){
 $releaseCase=$case-cin @('release-bytes','release-wall')
 $request=Good $case $(if($releaseCase){'baseline'}else{'optimized'}) $(if($releaseCase){'edit'}else{'selection'});$path=Join-Path $request.Directory preparation.csv;$rows=@(Import-Csv $path)
 $sample=@($rows|Where-Object {$_.kind-ceq 'sample'-and $_.record-ceq 'work'})
 function WorkRow($stage){@($sample|Where-Object stage -CEQ $stage)[0]}
 switch($case){
  schema{$request.Metadata.schema=5} policy{$request.Metadata.first_refresh='unknown'} action{$request.Metadata.action='unknown'} preparation{$request.Metadata.preparation='legacy'} anchors{$request.Metadata.anchor_layout='baseline'} refresh{$request.Metadata.refresh_reuse='baseline'}
  missing{$rows=$rows[1..($rows.Count-1)]} order{$swap=$rows[14];$rows[14]=$rows[15];$rows[15]=$swap} duplicate{$rows+=,$rows[-1]}
  source-hit{(WorkRow source_reuse).calls=0;(WorkRow source_reuse).units=0;(WorkRow source_reuse).wall_ns=0}
  prepare-on-hit{(WorkRow source_prepare).calls=1;(WorkRow source_prepare).units=1000;(WorkRow source_prepare).wall_ns=1000}
  hit-on-edit{$request.Metadata.action='edit'} release{(WorkRow source_release).calls=1;(WorkRow source_release).units=1000;(WorkRow source_release).wall_ns=500}
  release-bytes{$r=@($rows|Where-Object {$_.kind-ceq 'startup'-and $_.stage-ceq 'source_release'})[0];$r.calls=1;$r.units=999;$r.wall_ns=1}
  check-calls{(WorkRow source_check).calls=2} snapshot-calls{(WorkRow source_snapshot).calls=1}
  snapshot-wall{$r=@($rows|Where-Object {$_.kind-ceq 'startup'-and $_.stage-ceq 'source_snapshot'})[0];$r.wall_ns=50000}
  prepare-wall{$r=@($rows|Where-Object {$_.kind-ceq 'startup'-and $_.stage-ceq 'source_prepare'})[0];$r.wall_ns=50000}
  unit-overflow{(WorkRow source_check).units='18446744073709551616'}
  projection-count{$request.Intervals=@($request.Intervals|Where-Object {$_.stage-cne 'projection'})}
  parser-count{$request.Intervals=@($request.Intervals|Where-Object {$_.stage-cne 'parse'})}
  overlay-count{$request.Intervals=@($request.Intervals|Where-Object {$_.stage-cne 'overlay_build'})}
  branch-swap{(WorkRow refresh_projection).wall_ns=1000;(WorkRow reservation_reuse).wall_ns=13000}
  release-wall{$r=@($rows|Where-Object {$_.kind-ceq 'startup'-and $_.stage-ceq 'source_release'})[0];$r.calls=1;$r.units=1000;$r.wall_ns=30000}
  snapshot-unit{$r=@($rows|Where-Object {$_.kind-ceq 'startup'-and $_.stage-ceq 'source_snapshot'})[0];$r.units=999}
  prepare-child-wall{$r=@($rows|Where-Object {$_.kind-ceq 'startup'-and $_.stage-ceq 'source_prepare'})[0];$r.wall_ns=1}
  old-map-child{(WorkRow map_composition).calls=0;(WorkRow map_composition).wall_ns=0}
  mapping{$rows[-1].reference_digest='999'} total-work{$request.Metadata.role='total'}
 }
 $rows|Export-Csv $path -NoTypeInformation
 if($case-ceq 'tail'){[IO.File]::WriteAllText($path,([IO.File]::ReadAllText($path)).TrimEnd("`r","`n"))}
 $failure=$null;try{Read-Phase8NativeFirstRefresh @request|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*First*'){throw "First-refresh invalid fixture accepted/wrong failure: $case/$failure"};$cases++
}
$graphNodes=[Collections.Generic.List[object]]::new();$script:graphSeq=1
function Add-GraphNode($parent,$depth,$stage){$script:graphSeq++;$id=$script:graphSeq;$graphNodes.Add([pscustomobject]@{id=$id;depth=$depth;row=[pscustomobject]@{parent=[string]$parent;stage=$stage}});return $id}
foreach($stage in @('asset_ready','layout_refresh','widget_sync','widget_reservations','accessibility','display_index','table_specs','table_buffers','card_specs','card_buffers','text_areas','text_prepare','selection_geometry','widget_geometry','image_draws','math_draws','image_batches','caret_geometry','rect_batches','surface_acquire','queue_submit','present')){
 $id=Add-GraphNode 1 1 $stage
 if($stage-ceq 'layout_refresh'){
  $live=Add-GraphNode $id 2 live_refresh
  foreach($inner in @('projection','caret_stops','overlay_build')){$child=Add-GraphNode $live 3 $inner;if($inner-ceq 'overlay_build'){$null=Add-GraphNode $child 4 overlay_match;$null=Add-GraphNode $child 4 overlay_splice}}
  foreach($inner in @('display_copy','caret_map','caret_geometry_refresh','ime_area')){$null=Add-GraphNode $id 2 $inner}
 }elseif($stage-ceq 'widget_reservations'){$null=Add-GraphNode $id 2 reservation_collect;$null=Add-GraphNode $id 2 reservation_commit}
}
$failure=$null;try{Assert-Phase8NativeAnchorLayoutGraph -Children $graphNodes.ToArray() -Root 1}catch{$failure=$_.Exception.Message}
if(-not $failure){throw 'Historical graph accepted projection-only refresh'};$cases++
Assert-Phase8NativeAnchorLayoutGraph -Children $graphNodes.ToArray() -Root 1 -AllowProjectionOnly
$cases++
$textStages=@('table_specs','table_buffers','card_specs','card_buffers','text_areas','text_prepare')
$unchangedText=@($graphNodes|Where-Object {$_.row.stage-cnotin $textStages})
$failure=$null;try{Assert-Phase8NativeAnchorLayoutGraph -Children $unchangedText -Root 1}catch{$failure=$_.Exception.Message}
if(-not $failure){throw 'Historical graph accepted unchanged first text preparation'};$cases++
foreach($kind in @('startup','edit')){
 $failure=$null;try{Assert-Phase8NativeAnchorLayoutGraph -Children $unchangedText -Root 1 -AllowProjectionOnly}catch{$failure=$_.Exception.Message}
 if(-not $failure){throw "Protocol6 $kind graph accepted omitted first text preparation"};$cases++
}
Assert-Phase8NativeAnchorLayoutGraph -Children $unchangedText -Root 1 -AllowProjectionOnly -AllowUnchangedText
$cases++
$partialText=@($graphNodes|Where-Object {$_.row.stage-cne 'text_prepare'})
$failure=$null;try{Assert-Phase8NativeAnchorLayoutGraph -Children $partialText -Root 1 -AllowProjectionOnly}catch{$failure=$_.Exception.Message}
if(-not $failure){throw 'Protocol6 graph accepted partial text preparation'};$cases++
function MixedSourceRequest {
 $request=Good ('mixed-'+[guid]::NewGuid().ToString('N')) optimized edit
 $path=Join-Path $request.Directory preparation.csv;$rows=@(Import-Csv $path)
 foreach($r in $rows){if($r.stage-ceq 'refresh_build'){$r.wall_ns='14000'}}
 $frame=@($request.Frames|Where-Object kind -CEQ sample|Where-Object record -CEQ frame)[0]
 $rootId=@($request.Intervals|Where-Object {$_.kind-ceq 'sample'-and $_.parent-eq 0})[0].seq
 $seq=[long]($request.Intervals.seq|Measure-Object -Maximum).Maximum
 $seq++;$live=$seq
 $request.Intervals+=,[pscustomobject]@{seq=$seq;parent=$rootId;root=$rootId;kind='sample';sample='0';stage='live_refresh';wall_ns=30000}
 foreach($stage in @('projection','caret_stops','overlay_build')){
  $seq++;$overlay=$seq
  $request.Intervals+=,[pscustomobject]@{seq=$seq;parent=$live;root=$rootId;kind='sample';sample='0';stage=$stage;wall_ns=$(if($stage-ceq 'overlay_build'){2000}else{1000})}
  if($stage-ceq 'overlay_build'){foreach($child in @('overlay_match','overlay_splice')){$seq++;$request.Intervals+=,[pscustomobject]@{seq=$seq;parent=$overlay;root=$rootId;kind='sample';sample='0';stage=$child;wall_ns=1000}}}
 }
 foreach($r in $rows|Where-Object kind -CEQ sample){
  switch($r.stage){
   refresh_projection{$r.calls='1';$r.units='0';$r.wall_ns='20000'}
   source_reuse{$r.calls='1';$r.units=[string]$frame.source_bytes;$r.wall_ns='100'}
   source_check{$r.calls='2';$r.units=[string](2*[long]$frame.source_bytes);$r.wall_ns='1000'}
   overlay_lookup{$r.calls='4'}
  }
 }
 $rows|Export-Csv $path -NoTypeInformation
 return $request
}
$request=MixedSourceRequest
Read-Phase8NativeFirstRefresh @request|Out-Null;$cases++
foreach($fault in @('full-prepare','full-release','projection-reuse','nested-check')){
 $request=MixedSourceRequest;$path=Join-Path $request.Directory preparation.csv;$rows=@(Import-Csv $path)
 foreach($r in $rows|Where-Object kind -CEQ sample){
  switch($fault){
   full-prepare{if($r.stage-ceq 'source_prepare'){$r.wall_ns='20000'}}
   full-release{if($r.stage-ceq 'source_release'){$r.wall_ns='20000'}elseif($r.stage-ceq 'source_check'){$r.wall_ns='20100'}}
   projection-reuse{if($r.stage-ceq 'source_reuse'){$r.wall_ns='27000'}elseif($r.stage-ceq 'source_check'){$r.wall_ns='27600'}}
   nested-check{if($r.stage-cin @('source_reuse','source_release','source_check')){$r.wall_ns='3000'}}
  }
 }
 $rows|Export-Csv $path -NoTypeInformation
 $failure=$null;try{Read-Phase8NativeFirstRefresh @request|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure){throw "First-refresh mixed source accepted impossible $fault timing"};$cases++
}

$unowned=Join-Path $root unrelated-results;New-Item -ItemType Directory $unowned|Out-Null
foreach($name in @('summary.csv','verification.json','intervals.csv','preparation-summary.csv')){[IO.File]::WriteAllText((Join-Path $unowned $name),'original user result')}
$failure=$null;try{& (Join-Path $repo scripts/extract-phase8-native.ps1) -Directory $unowned|Out-Null}catch{$failure=$_.Exception.Message}
if(-not $failure){throw 'Direct extraction accepted unrelated directory'}
foreach($name in @('summary.csv','verification.json','intervals.csv','preparation-summary.csv')){if(-not(Test-Path (Join-Path $unowned $name))-or [IO.File]::ReadAllText((Join-Path $unowned $name))-cne 'original user result'){throw 'Direct extraction deleted unrelated user result'}}
$cases++
if($SmokeDirectory){
 $dir=Join-Path $root native6;Copy-Item -LiteralPath $SmokeDirectory -Destination $dir -Recurse -Force
 & (Join-Path $repo scripts/extract-phase8-native.ps1) -Directory $dir|Out-Null
 $v=Get-Content (Join-Path $dir verification.json) -Raw|ConvertFrom-Json
 if($v.protocol-ne 6-or $v.mapping_proofs-ne 7-or $v.first_refresh-cne 'baseline'){throw 'First-refresh actual smoke differs'};$cases++
}
Write-Output "PASS: $cases first-refresh source/action/detail cases ($root)"
