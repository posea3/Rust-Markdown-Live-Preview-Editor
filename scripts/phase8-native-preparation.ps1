function Get-Phase8NativePreparationStages {
 @('display_index','table_specs','table_buffers','card_specs','card_buffers','text_areas','selection_geometry','widget_geometry','image_draws','math_draws','image_batches','caret_geometry','rect_batches')
}
function Assert-Phase8NativePreparationGraph {
 param([object[]]$Children,[long]$Root,[switch]$AllowNoParse,[switch]$AllowUnchangedText)
 $direct=@($Children|Where-Object {$_.row.parent-ceq [string]$Root}|Sort-Object id)
 $graph=($direct|ForEach-Object {$_.row.stage})-join ','
 $prefix='asset_ready,layout_refresh,widget_sync,widget_reservations,(?:layout_refresh,)?accessibility,display_index,'
 $text='table_specs,table_buffers,card_specs,card_buffers,text_areas,text_prepare,'
 $suffix='selection_geometry,widget_geometry,image_draws,math_draws,image_batches,caret_geometry,rect_batches,surface_acquire,'
 $firstText=if($AllowUnchangedText){'(?:'+$text+')?'}else{$text}
 if($graph-cnotmatch ('\A(?:layout_refresh,)*'+$prefix+$firstText+$suffix+'(?:'+$prefix+'(?:'+$text+')?'+$suffix+')*queue_submit,present\z')){throw 'Preparation render stage graph differs'}
 $parsed=0
 foreach($layout in ($direct|Where-Object {$_.row.stage-ceq 'layout_refresh'})){
  $chain=@($Children|Where-Object {$_.row.parent-ceq [string]$layout.id}|Sort-Object id)
  if($chain.Count){if(($chain|ForEach-Object {$_.row.stage})-join ','-cne 'parse,scan,blocks,delimiters,projection,caret_stops'){throw 'Preparation parser child graph differs'};$parsed++}
 }
 foreach($node in $Children){
  if($node.depth-gt 2-or ($node.depth-eq 2-and @($direct|Where-Object {$_.id-eq $node.row.parent-and $_.row.stage-ceq 'layout_refresh'}).Count-ne 1)){throw 'Preparation scope parent/depth differs'}
 }
 if($parsed-eq 0-and -not $AllowNoParse){throw 'Preparation parser membership differs'}
}
function Read-Phase8NativePreparation {
 param([string]$Directory,$Metadata,[object[]]$Frames,[object[]]$Intervals)
 function Number($value){$n=0L;if([string]$value-cnotmatch '^[0-9]+$'-or -not [long]::TryParse([string]$value,[ref]$n)){throw 'Preparation integer differs'};return [decimal]$n}
 function Digest($value){$n=0UL;if([string]$value-cnotmatch '^[0-9]+$'-or -not [ulong]::TryParse([string]$value,[ref]$n)){throw 'Preparation digest differs'};return [string]$value}
 if($Metadata.preparation-cnotin @('legacy','indexed')-or $Metadata.role-cnotin @('total','stages')){throw 'Preparation strategy/role differs'}
 $path=Join-Path $Directory 'preparation.csv'
 if((Get-Item -LiteralPath $path).Length-gt 2000000){throw 'Preparation transcript exceeds bound'}
 $text=[IO.File]::ReadAllText($path)
 if(-not $text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'Preparation transcript has an unconfirmed tail'}
 foreach($line in ($text.Replace("`r`n","`n").TrimEnd("`n")-split "`n")){if(($line-split ',').Count-ne 11){throw 'Preparation column membership differs'}}
 $rows=@($text|ConvertFrom-Csv)
 if($rows.Count-eq 0-or $rows.Count-gt 1000-or ($rows[0].PSObject.Properties.Name-join '|')-cne 'record|run_id|kind|sample|point|stage|calls|units|wall_ns|digest|reference_digest'){throw 'Preparation schema/membership differs'}
 $index=0;$proofs=0;$summary=[Collections.Generic.List[object]]::new()
 foreach($frame in $Frames){
  $entries=@();$sum=[decimal]0
  if($frame.record-ceq 'frame'){
   $root=@($Intervals|Where-Object {$_.parent-eq 0-and $_.kind-ceq $frame.kind-and [string]$_.sample-ceq [string]$frame.sample})
   if($root.Count-ne 1){throw 'Preparation root binding differs'}
   foreach($stage in @('anchor_map','anchor_cursor','anchor_runs')){
    if($index-ge $rows.Count){throw 'Preparation work membership is incomplete'}
    $r=$rows[$index++];$calls=Number $r.calls;$units=Number $r.units;$ns=Number $r.wall_ns
    if($r.record-cne 'work'-or $r.run_id-cne $Metadata.run_id-or $r.kind-cne $frame.kind-or $r.sample-cne [string]$frame.sample-or $r.point-cne 'frame'-or $r.stage-cne $stage-or $r.digest-cne '0'-or $r.reference_digest-cne '0'-or $calls-gt 1000000){throw 'Preparation work identity differs'}
    if($Metadata.role-ceq 'total'-and ($calls-ne 0-or $units-ne 0-or $ns-ne 0)){throw 'Preparation total role contains helper timing'}
    if(($stage-cne 'anchor_cursor'-and $units-ne 0)-or ($calls-eq 0-and ($units-ne 0-or $ns-ne 0))){throw 'Preparation helper zero/unit relation differs'}
    if($stage-ceq 'anchor_cursor'-and $Metadata.preparation-ceq 'indexed'-and ($units-gt $calls*64-or $units-lt $calls)){throw 'Preparation indexed comparison bound differs'}
    $entries+=,[pscustomobject]@{calls=$calls;units=$units;ns=$ns};$sum+=$ns
    $summary.Add([pscustomobject]@{fixture=$Metadata.fixture;preparation=$Metadata.preparation;role=$Metadata.role;kind=$frame.kind;sample=$frame.sample;stage=$stage;calls=$calls;units=$units;wall_ms=$ns/1000000;unit=$(if($stage-ceq 'anchor_cursor'){if($Metadata.preparation-ceq 'legacy'){'prefix_bytes'}else{'line_start_comparisons'}}else{'none'})})
   }
   $phaseWall=[decimal]0
   foreach($phase in $Intervals|Where-Object {$_.parent-eq $root[0].seq-and $_.stage-cin @('table_specs','card_specs','widget_geometry','image_draws','math_draws')}){$phaseWall+=Number $phase.wall_ns}
   if($sum-gt (Number $root[0].wall_ns)+1000-or $sum-gt $phaseWall+1000-or $entries[0].calls-lt $entries[1].calls-or $entries[1].calls-ne $entries[2].calls){throw 'Preparation work wall/call bounds differ'}
  }
  if($index-ge $rows.Count){throw 'Preparation mapping/reset proof is incomplete'}
  $r=$rows[$index++];$actual=Digest $r.digest;$reference=Digest $r.reference_digest
  if($r.record-cne 'mapping'-or $r.run_id-cne $Metadata.run_id-or $r.kind-cne $frame.kind-or $r.sample-cne [string]$frame.sample-or $r.point-cne $frame.record-or $r.stage-cne 'anchors'-or (Number $r.calls)-gt 250000-or (Number $r.units)-ne 0-or (Number $r.wall_ns)-ne 0-or $actual-ceq '0'-or $actual-cne $reference){throw 'Preparation independent mapping identity differs'}
  if($frame.record-ceq 'frame'-and $Metadata.role-ceq 'stages'-and $entries[0].calls-lt (Number $r.calls)){throw 'Preparation helper calls omit witnessed widgets'}
  $proofs++
 }
 if($index-ne $rows.Count){throw 'Preparation trailing/duplicate records differ'}
 return [pscustomobject]@{mapping_proofs=$proofs;summary=$summary.ToArray()}
}
