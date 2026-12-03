. (Join-Path $PSScriptRoot 'phase8-native-preparation.ps1')
function Get-Phase8NativeAnchorLayoutStages {
 @('live_refresh','reflow_before','display_copy','buffer_update','reflow_after','caret_map','layout_shape','viewport_restore','caret_visibility','caret_geometry_refresh','ime_area','overlay_build','overlay_match','overlay_splice','reservation_collect','reservation_commit')
}
function Get-Phase8NativeAnchorLayoutWork {
 @('anchor_map','anchor_cursor','anchor_runs','map_check','map_endpoint','map_reservation','map_composition','reservation_source','overlay_lookup')
}
function Get-Phase8NativeAnchorLifetime {
 param($Metadata,$Process,[string]$StartedUtc)
 $creation=0L;$exit=0L;$thread=0L
 if([string]$Metadata.process_creation_100ns-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$Metadata.process_creation_100ns,[ref]$creation)-or [string]$Process.process_exit_100ns-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$Process.process_exit_100ns,[ref]$exit)-or [string]$Metadata.thread_creation_100ns-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$Metadata.thread_creation_100ns,[ref]$thread)-or $creation-le 0-or $exit-le $creation-or $thread-lt $creation-or $thread-ge $exit){throw 'Anchor owned process/thread lifetime differs'}
 $start=[DateTimeOffset]::Parse($StartedUtc,[Globalization.CultureInfo]::InvariantCulture)
 $created=[DateTimeOffset]::FromFileTime($creation);$exited=[DateTimeOffset]::FromFileTime($exit)
 if($created-lt $start){throw 'Anchor process predates capture'}
 return [pscustomobject]@{creation=$created;exit=$exited;lifetime_ms=([decimal]$exit-$creation)/10000;thread_lifetime_ms=([decimal]$exit-$thread)/10000}
}
function Assert-Phase8NativeAnchorObserverSpan {
 param([object[]]$Rows,[decimal]$Frequency,[decimal]$ElapsedMs,$Lifetime)
 $first=0L;$last=0L
 if($Rows.Count-lt 2-or $Frequency-le 0-or $ElapsedMs-le 0-or $Lifetime.lifetime_ms-le 0-or $Lifetime.thread_lifetime_ms-le 0-or [string]$Rows[0].observer_tick-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$Rows[0].observer_tick,[ref]$first)-or [string]$Rows[-1].observer_tick-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$Rows[-1].observer_tick,[ref]$last)-or $last-lt $first){throw 'Anchor observer span endpoints differ'}
 $span=([decimal]$last-$first)*1000/$Frequency
 # Endpoint-bracketing and FILETIME/Stopwatch duration comparison use the same
 # documented31.25ms allowance as counter interpretation. No absolute epoch mix.
 if($span-gt $ElapsedMs+[decimal]'31.25'-or $span-gt $Lifetime.lifetime_ms+[decimal]'31.25'-or $span-gt $Lifetime.thread_lifetime_ms+[decimal]'31.25'){throw 'Anchor observer span exceeds owned lifetime/elapsed bounds'}
}
function Assert-Phase8NativeAnchorLayoutGraph {
 param([object[]]$Children,[long]$Root,[switch]$AllowProjectionOnly,[switch]$AllowUnchangedText)
 $direct=@($Children|Where-Object {$_.row.parent-ceq [string]$Root}|Sort-Object id)
 $projected=[Collections.Generic.List[object]]::new();foreach($n in $direct){$projected.Add($n)}
 $nodes=@{};foreach($n in $Children){$nodes[[string]$n.id]=$n}
 foreach($n in $direct){
  $chain=@($Children|Where-Object {$_.row.parent-ceq [string]$n.id}|Sort-Object id)
  $names=($chain|ForEach-Object {$_.row.stage})-join ','
  if($n.row.stage-ceq 'layout_refresh'){
   if($names-cnotmatch '\Alive_refresh,(?:reflow_before,)?display_copy,(?:buffer_update,)?(?:reflow_after,)?caret_map,(?:layout_shape,)?(?:viewport_restore,)?(?:caret_visibility,)?caret_geometry_refresh,ime_area\z'){throw 'Anchor layout child graph differs'}
   $live=$chain[0];$inner=@($Children|Where-Object {$_.row.parent-ceq [string]$live.id}|Sort-Object id);$innerNames=($inner|ForEach-Object {$_.row.stage})-join ','
   $livePattern=if($AllowProjectionOnly){'\A(?:(?:(?:parse,scan,blocks,delimiters,)?projection,caret_stops,)?overlay_build)?\z'}else{'\A(?:(?:parse,scan,blocks,delimiters,projection,caret_stops,)?overlay_build)?\z'}
   if($innerNames-cnotmatch $livePattern){throw 'Anchor live refresh graph differs'}
   if($innerNames.StartsWith('parse,',[StringComparison]::Ordinal)){foreach($parse in $inner|Where-Object {$_.row.stage-cne 'overlay_build'}){$projected.Add([pscustomobject]@{id=$parse.id;depth=2;row=[pscustomobject]@{parent=[string]$n.id;stage=$parse.row.stage}})}}
   foreach($overlay in $inner|Where-Object {$_.row.stage-ceq 'overlay_build'}){
    $steps=@($Children|Where-Object {$_.row.parent-ceq [string]$overlay.id}|Sort-Object id)
    if(($steps|ForEach-Object {$_.row.stage})-join ','-cne 'overlay_match,overlay_splice'){throw 'Anchor overlay child graph differs'}
   }
  }elseif($n.row.stage-ceq 'widget_reservations'){
   if($names-cne 'reservation_collect,reservation_commit'){throw 'Anchor reservation collection graph differs'}
  }elseif($chain.Count){throw 'Anchor unexpected nested render child'}
 }
 foreach($n in $Children){
  if($n.depth-eq 1){continue}
  $parent=$nodes[[string]$n.row.parent]
  $valid=$null-ne $parent-and (
   ($n.depth-eq 2-and $parent.depth-eq 1-and $parent.row.stage-cin @('layout_refresh','widget_reservations'))-or
   ($n.depth-eq 3-and $parent.depth-eq 2-and $parent.row.stage-ceq 'live_refresh')-or
   ($n.depth-eq 4-and $parent.depth-eq 3-and $parent.row.stage-ceq 'overlay_build'))
  if(-not $valid){throw 'Anchor scope parent/depth differs'}
 }
 try{Assert-Phase8NativePreparationGraph -Children $projected.ToArray() -Root $Root -AllowNoParse:$AllowProjectionOnly -AllowUnchangedText:$AllowUnchangedText}catch{throw "Anchor outer render graph: $($_.Exception.Message)"}
}
function Read-Phase8NativeAnchorLayout {
 param([string]$Directory,$Metadata,[object[]]$Frames,[object[]]$Intervals)
 if($Metadata.schema-ne 4-or $Metadata.preparation-cne 'indexed'-or $Metadata.anchor_layout-cnotin @('baseline','optimized')-or $Metadata.role-cnotin @('stages','total')){throw 'Anchor policy/schema differs'}
 $path=Join-Path $Directory preparation.csv
 if((Get-Item -LiteralPath $path).Length-gt 2000000){throw 'Anchor details exceed bound'}
 $text=[IO.File]::ReadAllText($path);if(-not $text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'Anchor unconfirmed details tail'}
 foreach($line in ($text.Replace("`r`n","`n").TrimEnd("`n")-split "`n")){if(($line-split ',').Count-ne 11){throw 'Anchor detail columns differ'}}
 $rows=@($text|ConvertFrom-Csv)
 if($rows.Count-eq 0-or $rows.Count-gt 1000-or ($rows[0].PSObject.Properties.Name-join '|')-cne 'record|run_id|kind|sample|point|stage|calls|units|wall_ns|digest|reference_digest'){throw 'Anchor detail schema differs'}
 return Read-Phase8NativeAnchorLayoutRows -Rows $rows -Metadata $Metadata -Frames $Frames -Intervals $Intervals
}
# Protocol-specific file readers validate their full wire/schema before selecting
# the original nine groups for this shared work/mapping validator.
function Read-Phase8NativeAnchorLayoutRows {
 param([object[]]$Rows,$Metadata,[object[]]$Frames,[object[]]$Intervals)
 function N($value){$n=0L;if([string]$value-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$value,[ref]$n)){throw 'Anchor integer differs'};return [decimal]$n}
 function D($value){$n=0UL;if([string]$value-cnotmatch '^[0-9]+$'-or -not [ulong]::TryParse([string]$value,[ref]$n)){throw 'Anchor digest differs'};return [string]$value}
 $names=@(Get-Phase8NativeAnchorLayoutWork);$index=0;$proofs=0;$summary=[Collections.Generic.List[object]]::new()
 foreach($frame in $Frames){
  $entries=@()
  if($frame.record-ceq 'frame'){
   $roots=@($Intervals|Where-Object {$_.parent-eq 0-and $_.kind-ceq $frame.kind-and [string]$_.sample-ceq [string]$frame.sample})
   if($roots.Count-ne 1){throw 'Anchor detail root binding differs'}
   $regions=@($Intervals|Where-Object {$_.kind-ceq $frame.kind-and [string]$_.sample-ceq [string]$frame.sample})
   foreach($stage in $names){
    if($index-ge $rows.Count){throw 'Anchor work record missing'}
    $r=$rows[$index++];$calls=N $r.calls;$units=N $r.units;$ns=N $r.wall_ns
    if($r.record-cne 'work'-or $r.run_id-cne $Metadata.run_id-or $r.kind-cne $frame.kind-or $r.sample-cne [string]$frame.sample-or $r.point-cne 'frame'-or $r.stage-cne $stage-or $r.digest-cne '0'-or $r.reference_digest-cne '0'-or $calls-gt 1000000){throw 'Anchor work identity differs'}
    if($Metadata.role-ceq 'total'-and ($calls-ne 0-or $units-ne 0-or $ns-ne 0)){throw 'Anchor total role contains work'}
    if($calls-eq 0-and ($units-ne 0-or $ns-ne 0)){throw 'Anchor empty work relation differs'}
    if($stage-cin @('anchor_map','anchor_runs','map_endpoint','map_composition')-and $units-ne 0){throw 'Anchor unitless work differs'}
    if($stage-ceq 'anchor_cursor'-and ($units-lt $calls-or $units-gt $calls*64)){throw 'Anchor cursor comparison bound differs'}
    if($stage-cin @('map_check','map_reservation')-and $units-gt $calls*250000){throw 'Anchor reservation request bound differs'}
    if($stage-ceq 'reservation_source'-and $units-ne $calls*(N $frame.source_bytes)){throw 'Anchor source byte work differs'}
    $entries+=,[pscustomobject]@{calls=$calls;units=$units;ns=$ns}
    $unit=switch($stage){anchor_cursor{'line_start_comparisons'} map_check{'reservation_items_presented'} map_reservation{'overlay_entries_presented'} reservation_source{'source_bytes_flattened'} overlay_lookup{if($Metadata.anchor_layout-ceq 'baseline'){'widget_candidates_visited'}else{'index_visits_and_lookups'}} default{'none'}}
    $summary.Add([pscustomobject]@{fixture=$Metadata.fixture;preparation=$Metadata.preparation;anchor_layout=$Metadata.anchor_layout;role=$Metadata.role;kind=$frame.kind;sample=$frame.sample;stage=$stage;calls=$calls;units=$units;wall_ms=$ns/1000000;unit=$unit})
   }
   $primary=$entries[0].ns+$entries[1].ns+$entries[2].ns;$children=$entries[3].ns+$entries[4].ns+$entries[5].ns+$entries[6].ns
   $renderWall=[decimal]0;$sourceWall=[decimal]0;$overlayWall=[decimal]0;$collects=0;$overlays=0
   foreach($region in $regions){
    if($region.stage-cin @('table_specs','card_specs','widget_geometry','image_draws','math_draws')){$renderWall+=N $region.wall_ns}
    if($region.stage-ceq 'reservation_collect'){$sourceWall+=N $region.wall_ns;$collects++}
    if($region.stage-ceq 'overlay_match'){$overlayWall+=N $region.wall_ns;$overlays++}
   }
   if($primary-gt (N $roots[0].wall_ns)+1000-or $primary-gt $renderWall+1000-or $children-gt $entries[0].ns+1000-or $entries[7].ns-gt $sourceWall+1000-or $entries[8].ns-gt $overlayWall+1000){throw 'Anchor grouped work wall bound differs'}
   if($entries[0].calls-lt $entries[1].calls-or $entries[1].calls-ne $entries[2].calls-or $entries[3].calls-ne $entries[0].calls-or $entries[4].calls-gt $entries[3].calls-or $entries[5].calls-gt $entries[4].calls-or $entries[6].calls-gt $entries[5].calls-or $entries[6].calls-lt $entries[1].calls){throw 'Anchor map child call relation differs'}
   if($Metadata.role-ceq 'stages'-and $entries[8].calls-ne $overlays){throw 'Anchor overlay work membership differs'}
   if($Metadata.anchor_layout-ceq 'optimized'-and $entries[7].calls-gt $collects){throw 'Anchor source cache operation lifetime differs'}
   $lookupBound=if($Metadata.anchor_layout-ceq 'baseline'){[decimal]250000*250000}else{500000}
   if($entries[8].units-gt $entries[8].calls*$lookupBound){throw 'Anchor overlay lookup bound differs'}
  }
  if($index-ge $rows.Count){throw 'Anchor mapping/reset proof missing'}
  $r=$rows[$index++];$actual=D $r.digest;$reference=D $r.reference_digest
  if($r.record-cne 'mapping'-or $r.run_id-cne $Metadata.run_id-or $r.kind-cne $frame.kind-or $r.sample-cne [string]$frame.sample-or $r.point-cne $frame.record-or $r.stage-cne 'anchors'-or (N $r.calls)-gt 250000-or (N $r.units)-ne 0-or (N $r.wall_ns)-ne 0-or $actual-ceq '0'-or $actual-cne $reference){throw 'Anchor mapping proof identity differs'}
  if($frame.record-ceq 'frame'-and $Metadata.role-ceq 'stages'-and $entries[0].calls-lt (N $r.calls)){throw 'Anchor render calls omit witnessed widgets'}
  $proofs++
 }
 if($index-ne $rows.Count){throw 'Anchor trailing/duplicate details'}
 return [pscustomobject]@{mapping_proofs=$proofs;summary=$summary.ToArray()}
}
