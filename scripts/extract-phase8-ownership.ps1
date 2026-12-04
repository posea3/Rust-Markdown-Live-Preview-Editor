#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'phase8-csv-records.ps1')
$fields=@('heading','fenced_info','footnote_definition','inline_code','inline_math','display_math','footnote_reference','link_destination','link_title','link_reference','image_destination','image_title','image_reference')
$representations=@('borrowed','inlined','boxed')
$counters=@('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
$metrics=@('calls','input_bytes','output_capacity')+$counters
$rows=@();$censored=@();$frameRows=@()
function Number($text,$signed=$false){
 $pattern=if($signed){'^-?[0-9]+$'}else{'^[0-9]+$'};$value=0L
 if($text-cnotmatch $pattern-or -not [long]::TryParse($text,[ref]$value)){throw 'Invalid ownership number'}
 return $value
}
function Tail($parts,$active,$parseCall){
 $token=if($null-eq $active){'ownership-begin'}elseif($active.rows.Count-lt $active.count){'ownership-metric'}else{'ownership-end'}
 if(-not $token.StartsWith($parts[0],[StringComparison]::Ordinal)-or ($parts.Count-gt 1-and $parts[0]-cne $token)){throw 'Malformed ownership tail'}
 $limit=switch($token){'ownership-begin'{3}'ownership-metric'{13}'ownership-end'{3}}
 if($parts.Count-gt $limit){throw 'Oversized ownership tail'}
 for($i=1;$i-lt $parts.Count;$i++){
  $partial=$i-eq $parts.Count-1
  $choices=if($i-eq 1){@([string]$parseCall)}elseif($token-eq 'ownership-end'){@('complete')}elseif($token-eq 'ownership-metric'-and $i-eq 2){$fields}elseif($token-eq 'ownership-metric'-and $i-eq 3){$representations}else{$null}
  if($null-ne $choices){
   if(@($choices|Where-Object{if($partial){$_.StartsWith($parts[$i],[StringComparison]::Ordinal)}else{$_-ceq $parts[$i]}}).Count-eq 0){throw 'Ownership tail identity differs'}
  }else{
   $signed=$token-eq 'ownership-metric'-and $i-eq 12
   $pattern=if($signed){if($partial){'^-?[0-9]*$'}else{'^-?[0-9]+$'}}else{if($partial){'^[0-9]*$'}else{'^[0-9]+$'}}
   if($parts[$i]-cnotmatch $pattern){throw 'Invalid ownership tail number'}
   if($parts[$i]-notin @('','-')){$null=Number $parts[$i] $signed}
  }
 }
}
function Export($data,$name,$columns){
 $path=Join-Path $Directory $name
 if(@($data).Count){$data|Select-Object $columns|Export-Csv $path -NoTypeInformation}else{($columns-join ',')|Set-Content $path}
}
$parents=@(Import-Csv (Join-Path $Directory 'allocation-parse.csv')|Where-Object stage -CEQ 'syntax_and_parser_drop')
$pending=if(Test-Path (Join-Path $Directory 'allocation-censored.csv')){@(Import-Csv (Join-Path $Directory 'allocation-censored.csv')|Where-Object{$_.scope-ceq 'parse'-and $_.call-ne ''})}else{@()}
foreach($process in (Import-Csv (Join-Path $Directory 'processes.csv'))){
 $interrupted=$process.status-in @('timeout','memory_limit','failed')
 $csv=Read-Phase8Csv -LiteralPath (Join-Path $Directory ($process.fixture+'.csv')) -Interrupted $interrupted
 $mode=@($csv.Rows|Where-Object{$_.kind-ceq 'meta-setup'-and $_.stage-ceq 'allocation_detail'})
 $ownParents=@($parents|Where-Object fixture -CEQ $process.fixture)
 $text=[IO.File]::ReadAllText([IO.Path]::GetFullPath((Join-Path $Directory ($process.fixture+'.stages.log'))))
 if($mode.Count-ne 1-or $mode[0].items-cne '1'){
  $started=@($csv.Rows|Where-Object kind -in @('setup','sample','warmup')).Count-gt 0-or $text-match '(?m)^(begin,|(alloc|init|ownership)-)'
  if($interrupted-and $mode.Count-eq 0-and $ownParents.Count-eq 0-and -not $started){$censored+=[pscustomobject]@{fixture=$process.fixture;kind='setup';sample='';phase='setup';call='';reason=('unidentified_setup_'+$process.status)};continue}
  throw 'Ownership extraction requires detailed mode'
 }
 if($text.Length-gt 0-and -not $text.EndsWith("`n",[StringComparison]::Ordinal)-and -not $interrupted){throw 'Unconfirmed ownership tail in completed process'}
 $expected=@{};foreach($parent in $ownParents){
  if($expected.ContainsKey($parent.call)){throw 'Duplicate ownership parent'}
  foreach($counter in $counters){$null=Number $parent.$counter ($counter-ceq 'bytes_reallocated')}
  $parent|Add-Member -NotePropertyName known -NotePropertyValue $true;$expected[$parent.call]=$parent
 }
 foreach($parent in ($pending|Where-Object fixture -CEQ $process.fixture)){
  if(-not $expected.ContainsKey($parent.call)){$expected[$parent.call]=[pscustomobject]@{fixture=$parent.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$parent.call;complete='False';known=$false}}
 }
 $frames=@{};$active=$null;$parseCall=$null
 $lines=@($text-split '\r?\n');$last=$lines.Count-1;while($last-ge 0-and $lines[$last]-eq ''){$last--}
 for($index=0;$index-le $last;$index++){
  $line=$lines[$index];$unconfirmed=$interrupted-and $index-eq $last-and -not $text.EndsWith("`n",[StringComparison]::Ordinal)
  # A final CR can be the first byte of a torn CRLF delimiter. Its payload
  # still needs strict prefix validation and must remain unconfirmed.
  if($unconfirmed-and $line.EndsWith("`r",[StringComparison]::Ordinal)){$line=$line.Substring(0,$line.Length-1)}
  $parts=$line-split ','
  if($parts[0]-ceq 'alloc-begin'){$parseCall=$parts[1];continue}
  if($parts[0]-ceq 'alloc-end'){$parseCall=$null;continue}
  if(-not $parts[0].StartsWith('ownership-',[StringComparison]::Ordinal)){continue}
  if($null-eq $parseCall){throw 'Ownership record outside parent frame'}
  if($unconfirmed){Tail $parts $active $parseCall;continue}
  if($parts.Count-lt 2-or $parts[1]-cne $parseCall-or -not $expected.ContainsKey($parts[1])){throw 'Orphan ownership identity'}
  $call=$parts[1];$parent=$expected[$call]
  if($parts[0]-ceq 'ownership-begin'){
   if(-not $parent.known){throw 'Ownership records lack a numeric residual parent'}
   if($parts.Count-ne 3-or $null-ne $active-or $frames.ContainsKey($call)){throw 'Duplicate/malformed ownership begin'}
   $count=Number $parts[2];if($count-gt 39){throw 'Too many ownership cells'}
   $active=@{call=$call;count=$count;rows=@();last=-1;ended=$false};$frames[$call]=$active;continue
  }
  if($null-eq $active-or $active.call-cne $call){throw 'Ownership metric/end without begin'}
  if($parts[0]-ceq 'ownership-metric'){
   if($parts.Count-ne 13-or $active.rows.Count-ge $active.count){throw 'Malformed ownership metric'}
   $field=[array]::IndexOf($fields,$parts[2]);$representation=[array]::IndexOf($representations,$parts[3]);$ordinal=$field*3+$representation
   if($field-lt 0-or $representation-lt 0-or $ordinal-le $active.last){throw 'Unknown/reordered ownership cell'}
   $row=[ordered]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$call;field=$parts[2];representation=$parts[3];complete=$false}
   for($i=0;$i-lt 9;$i++){$row[$metrics[$i]]=Number $parts[$i+4] ($i-eq 8)}
   if($row.calls-lt 1-or $row.output_capacity-lt $row.input_bytes){throw 'Invalid ownership shape'}
   $record=[pscustomobject]$row;$active.rows+=@($record);$rows+=@($record);$active.last=$ordinal;continue
  }
  if($parts[0]-cne 'ownership-end'-or $parts.Count-ne 3-or $parts[2]-cne 'complete'-or $active.rows.Count-ne $active.count){throw 'Malformed ownership completion'}
  $active.ended=$true;$active=$null
 }
 foreach($call in $expected.Keys){
  $parent=$expected[$call];$frame=$frames[$call];$complete=$null-ne $frame-and $frame.ended-and $parent.complete-ceq 'True'
  if($null-ne $frame){
   foreach($counter in $counters[0..4]){
    $sum=[decimal]0;foreach($row in $frame.rows){$sum+=[decimal]$row.$counter}
    if($sum-gt [decimal]$parent.$counter){throw 'Ownership requests exceed syntax residual'}
   }
  }
  if($parent.complete-ceq 'True'-and -not $complete){throw 'Completed parse missing ownership attribution'}
  if(-not $complete-and -not $interrupted){throw 'Incomplete ownership in completed process'}
  if($complete){foreach($row in $frame.rows){$row.complete=$true}}
  else{$censored+=[pscustomobject]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$call;reason=$process.status}}
  $frameRow=[ordered]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$call;complete=$complete;declared_cells=$(if($null-ne $frame){$frame.count}else{''});emitted_cells=$(if($null-ne $frame){$frame.rows.Count}else{''})}
  foreach($metric in $metrics){
   if($null-eq $frame){$frameRow[$metric]=''}else{$sum=[decimal]0;foreach($row in $frame.rows){$sum+=[decimal]$row.$metric};$frameRow[$metric]=$sum}
  }
  $frameRows+=[pscustomobject]$frameRow
 }
}
$summary=@(foreach($group in ($rows|Where-Object{$_.complete-and $_.kind-ceq 'sample'}|Group-Object fixture,phase,field,representation)){
 foreach($metric in $metrics){
  $values=@($group.Group|ForEach-Object{[long]$_.$metric}|Sort-Object);$n=$values.Count
  $median=if($n%2){[decimal]$values[[int][math]::Floor($n/2)]}else{([decimal]$values[$n/2-1]+[decimal]$values[$n/2])/2}
  $first=$group.Group[0];[pscustomobject]@{fixture=$first.fixture;phase=$first.phase;field=$first.field;representation=$first.representation;metric=$metric;completed_samples=$n;min=$values[0];median=$median;max=$values[-1]}
 }
})
Export $rows 'ownership.csv' (@('fixture','kind','sample','phase','call','field','representation','complete')+$metrics)
Export $frameRows 'ownership-frames.csv' (@('fixture','kind','sample','phase','call','complete','declared_cells','emitted_cells')+$metrics)
Export $censored 'ownership-censored.csv' @('fixture','kind','sample','phase','call','reason')
Export $summary 'ownership-summary.csv' @('fixture','phase','field','representation','metric','completed_samples','min','median','max')
Write-Output "Ownership extraction: $($rows.Count) cells, $($censored.Count) censored calls"
