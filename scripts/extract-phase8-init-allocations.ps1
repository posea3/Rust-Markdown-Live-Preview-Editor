#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'phase8-csv-records.ps1')
$stages=@('tree_nodes','tree_spine','storage_vectors','other','total')
$metrics=@('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
$shapeNames=@('source_bytes','node_bytes','nodes','node_capacity','spine_capacity','link_capacity','cow_capacity','alignment_capacity','heading_capacity')
$rows=@();$shapes=@();$censored=@()
function Number($text,$signed=$false){
 $pattern=if($signed){'^-?[0-9]+$'}else{'^[0-9]+$'}
 $value=0L;if($text-cnotmatch $pattern-or -not [long]::TryParse($text,[ref]$value)){throw 'Invalid constructor allocation number'}
 return $value
}
function Export($data,$name,$columns){
 $path=Join-Path $Directory $name
 if(@($data).Count){$data|Select-Object $columns|Export-Csv $path -NoTypeInformation}else{($columns-join ',')|Set-Content $path}
}
$parents=@(Import-Csv (Join-Path $Directory 'allocation-parse.csv')|Where-Object stage -CEQ 'parser_init')
foreach($process in (Import-Csv (Join-Path $Directory 'processes.csv'))){
 $interrupted=$process.status-in @('timeout','memory_limit','failed')
 $raw=Read-Phase8Csv -LiteralPath (Join-Path $Directory ($process.fixture+'.csv')) -Interrupted $interrupted
 $mode=@($raw.Rows|Where-Object{$_.kind-ceq 'meta-setup'-and $_.stage-ceq 'allocation_detail'})
 $fixtureParents=@($parents|Where-Object fixture -CEQ $process.fixture)
 $transcript=[IO.File]::ReadAllText([IO.Path]::GetFullPath((Join-Path $Directory ($process.fixture+'.stages.log'))))
 if($mode.Count-ne 1-or $mode[0].items-cne '1'){
  $started=@($raw.Rows|Where-Object kind -in @('setup','warmup','sample')).Count-gt 0-or $transcript-match '(?m)^(begin,|(alloc|init)-)'
  if($interrupted-and $mode.Count-eq 0-and $fixtureParents.Count-eq 0-and -not $started){
   # No confirmed mode or constructor exists yet. Preserve earlier fixtures
   # without inventing a call ID or treating a torn setup row as completed.
   $censored+=[pscustomobject]@{fixture=$process.fixture;kind='setup';sample='';phase='setup';call='';reason=('unidentified_setup_'+$process.status)}
   continue
  }
  throw 'Constructor extraction requires detailed allocation mode'
 }
 $expected=@{};foreach($parent in $fixtureParents){
  if($expected.ContainsKey($parent.call)){throw 'Duplicate parent constructor identity'}
  $expected[$parent.call]=$parent
 }
 $frames=@{};$active=$null;$parseCall=$null
 if($transcript.Length-gt 0-and -not $transcript.EndsWith("`n",[StringComparison]::Ordinal)-and -not $interrupted){throw 'Unconfirmed constructor transcript tail in completed process'}
 $lines=@($transcript-split '\r?\n');$last=$lines.Count-1
 while($last-ge 0-and $lines[$last]-eq ''){$last--}
 for($index=0;$index-le $last;$index++){
  $line=$lines[$index];$p=$line-split ','
  if($p[0]-ceq 'alloc-begin'){$parseCall=$p[1];continue}
  if($p[0]-ceq 'alloc-end'){$parseCall=$null;continue}
  if(-not $line.StartsWith('init-',[StringComparison]::Ordinal)){continue}
  if($null-eq $parseCall){throw 'Constructor record outside parent allocation frame'}
  $tail=$interrupted-and $index-eq $last-and -not $transcript.EndsWith("`n",[StringComparison]::Ordinal)
  if($tail){
   $token=if($null-eq $active-or $active.rows.Count-lt 5){'init-metric'}elseif($null-eq $active.shape){'init-shape'}else{'init-end'}
   if(-not $token.StartsWith($p[0],[StringComparison]::Ordinal)-or ($p.Count-gt 1-and $p[0]-cne $token)){throw 'Malformed constructor tail'}
   $limit=switch($token){'init-metric'{9}'init-shape'{11}'init-end'{3}}
   if($p.Count-gt $limit){throw 'Oversized constructor tail'}
   for($field=1;$field-lt $p.Count;$field++){
    $partial=$field-eq $p.Count-1
    $literal=if($field-eq 1){[string]$parseCall}elseif($field-eq 2-and $token-eq 'init-metric'){if($null-eq $active){'tree_nodes'}else{$stages[$active.rows.Count]}}elseif($token-eq 'init-end'){'complete'}else{$null}
    if($null-ne $literal){if(($partial-and -not $literal.StartsWith($p[$field],[StringComparison]::Ordinal))-or (-not $partial-and $literal-cne $p[$field])){throw 'Constructor tail identity/order differs'}}
    else{
     $signed=$token-eq 'init-metric'-and $field-eq 8
     $pattern=if($signed){if($partial){'^-?[0-9]*$'}else{'^-?[0-9]+$'}}else{if($partial){'^[0-9]*$'}else{'^[0-9]+$'}}
     if($p[$field]-cnotmatch $pattern){throw 'Malformed constructor tail number'}
     if($p[$field]-notin @('','-')){$null=Number $p[$field] $signed}
    }
   }
   continue
  }
  if($p.Count-lt 2){throw 'Malformed constructor record'}
  $null=Number $p[1];$call=$p[1]
  if($call-cne $parseCall){throw 'Constructor call differs from active parent'}
  if(-not $expected.ContainsKey($call)){throw 'Orphan constructor identity'}
  if($p[0]-ceq 'init-metric'){
   if($null-eq $active){
    if($frames.ContainsKey($call)){throw 'Duplicate constructor frame'}
    $active=@{call=$call;rows=@();shape=$null;ended=$false};$frames[$call]=$active
   }
   if($active.call-cne $call-or $active.rows.Count-ge 5-or $p.Count-ne 9-or $p[2]-cne $stages[$active.rows.Count]){throw 'Missing/reordered constructor metric'}
   $parent=$expected[$call]
   $row=[ordered]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$call;stage=$p[2];complete=$false}
   for($n=0;$n-lt 6;$n++){$row[$metrics[$n]]=Number $p[$n+3] ($n-eq 5)}
   $record=[pscustomobject]$row;$active.rows+=@($record);$rows+=@($record);continue
  }
  if($null-eq $active-or $active.call-cne $call-or $active.rows.Count-ne 5){throw 'Constructor shape/end without complete metrics'}
  if($p[0]-ceq 'init-shape'){
   if($null-ne $active.shape-or $p.Count-ne 11){throw 'Malformed constructor shape'}
   $parent=$expected[$call];$shape=[ordered]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$call;complete=$false}
   for($n=0;$n-lt 9;$n++){$shape[$shapeNames[$n]]=Number $p[$n+2]}
   if($shape.node_bytes-lt 1-or $shape.nodes-lt 1-or $shape.node_capacity-lt $shape.nodes){throw 'Impossible constructor capacity'}
   $active.shape=[pscustomobject]$shape;$shapes+=@($active.shape);continue
  }
  if($p[0]-cne 'init-end'-or $p.Count-ne 3-or $p[2]-cne 'complete'-or $null-eq $active.shape){throw 'Malformed constructor end'}
  foreach($metric in $metrics){
   $sum=[decimal]0;foreach($row in $active.rows[0..3]){$sum+=[decimal]$row.$metric}
   if($sum-ne [decimal]$active.rows[4].$metric-or $sum-ne [decimal]$expected[$call].$metric){throw 'Constructor counters do not partition enclosing parser_init'}
  }
  $active.ended=$true;$active=$null
 }
 foreach($call in $expected.Keys){
  $parent=$expected[$call];$frame=$frames[$call]
  $complete=$null-ne $frame-and $frame.ended-and $parent.complete-ceq 'True'
  if($parent.complete-ceq 'True'-and -not $complete){throw 'Completed parse missing confirmed constructor attribution'}
  if(-not $complete-and -not $interrupted){throw 'Incomplete constructor in completed process'}
  if($complete){foreach($row in $frame.rows){$row.complete=$true};$frame.shape.complete=$true}
  else{$censored+=[pscustomobject]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$call;reason=$process.status}}
 }
}
$summary=@(foreach($group in ($rows|Where-Object{$_.complete-and $_.kind-ceq 'sample'}|Group-Object fixture,phase,stage)){
 foreach($metric in $metrics){
  $values=@($group.Group|ForEach-Object{[long]$_.$metric}|Sort-Object);$count=$values.Count
  $median=if($count%2){[decimal]$values[[int][math]::Floor($count/2)]}else{([decimal]$values[$count/2-1]+[decimal]$values[$count/2])/2}
  $first=$group.Group[0]
  [pscustomobject]@{fixture=$first.fixture;phase=$first.phase;stage=$first.stage;metric=$metric;completed_samples=$count;min=$values[0];median=$median;max=$values[-1]}
 }
})
Export $rows 'init-allocations.csv' (@('fixture','kind','sample','phase','call','stage','complete')+$metrics)
Export $shapes 'init-shape.csv' (@('fixture','kind','sample','phase','call','complete')+$shapeNames)
Export $censored 'init-censored.csv' @('fixture','kind','sample','phase','call','reason')
Export $summary 'init-summary.csv' @('fixture','phase','stage','metric','completed_samples','min','median','max')
Write-Output "Constructor allocation extraction: $($rows.Count) metrics, $($shapes.Count) shapes, $($censored.Count) censored calls"
