#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'phase8-csv-records.ps1')
$stages=@('children','node_payload','builder_stack','metadata_strings','other','total')
$metrics=@('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
$shapeNames=@('paragraphs','paragraph_one','paragraph_two','paragraph_many','paragraph_slots','list_items','list_one','list_two','list_slots')
$rows=@();$shapes=@();$censored=@()
function Number($text,$signed=$false){
 $pattern=if($signed){'^-?[0-9]+$'}else{'^[0-9]+$'}
 $value=0L;if($text-cnotmatch $pattern-or -not [long]::TryParse($text,[ref]$value)){throw 'Invalid builder allocation number'}
 return $value
}
function Export($data,$name,$columns){
 $path=Join-Path $Directory $name
 if(@($data).Count){$data|Select-Object $columns|Export-Csv $path -NoTypeInformation}else{($columns-join ',')|Set-Content $path}
}
$parents=@(Import-Csv (Join-Path $Directory 'allocation-parse.csv')|Where-Object stage -CEQ 'syntax_and_parser_drop')
$pendingParents=if(Test-Path (Join-Path $Directory 'allocation-censored.csv')){@(Import-Csv (Join-Path $Directory 'allocation-censored.csv')|Where-Object{$_.scope-ceq 'parse'-and $_.call-ne ''})}else{@()}
foreach($process in (Import-Csv (Join-Path $Directory 'processes.csv'))){
 $interrupted=$process.status-in @('timeout','memory_limit','failed')
 $raw=Read-Phase8Csv -LiteralPath (Join-Path $Directory ($process.fixture+'.csv')) -Interrupted $interrupted
 $mode=@($raw.Rows|Where-Object{$_.kind-ceq 'meta-setup'-and $_.stage-ceq 'allocation_detail'})
 $fixtureParents=@($parents|Where-Object fixture -CEQ $process.fixture)
 $transcript=[IO.File]::ReadAllText([IO.Path]::GetFullPath((Join-Path $Directory ($process.fixture+'.stages.log'))))
 if($mode.Count-ne 1-or $mode[0].items-cne '1'){
  $started=@($raw.Rows|Where-Object kind -in @('setup','warmup','sample')).Count-gt 0-or $transcript-match '(?m)^(begin,|(alloc|init|ownership|builder)-)'
  if($interrupted-and $mode.Count-eq 0-and $fixtureParents.Count-eq 0-and -not $started){
   # No confirmed mode or builder exists yet. Preserve earlier fixtures
   # without inventing a call ID or treating a torn setup row as completed.
   $censored+=[pscustomobject]@{fixture=$process.fixture;kind='setup';sample='';phase='setup';call='';reason=('unidentified_setup_'+$process.status)}
   continue
  }
  throw 'Builder extraction requires detailed allocation mode'
 }
 $expected=@{};foreach($parent in $fixtureParents){
  if($expected.ContainsKey($parent.call)){throw 'Duplicate parent builder identity'}
  $parent|Add-Member -NotePropertyName known -NotePropertyValue $true;$expected[$parent.call]=$parent
 }
  foreach($parent in $pendingParents|Where-Object fixture -CEQ $process.fixture){
  if(-not $expected.ContainsKey($parent.call)){$expected[$parent.call]=[pscustomobject]@{fixture=$parent.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$parent.call;complete='False';known=$false}}
 } $frames=@{};$active=$null;$parseCall=$null;$numericSeen=@{}
 if($transcript.Length-gt 0-and -not $transcript.EndsWith("`n",[StringComparison]::Ordinal)-and -not $interrupted){throw 'Unconfirmed builder transcript tail in completed process'}
 $lines=@($transcript-split '\r?\n');$last=$lines.Count-1
 while($last-ge 0-and $lines[$last]-eq ''){$last--}
 for($index=0;$index-le $last;$index++){
  $line=$lines[$index];if($interrupted-and $index-eq $last-and -not $transcript.EndsWith("`n",[StringComparison]::Ordinal)-and $line.EndsWith("`r",[StringComparison]::Ordinal)){$line=$line.Substring(0,$line.Length-1)};$p=$line-split ','
  $tail=$interrupted-and $index-eq $last-and -not $transcript.EndsWith("`n",[StringComparison]::Ordinal)
  if($p[0]-ceq 'alloc-begin'){$parseCall=$p[1];continue}
  if($p[0]-ceq 'alloc-end'){$parseCall=$null;continue}
  if($p[0]-ceq 'alloc-metric'-and $p.Count-ge 3-and $p[2]-ceq 'syntax_and_parser_drop'-and -not $tail){
   if($p.Count-ne 9-or $null-eq $parseCall-or $p[1]-cne $parseCall-or -not $expected.ContainsKey($parseCall)-or -not $expected[$parseCall].known-or $numericSeen.ContainsKey($parseCall)){throw 'Missing/duplicate numeric builder parent at transcript position'}
   for($n=0;$n-lt 6;$n++){$value=Number $p[$n+3] ($n-eq 5);if($value-ne (Number $expected[$parseCall].($metrics[$n]) ($n-eq 5))){throw 'Numeric builder parent differs from allocation table'}}
   $numericSeen[$parseCall]=$true;continue
  }
  $prefix=$tail-and $p.Count-eq 1-and $p[0].Length-gt 0-and 'builder-'.StartsWith($p[0],[StringComparison]::Ordinal)
  if(-not $line.StartsWith('builder-',[StringComparison]::Ordinal)-and -not $prefix){continue}
  if($null-eq $parseCall){throw 'Builder record outside parent allocation frame'}
  if(-not $numericSeen.ContainsKey($parseCall)){throw 'Builder record precedes numeric parent'}
  if($frames.ContainsKey($parseCall)-and $frames[$parseCall].ended){throw 'Builder record follows completed frame'}
  if($tail){
   $token=if($null-eq $active-or $active.rows.Count-lt 6){'builder-metric'}elseif($null-eq $active.shape){'builder-shape'}else{'builder-end'}
   if(-not $token.StartsWith($p[0],[StringComparison]::Ordinal)-or ($p.Count-gt 1-and $p[0]-cne $token)){throw 'Malformed builder tail'}
   $limit=switch($token){'builder-metric'{9}'builder-shape'{11}'builder-end'{3}}
   if($p.Count-gt $limit){throw 'Oversized builder tail'}
   for($field=1;$field-lt $p.Count;$field++){
    $partial=$field-eq $p.Count-1
    $literal=if($field-eq 1){[string]$parseCall}elseif($field-eq 2-and $token-eq 'builder-metric'){if($null-eq $active){'children'}else{$stages[$active.rows.Count]}}elseif($token-eq 'builder-end'){'complete'}else{$null}
    if($null-ne $literal){if(($partial-and -not $literal.StartsWith($p[$field],[StringComparison]::Ordinal))-or (-not $partial-and $literal-cne $p[$field])){throw 'Builder tail identity/order differs'}}
    else{
     $signed=$token-eq 'builder-metric'-and $field-eq 8
     $pattern=if($signed){if($partial){'^-?[0-9]*$'}else{'^-?[0-9]+$'}}else{if($partial){'^[0-9]*$'}else{'^[0-9]+$'}}
     if($p[$field]-cnotmatch $pattern){throw 'Malformed builder tail number'}
     if($p[$field]-notin @('','-')){$null=Number $p[$field] $signed}
    }
   }
   continue
  }
  if($p.Count-lt 2){throw 'Malformed builder record'}
  $null=Number $p[1];$call=$p[1]
  if($call-cne $parseCall){throw 'Builder call differs from active parent'}
  if(-not $expected.ContainsKey($call)){throw 'Orphan builder identity'}
  if($p[0]-ceq 'builder-metric'){
   if(-not $expected[$call].known){throw 'Builder records lack numeric parent'}
   if($null-eq $active){
    if($frames.ContainsKey($call)){throw 'Duplicate builder frame'}
    $active=@{call=$call;rows=@();shape=$null;ended=$false};$frames[$call]=$active
   }
   if($active.call-cne $call-or $active.rows.Count-ge 6-or $p.Count-ne 9-or $p[2]-cne $stages[$active.rows.Count]){throw 'Missing/reordered builder metric'}
   $parent=$expected[$call]
   $row=[ordered]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$call;stage=$p[2];complete=$false}
   for($n=0;$n-lt 6;$n++){$row[$metrics[$n]]=Number $p[$n+3] ($n-eq 5)}
   $record=[pscustomobject]$row;$active.rows+=@($record);$rows+=@($record);continue
  }
  if($null-eq $active-or $active.call-cne $call-or $active.rows.Count-ne 6){throw 'Builder shape/end without complete metrics'}
  if($p[0]-ceq 'builder-shape'){
   if($null-ne $active.shape-or $p.Count-ne 11){throw 'Malformed builder shape'}
   $parent=$expected[$call];$shape=[ordered]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$call;complete=$false}
   for($n=0;$n-lt 9;$n++){$shape[$shapeNames[$n]]=Number $p[$n+2]}
   if($shape.paragraph_one+$shape.paragraph_two+$shape.paragraph_many-gt $shape.paragraphs-or $shape.list_one+$shape.list_two-gt $shape.list_items-or $shape.paragraph_slots-lt $shape.paragraph_one+2*$shape.paragraph_two+3*$shape.paragraph_many-or $shape.list_slots-lt $shape.list_one+2*$shape.list_two){throw 'Impossible builder capacity'}
   $active.shape=[pscustomobject]$shape;$shapes+=@($active.shape);continue
  }
  if($p[0]-cne 'builder-end'-or $p.Count-ne 3-or $p[2]-cne 'complete'-or $null-eq $active.shape){throw 'Malformed builder end'}
  foreach($metric in $metrics){
   $sum=[decimal]0;foreach($row in $active.rows[0..4]){$sum+=[decimal]$row.$metric}
   if($sum-ne [decimal]$active.rows[5].$metric-or $sum-ne [decimal]$expected[$call].$metric){throw 'Builder counters do not partition enclosing syntax residual'}
  }
  $active.ended=$true;$active=$null
 }
 foreach($call in $expected.Keys){
  $parent=$expected[$call];$frame=$frames[$call]
  if($null-ne $frame){
   foreach($metric in $metrics[0..4]){
    $sum=[decimal]0;foreach($row in $frame.rows|Where-Object stage -CNE 'total'){$sum+=[decimal]$row.$metric}
    if($sum-gt [decimal]$parent.$metric){throw 'Builder prefix exceeds parent residual'}
   }
   if($frame.rows.Count-eq 6){
    foreach($metric in $metrics){
     $sum=[decimal]0;foreach($row in $frame.rows[0..4]){$sum+=[decimal]$row.$metric}
     if($sum-ne [decimal]$frame.rows[5].$metric-or $sum-ne [decimal]$parent.$metric){throw 'Builder counters do not partition parent residual'}
    }
   }
  }
  $complete=$null-ne $frame-and $frame.ended-and $parent.complete-ceq 'True'
  if($parent.complete-ceq 'True'-and -not $complete){throw 'Completed parse missing confirmed builder attribution'}
  if(-not $complete-and -not $interrupted){throw 'Incomplete builder in completed process'}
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
Export $rows 'builder-allocations.csv' (@('fixture','kind','sample','phase','call','stage','complete')+$metrics)
Export $shapes 'builder-shape.csv' (@('fixture','kind','sample','phase','call','complete')+$shapeNames)
Export $censored 'builder-censored.csv' @('fixture','kind','sample','phase','call','reason')
Export $summary 'builder-summary.csv' @('fixture','phase','stage','metric','completed_samples','min','median','max')
Write-Output "Builder allocation extraction: $($rows.Count) metrics, $($shapes.Count) shapes, $($censored.Count) censored calls"
