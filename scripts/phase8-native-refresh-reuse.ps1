. (Join-Path $PSScriptRoot 'phase8-native-anchor-layout.ps1')
function Get-Phase8NativeRefreshReuseWork {
 @(Get-Phase8NativeAnchorLayoutWork)+@('refresh_build','reservation_rebuild','reservation_reuse','composition_reuse','refresh_unchanged')
}
function Read-Phase8NativeRefreshReuse {
 param([string]$Directory,$Metadata,[object[]]$Frames,[object[]]$Intervals)
 function N($value){$n=0L;if([string]$value-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$value,[ref]$n)){throw 'Refresh integer differs'};return [decimal]$n}
 if($Metadata.schema-ne 5-or $Metadata.preparation-cne 'indexed'-or $Metadata.anchor_layout-cne 'optimized'-or $Metadata.refresh_reuse-cnotin @('baseline','optimized')-or $Metadata.role-cnotin @('total','stages')){throw 'Refresh policy/schema differs'}
 $path=Join-Path $Directory preparation.csv
 if((Get-Item -LiteralPath $path).Length-gt 2000000){throw 'Refresh details exceed bound'}
 $text=[IO.File]::ReadAllText($path)
 if(-not $text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'Refresh unconfirmed details tail'}
 foreach($line in ($text.Replace("`r`n","`n").TrimEnd("`n")-split "`n")){if(($line-split ',').Count-ne 11){throw 'Refresh detail columns differ'}}
 $rows=@($text|ConvertFrom-Csv)
 if($rows.Count-eq 0-or $rows.Count-gt 1000-or ($rows[0].PSObject.Properties.Name-join '|')-cne 'record|run_id|kind|sample|point|stage|calls|units|wall_ns|digest|reference_digest'){throw 'Refresh detail schema differs'}
 $names=@(Get-Phase8NativeRefreshReuseWork);$index=0
 $anchorRows=[Collections.Generic.List[object]]::new();$extra=[Collections.Generic.List[object]]::new()
 foreach($frame in $Frames){
  if($frame.record-ceq 'frame'){
   $branches=[Collections.Generic.List[object]]::new()
   for($i=0;$i-lt $names.Count;$i++){
    if($index-ge $rows.Count){throw 'Refresh work missing'}
    $r=$rows[$index++];$calls=N $r.calls;$units=N $r.units;$ns=N $r.wall_ns
    if($r.record-cne 'work'-or $r.run_id-cne $Metadata.run_id-or $r.kind-cne $frame.kind-or $r.sample-cne [string]$frame.sample-or $r.point-cne 'frame'-or $r.stage-cne $names[$i]-or $r.digest-cne '0'-or $r.reference_digest-cne '0'-or $calls-gt 1000000){throw 'Refresh work identity/order differs'}
    if($Metadata.role-ceq 'total'-and ($calls-ne 0-or $units-ne 0-or $ns-ne 0)){throw 'Refresh total contains helper work'}
    if($calls-eq 0-and ($units-ne 0-or $ns-ne 0)){throw 'Refresh empty work relation differs'}
    if($i-lt 9){$anchorRows.Add($r);continue}
    if($units-ne 0){throw 'Refresh branch units must be zero'}
    $branches.Add([pscustomobject]@{calls=$calls;ns=$ns})
    $extra.Add([pscustomobject]@{fixture=$Metadata.fixture;preparation=$Metadata.preparation;anchor_layout=$Metadata.anchor_layout;refresh_reuse=$Metadata.refresh_reuse;role=$Metadata.role;kind=$frame.kind;sample=$frame.sample;stage=$r.stage;calls=$calls;units=$units;wall_ms=$ns/1000000;unit='none'})
   }
   $regions=@($Intervals|Where-Object {$_.kind-ceq $frame.kind-and [string]$_.sample-ceq [string]$frame.sample})
   $counts=@{};$liveWall=[decimal]0;$childWall=[decimal]0
   $liveParents=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
   foreach($region in $regions){$stage=[string]$region.stage;if(-not $counts.ContainsKey($stage)){$counts[$stage]=0};$counts[$stage]++;if($stage-ceq 'live_refresh'){$liveWall+=N $region.wall_ns;$null=$liveParents.Add([string]$region.seq)}}
   foreach($region in $regions){if($liveParents.Contains([string]$region.parent)){$childWall+=N $region.wall_ns}}
   $calls=[decimal]0;$wall=[decimal]0;foreach($b in $branches){$calls+=$b.calls;$wall+=$b.ns}
   $lives=if($counts.ContainsKey('live_refresh')){$counts.live_refresh}else{0}
   if($calls-ne $lives-or $wall-gt $liveWall+1000-or $wall+1000-lt $childWall){throw 'Refresh branch membership/live-parent/child wall differs'}
   # Distinct live shapes identify the eligible parents of these deferred
   # helpers. A sum across all shapes lets a too-short build cancel an
   # impossible reuse/unchanged duration in another parent.
   $classes=@{
    build=@{calls=$branches[0].calls+$branches[1].calls;ns=$branches[0].ns+$branches[1].ns;count=0;wall=[decimal]0;children=[decimal]0}
    reuse=@{calls=$branches[2].calls+$branches[3].calls;ns=$branches[2].ns+$branches[3].ns;count=0;wall=[decimal]0;children=[decimal]0}
    unchanged=@{calls=$branches[4].calls;ns=$branches[4].ns;count=0;wall=[decimal]0;children=[decimal]0}
   }
   foreach($live in $regions|Where-Object {$_.stage-ceq 'live_refresh'}){
    $direct=@($regions|Where-Object {[string]$_.parent-ceq [string]$live.seq})
    $class=if(@($direct|Where-Object {$_.stage-ceq 'parse'}).Count){'build'}elseif(@($direct|Where-Object {$_.stage-ceq 'overlay_build'}).Count){'reuse'}else{'unchanged'}
    $group=$classes[$class];$group.count++;$group.wall+=N $live.wall_ns
    foreach($child in $direct){$group.children+=N $child.wall_ns}
   }
   foreach($class in @('build','reuse','unchanged')){
    $group=$classes[$class]
    if($group.calls-ne $group.count-or $group.ns-gt $group.wall+1000-or $group.ns+1000-lt $group.children){throw "Refresh $class class parent/child wall or calls differ"}
   }
   $builds=$branches[0].calls+$branches[1].calls
   foreach($stage in @('parse','scan','blocks','delimiters','projection','caret_stops')){$actual=if($counts.ContainsKey($stage)){$counts[$stage]}else{0};if($actual-ne $builds){throw 'Refresh parser/build call membership differs'}}
   $overlays=if($counts.ContainsKey('overlay_build')){$counts.overlay_build}else{0}
   if($overlays-ne $builds+$branches[2].calls+$branches[3].calls){throw 'Refresh overlay call membership differs'}
   if(($Metadata.refresh_reuse-ceq 'baseline'-and $branches[2].calls-ne 0)-or ($Metadata.refresh_reuse-ceq 'optimized'-and $branches[1].calls-ne 0)){throw 'Refresh branch contradicts policy'}
  }
  if($index-ge $rows.Count){throw 'Refresh mapping/reset missing'}
  $anchorRows.Add($rows[$index++])
 }
 if($index-ne $rows.Count){throw 'Refresh trailing/duplicate details'}
 try{$anchor=Read-Phase8NativeAnchorLayoutRows -Rows $anchorRows.ToArray() -Metadata $Metadata -Frames $Frames -Intervals $Intervals}catch{throw "Refresh anchor work: $($_.Exception.Message)"}
 $summary=[Collections.Generic.List[object]]::new()
 foreach($r in $anchor.summary){$summary.Add([pscustomobject]@{fixture=$r.fixture;preparation=$r.preparation;anchor_layout=$r.anchor_layout;refresh_reuse=$Metadata.refresh_reuse;role=$r.role;kind=$r.kind;sample=$r.sample;stage=$r.stage;calls=$r.calls;units=$r.units;wall_ms=$r.wall_ms;unit=$r.unit})}
 foreach($r in $extra){$summary.Add($r)}
 [pscustomobject]@{mapping_proofs=$anchor.mapping_proofs;summary=$summary.ToArray()}
}
