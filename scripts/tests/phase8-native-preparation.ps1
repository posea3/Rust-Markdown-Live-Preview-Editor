#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo 'scripts/phase8-native-preparation.ps1'
if(Test-Path $helper){. $helper}
$root=Join-Path $repo ('target/phase-08-render-preparation/protocol-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force|Out-Null
$rejectFailures=0
function Reject($action){$errorText=$null;try{& $action|Out-Null}catch{$errorText=$_.Exception.Message};if(-not $errorText-or $errorText-notlike '*Preparation*'){$script:rejectFailures++;Write-Output "FAIL accepted $case or wrong error: $errorText"}}
function Graph {
 $nodes=[Collections.Generic.List[object]]::new();$id=1
 foreach($name in @('asset_ready','layout_refresh','widget_sync','widget_reservations','accessibility','display_index','table_specs','table_buffers','card_specs','card_buffers','text_areas','text_prepare','selection_geometry','widget_geometry','image_draws','math_draws','image_batches','caret_geometry','rect_batches','surface_acquire','queue_submit','present')){
  $id++;$parent=$id;$nodes.Add([pscustomobject]@{id=$id;depth=1;row=[pscustomobject]@{parent='1';stage=$name}})
  if($name-ceq 'layout_refresh'){foreach($parse in @('parse','scan','blocks','delimiters','projection','caret_stops')){$id++;$nodes.Add([pscustomobject]@{id=$id;depth=2;row=[pscustomobject]@{parent=[string]$parent;stage=$parse}})}}
 }
 return $nodes.ToArray()
}
function Good($name,$role='stages'){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 $m=[pscustomobject]@{run_id=('a'*32);role=$role;preparation='legacy';fixture='mixed-10kb'}
 $frames=@([pscustomobject]@{record='frame';kind='startup';sample='0'},[pscustomobject]@{record='frame';kind='sample';sample='0'},[pscustomobject]@{record='reset';kind='sample';sample='0'})
 $intervals=@([pscustomobject]@{seq=1;parent=0;kind='startup';sample='0';wall_ns=10000000},[pscustomobject]@{seq=2;parent=0;kind='sample';sample='0';wall_ns=10000000})
 if($role-ceq 'stages'){foreach($parent in @(1,2)){foreach($stage in @('table_specs','card_specs','widget_geometry','image_draws','math_draws')){$intervals+=,[pscustomobject]@{parent=$parent;stage=$stage;wall_ns=1000}}}}
 $rows=[Collections.Generic.List[object]]::new()
 foreach($f in $frames){
  if($f.record-ceq 'frame'){
   foreach($stage in @('anchor_map','anchor_cursor','anchor_runs')){
    $rows.Add([pscustomobject]@{record='work';run_id=$m.run_id;kind=$f.kind;sample=$f.sample;point='frame';stage=$stage;calls=$(if($role-ceq 'stages'){8}else{0});units=$(if($role-ceq 'stages'-and $stage-ceq 'anchor_cursor'){9000}else{0});wall_ns=$(if($role-ceq 'stages'){1000}else{0});digest='0';reference_digest='0'})
   }
  }
  $rows.Add([pscustomobject]@{record='mapping';run_id=$m.run_id;kind=$f.kind;sample=$f.sample;point=$f.record;stage='anchors';calls=7;units=0;wall_ns=0;digest='123456';reference_digest='123456'})
 }
 $rows|Export-Csv -LiteralPath (Join-Path $dir 'preparation.csv') -NoTypeInformation
 return @{Directory=$dir;Metadata=$m;Frames=$frames;Intervals=$intervals}
}
$cases=0
$graph=@(Graph);Assert-Phase8NativePreparationGraph -Children $graph -Root 1;$cases++
foreach($case in @('missing-buffer','missing-first-text','order','parent','nested','missing-present','missing-submit')){
 $g=@(Graph)
 switch($case){
  missing-buffer{$g=@($g|Where-Object {$_.row.stage-cne 'table_buffers'})}
  missing-first-text{$g=@($g|Where-Object {$_.row.stage-cnotin @('table_specs','table_buffers','card_specs','card_buffers','text_areas','text_prepare')})}
  order{$a=@($g|Where-Object {$_.row.stage-ceq 'table_specs'})[0];$b=@($g|Where-Object {$_.row.stage-ceq 'table_buffers'})[0];$a.row.stage='table_buffers';$b.row.stage='table_specs'}
  parent{@($g|Where-Object {$_.row.stage-ceq 'parse'})[0].row.parent='1'}
  nested{}
  missing-present{$g=@($g|Where-Object {$_.row.stage-cne 'present'})}
  missing-submit{$g=@($g|Where-Object {$_.row.stage-cne 'queue_submit'})}
 }
 if($case-ceq 'nested'){$g=@(Graph);@($g|Where-Object {$_.row.stage-ceq 'parse'})[0].depth=3}
 Reject {Assert-Phase8NativePreparationGraph -Children $g -Root 1};$cases++
}
$g=@(Graph|Where-Object {$_.row.stage-cnotin @('queue_submit','present')});$retry=@(Graph|Where-Object {$_.row.stage-cnotin @('table_specs','table_buffers','card_specs','card_buffers','text_areas','text_prepare')});foreach($n in $retry){$n.id+=100;if($n.row.parent-cne '1'){$n.row.parent=[string]([int]$n.row.parent+100)}}
Assert-Phase8NativePreparationGraph -Children @($g+$retry) -Root 1;$cases++
foreach($role in @('total','stages')){$request=Good "good-$role" $role;$result=Read-Phase8NativePreparation @request;if($result.mapping_proofs-ne 3-or $result.summary.Count-ne 6){throw 'Preparation positive membership differs'};$cases++}
$request=Good good-indexed;$request.Metadata.preparation='indexed';$path=Join-Path $request.Directory 'preparation.csv';$r=@(Import-Csv $path)
foreach($row in $r){if($row.stage-ceq 'anchor_cursor'){$row.units=128}};$r|Export-Csv $path -NoTypeInformation
$result=Read-Phase8NativePreparation @request
if(@($result.summary|Where-Object {$_.stage-ceq 'anchor_cursor'-and $_.unit-ceq 'line_start_comparisons'}).Count-ne 2){throw 'Preparation comparison units differ'};$cases++
$r[1].units=513;$r|Export-Csv $path -NoTypeInformation;Reject {Read-Phase8NativePreparation @request};$cases++
foreach($case in @('strategy','run','point','stage','missing-work','order','duplicate','missing-reset','mismatch','overflow','counter','work-bound','tail','total-work','map-units','runs-units','zero-calls-time','zero-calls-units','indexed-zero-comparisons','runs-cursor-count','map-widget-count','phase-wall-bound')){
 $request=Good $case;$path=Join-Path $request.Directory 'preparation.csv';$r=@(Import-Csv $path)
 switch($case){
  strategy{$request.Metadata.preparation='unknown'}
  run{$r[0].run_id='b'*32}
  point{$r[0].point='reset'}
  stage{$r[0].stage='unknown'}
  missing-work{$r=$r[1..($r.Count-1)]}
  order{$swap=$r[0];$r[0]=$r[1];$r[1]=$swap}
  duplicate{$r+=,$r[-1]}
  missing-reset{$r=$r[0..($r.Count-2)]}
  mismatch{$r[-1].reference_digest='999'}
  overflow{$r[-1].digest='18446744073709551616'}
  counter{$r[0].calls='NaN'}
  work-bound{$r[0].wall_ns='1000000000'}
  total-work{$request.Metadata.role='total'}
  map-units{$r[0].units='1'}
  runs-units{$r[2].units='1'}
  zero-calls-time{foreach($row in $r|Where-Object record -CEQ work){$row.calls='0';$row.units='0'} }
  zero-calls-units{foreach($row in $r|Where-Object record -CEQ work){$row.calls='0';$row.wall_ns='0'} }
  indexed-zero-comparisons{$request.Metadata.preparation='indexed';foreach($row in $r|Where-Object stage -CEQ anchor_cursor){$row.units='0'}}
  runs-cursor-count{$r[2].calls='7'}
  map-widget-count{foreach($row in $r|Where-Object record -CEQ work){$row.calls='6'}}
  phase-wall-bound{$r[0].wall_ns='6000'}
 }
 $r|Export-Csv -LiteralPath $path -NoTypeInformation
 if($case-ceq 'tail'){[IO.File]::WriteAllText($path,([IO.File]::ReadAllText($path)).TrimEnd("`r","`n"))}
 Reject {Read-Phase8NativePreparation @request};$cases++
}
if($rejectFailures){throw "$rejectFailures Preparation corruptions were accepted"}
Write-Output "PASS: $cases preparation graph/detail cases ($root)"
