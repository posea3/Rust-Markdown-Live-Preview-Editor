. (Join-Path $PSScriptRoot 'phase8-native-refresh-reuse.ps1')
function Get-Phase8NativeFirstRefreshWork {
 @(Get-Phase8NativeRefreshReuseWork)+@('source_prepare','source_reuse','source_release','source_snapshot','source_check','refresh_projection')
}
function Read-Phase8NativeFirstRefresh {
 param([string]$Directory,$Metadata,[object[]]$Frames,[object[]]$Intervals)
 function N($value){$n=0L;if([string]$value-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$value,[ref]$n)){throw 'First-refresh integer differs'};return [decimal]$n}
 if($Metadata.schema-ne 6-or $Metadata.preparation-cne 'indexed'-or $Metadata.anchor_layout-cne 'optimized'-or $Metadata.refresh_reuse-cne 'optimized'-or $Metadata.first_refresh-cnotin @('baseline','optimized')-or $Metadata.action-cnotin @('edit','selection')-or $Metadata.role-cnotin @('stages','total')){throw 'First-refresh schema/policy/action differs'}
 $base=N $Metadata.source_bytes
 $path=Join-Path $Directory preparation.csv
 if((Get-Item -LiteralPath $path).Length-gt 2000000){throw 'First-refresh details exceed bound'}
 $text=[IO.File]::ReadAllText($path)
 if(-not $text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'First-refresh unconfirmed tail'}
 foreach($line in ($text.Replace("`r`n","`n").TrimEnd("`n")-split "`n")){if(($line-split ',').Count-ne 11){throw 'First-refresh columns differ'}}
 $rows=@($text|ConvertFrom-Csv)
 if($rows.Count-eq 0-or $rows.Count-gt 1000-or ($rows[0].PSObject.Properties.Name-join '|')-cne 'record|run_id|kind|sample|point|stage|calls|units|wall_ns|digest|reference_digest'){throw 'First-refresh detail schema differs'}
 $names=@(Get-Phase8NativeFirstRefreshWork);$index=0
 $anchors=[Collections.Generic.List[object]]::new();$extra=[Collections.Generic.List[object]]::new()
 foreach($frame in $Frames){
  if($frame.record-ceq 'frame'){
   $bytes=N $frame.source_bytes
   if($bytes-ne $base+[int]($frame.kind-cne 'startup'-and $Metadata.action-ceq 'edit')){throw 'First-refresh action/source bytes differ'}
   $entries=@{}
   for($i=0;$i-lt $names.Count;$i++){
    if($index-ge $rows.Count){throw 'First-refresh work missing'}
    $r=$rows[$index++];$calls=N $r.calls;$units=N $r.units;$ns=N $r.wall_ns
    if($r.record-cne 'work'-or $r.run_id-cne $Metadata.run_id-or $r.kind-cne $frame.kind-or $r.sample-cne [string]$frame.sample-or $r.point-cne 'frame'-or $r.stage-cne $names[$i]-or $r.digest-cne '0'-or $r.reference_digest-cne '0'-or $calls-gt 1000000){throw 'First-refresh work identity/order differs'}
    if(($calls-eq 0-and ($units-ne 0-or $ns-ne 0))-or ($Metadata.role-ceq 'total'-and ($calls-ne 0-or $units-ne 0-or $ns-ne 0))){throw 'First-refresh zero/total relation differs'}
    if($i-lt 9){$anchors.Add($r);continue}
    if(($i-lt 14-or $i-eq 19)-and $units-ne 0){throw 'First-refresh branch units differ'}
    $entries[$r.stage]=[pscustomobject]@{calls=$calls;units=$units;ns=$ns}
    $extra.Add([pscustomobject]@{fixture=$Metadata.fixture;preparation=$Metadata.preparation;anchor_layout=$Metadata.anchor_layout;refresh_reuse=$Metadata.refresh_reuse;first_refresh=$Metadata.first_refresh;action=$Metadata.action;role=$Metadata.role;kind=$frame.kind;sample=$frame.sample;stage=$r.stage;calls=$calls;units=$units;wall_ms=$ns/1000000;unit=$(if($i-ge 14-and $i-le 18){'source_bytes'}else{'none'})})
   }
   $regions=@($Intervals|Where-Object {$_.kind-ceq $frame.kind-and [string]$_.sample-ceq [string]$frame.sample})
   $live=@($regions|Where-Object stage -CEQ live_refresh|Sort-Object {[long]$_.seq})
   $counts=@{};foreach($region in $regions){if(-not $counts.ContainsKey($region.stage)){$counts[$region.stage]=0};$counts[$region.stage]++}
   $classes=@{
    full=@{calls=$entries.refresh_build.calls+$entries.reservation_rebuild.calls;ns=$entries.refresh_build.ns+$entries.reservation_rebuild.ns;count=0;wall=[decimal]0;children=[decimal]0}
    projection=@{calls=$entries.refresh_projection.calls;ns=$entries.refresh_projection.ns;count=0;wall=[decimal]0;children=[decimal]0}
    overlay=@{calls=$entries.reservation_reuse.calls+$entries.composition_reuse.calls;ns=$entries.reservation_reuse.ns+$entries.composition_reuse.ns;count=0;wall=[decimal]0;children=[decimal]0}
    unchanged=@{calls=$entries.refresh_unchanged.calls;ns=$entries.refresh_unchanged.ns;count=0;wall=[decimal]0;children=[decimal]0}
   }
   $firstClass='';$prepareChildren=[decimal]0
   foreach($parent in $live){
    $children=@($regions|Where-Object {[string]$_.parent-ceq [string]$parent.seq}|Sort-Object {[long]$_.seq})
    $shape=($children.stage)-join ','
    $class=switch -CaseSensitive ($shape){'parse,scan,blocks,delimiters,projection,caret_stops,overlay_build'{'full'} 'projection,caret_stops,overlay_build'{'projection'} 'overlay_build'{'overlay'} ''{'unchanged'} default{throw 'First-refresh live shape differs'}}
    if($firstClass-ceq ''){$firstClass=$class}
    $group=$classes[$class];$group.count++;$group.wall+=N $parent.wall_ns
    foreach($child in $children){$group.children+=N $child.wall_ns;if($child.stage-cin @('parse','scan','blocks','delimiters')){$prepareChildren+=N $child.wall_ns}}
   }
   $calls=[decimal]0;$wall=[decimal]0;$parents=[decimal]0;$children=[decimal]0
   foreach($class in @('full','projection','overlay','unchanged')){
    $g=$classes[$class];$calls+=$g.calls;$wall+=$g.ns;$parents+=$g.wall;$children+=$g.children
    if($g.calls-ne $g.count-or $g.ns-gt $g.wall+1000-or $g.ns+1000-lt $g.children){throw "First-refresh $class parent/child/call bounds differ"}
   }
   if($calls-ne $live.Count-or $wall-gt $parents+1000-or $wall+1000-lt $children-or $entries.reservation_rebuild.calls-ne 0){throw 'First-refresh total branch bounds differ'}
   $full=$classes.full.calls;$project=$classes.projection.calls
   foreach($stage in @('parse','scan','blocks','delimiters','projection','caret_stops','overlay_build')){
    $actual=if($counts.ContainsKey($stage)){$counts[$stage]}else{0}
    $expected=if($stage-cin @('parse','scan','blocks','delimiters')){$full}elseif($stage-ceq 'overlay_build'){$full+$project+$classes.overlay.calls}else{$full+$project}
    if($actual-ne $expected){throw "First-refresh $stage call membership differs"}
   }
   $release=if($Metadata.role-ceq 'total'){0}elseif($Metadata.first_refresh-ceq 'baseline'){$full}elseif($Metadata.action-ceq 'edit'-and $frame.kind-cne 'startup'){1}else{0}
   $sourceCalls=@{source_prepare=$full;source_snapshot=$full;source_reuse=$project;source_check=($full+$project);source_release=$release}
   foreach($name in @('source_prepare','source_snapshot','source_reuse','source_check','source_release')){
    $e=$entries[$name];$expectedBytes=if($name-ceq 'source_release'-and $Metadata.first_refresh-ceq 'optimized'){$base}else{$bytes}
    if($e.calls-ne $sourceCalls[$name]-or $e.units-ne $expectedBytes*$e.calls){throw "First-refresh $name count/input bytes differ"}
   }
   if($entries.source_snapshot.ns-gt $entries.source_prepare.ns+1000-or $entries.source_prepare.ns+1000-lt $prepareChildren+$entries.source_snapshot.ns-or $entries.source_reuse.ns-gt $entries.source_check.ns+1000){throw 'First-refresh preparation/snapshot/reuse nesting differs'}
   $sourceWall=$entries.source_check.ns+$entries.source_prepare.ns
   if($Metadata.first_refresh-ceq 'baseline'){$sourceWall+=$entries.source_release.ns;if($project-ne 0){throw 'First-refresh baseline reused source'}}elseif($entries.source_release.ns-gt $entries.source_check.ns+1000){throw 'First-refresh invalidation release lies outside check'}
   if($sourceWall-gt $classes.full.ns+$classes.projection.ns+1000){throw 'First-refresh source work exceeds frame constructors'}
   # Preparation and release belong to full constructors; reuse belongs to
   # projection-only constructors. A long constructor in the other class must
   # never hide an impossible helper duration. Parser children are already
   # inside preparation; projection/stops/overlay children are disjoint.
   $fullOther=$classes.full.children-$prepareChildren
   $fullSource=$entries.source_prepare.ns+$entries.source_release.ns+$fullOther
   if($Metadata.first_refresh-ceq 'baseline'){$fullSource+=$entries.source_check.ns}
   if($fullSource-gt $classes.full.ns+1000){throw 'First-refresh full source constructor bound differs'}
   if($entries.source_reuse.ns+$classes.projection.children-gt $classes.projection.ns+1000){throw 'First-refresh projection source constructor bound differs'}
   if($Metadata.first_refresh-ceq 'optimized'-and $entries.source_release.ns+$entries.source_reuse.ns-gt $entries.source_check.ns+1000){throw 'First-refresh disjoint release/reuse exceeds source check'}
   if($sourceWall+$fullOther+$classes.projection.children-gt $classes.full.ns+$classes.projection.ns+1000){throw 'First-refresh disjoint source/constructor children exceed parents'}
   if($Metadata.role-ceq 'stages'){
    $expectedFirst=if($Metadata.first_refresh-ceq 'optimized'-and $Metadata.action-ceq 'selection'-and $frame.kind-cne 'startup'){'projection'}else{'full'}
    if($firstClass-cne $expectedFirst-or ($Metadata.first_refresh-ceq 'optimized'-and ($full-ne [int]($expectedFirst-ceq 'full')))){throw 'First-refresh action invalidation/first preparation differs'}
   }
  }
  if($index-ge $rows.Count){throw 'First-refresh mapping/reset missing'}
  $anchors.Add($rows[$index++])
 }
 if($index-ne $rows.Count){throw 'First-refresh trailing/duplicate rows'}
 try{$anchor=Read-Phase8NativeAnchorLayoutRows -Rows $anchors.ToArray() -Metadata $Metadata -Frames $Frames -Intervals $Intervals}catch{throw "First-refresh anchor: $($_.Exception.Message)"}
 $summary=[Collections.Generic.List[object]]::new()
 foreach($r in $anchor.summary){$summary.Add([pscustomobject]@{fixture=$r.fixture;preparation=$r.preparation;anchor_layout=$r.anchor_layout;refresh_reuse=$Metadata.refresh_reuse;first_refresh=$Metadata.first_refresh;action=$Metadata.action;role=$r.role;kind=$r.kind;sample=$r.sample;stage=$r.stage;calls=$r.calls;units=$r.units;wall_ms=$r.wall_ms;unit=$r.unit})}
 foreach($r in $extra){$summary.Add($r)}
 [pscustomobject]@{mapping_proofs=$anchor.mapping_proofs;summary=$summary.ToArray()}
}
