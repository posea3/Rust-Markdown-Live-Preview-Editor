#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'phase8-csv-records.ps1')
. (Join-Path $PSScriptRoot 'phase8-storage-models.ps1')
$metaNames=@('heading_empty','heading_other','quote_plain','quote_other','list_unordered','list_other','code','footnote_definition','table','link','image','metadata_block','inline_code','inline_math','display_math','footnote_reference')
$childNames=@('paragraph_math','paragraph_other','list_item','other')
$shapeNames=@('nodes','child_slots','metadata_nodes','node_bytes','metadata_bytes','metadata_heap_bytes')
$stats=@('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
$metas=@();$children=@();$frames=@();$censors=@()
function Number($text,$signed=$false){$n=0L;$pattern=if($signed){'^-?[0-9]+$'}else{'^[0-9]+$'};if($text-cnotmatch $pattern-or -not [long]::TryParse($text,[ref]$n)){throw 'Invalid storage number'};return $n}
function Sum($rows,$field){$n=[decimal]0;foreach($r in $rows){$n+=[decimal]$r.$field};return $n}
function Bounds($frame,$shape,$complete){
 $mn=Sum $frame.meta nodes;$mb=Sum $frame.meta bytes;$cn=Sum $frame.children nodes;$cs=Sum $frame.children slots;$ce=Sum $frame.children elements
 if($mn-gt [decimal]$shape.metadata_nodes-or $mb-gt [decimal]$shape.metadata_heap_bytes-or $cn-gt [decimal]$shape.nodes-or $cs-gt [decimal]$shape.child_slots-or $ce-gt [decimal]$shape.nodes-1){throw 'Storage prefix exceeds parent shape'}
 if($complete-and ($mn-ne [decimal]$shape.metadata_nodes-or $mb-ne [decimal]$shape.metadata_heap_bytes-or $cn-ne [decimal]$shape.nodes-or $cs-ne [decimal]$shape.child_slots-or $ce-ne [decimal]$shape.nodes-1)){throw 'Storage totals differ from parent shape'}
}
function Tail-Range($parts,$field,[decimal]$minimum,[decimal]$maximum){
 if($parts.Count-le $field){return}
 if($minimum-gt $maximum){throw 'Impossible storage tail bounds'}
 if($field-lt $parts.Count-1){$value=Number $parts[$field];if($value-lt $minimum-or $value-gt $maximum){throw 'Storage tail field exceeds bounds'};return}
 # A numeric prefix may extend by decimal digits, including leading zeros.
 # Accept only if some extension can still land inside the allowed interval.
 $digits=$parts[$field].TrimStart('0')
 if($digits.Length-eq 0){return}
 $low=[decimal](Number $digits);$high=$low
 while($low-le $maximum){if($high-ge $minimum){return};$low*=10;$high=$high*10+9}
 throw 'Storage numeric prefix cannot satisfy bounds'
}
function Tail-Bounds($parts,$token,$frame,$shape){
 if($token-eq 'storage-begin'){
  $minimum=if([decimal]$shape.metadata_nodes-eq 0){0}else{1}
  Tail-Range $parts 2 $minimum ([Math]::Min([decimal]16,[decimal]$shape.metadata_nodes))
  Tail-Range $parts 3 1 ([Math]::Min([decimal]4,[decimal]$shape.nodes));return
 }
 if($token-eq 'storage-end'){Bounds $frame $shape $true;return}
 $isMeta=$token-eq 'storage-meta'
 $rows=if($isMeta){$frame.meta}else{$frame.children}
 $nodes=[decimal]$(if($isMeta){$shape.metadata_nodes}else{$shape.nodes})-(Sum $rows nodes)
 $elements=[decimal]$shape.nodes-1-(Sum $frame.children elements)
 $slots=[decimal]$shape.child_slots-(Sum $frame.children slots)
 $math=-not $isMeta-and $parts.Count-gt 2-and $parts[2]-ceq 'paragraph_math'
 $nodeMaximum=if($math){[Math]::Min($nodes,$elements)}else{$nodes}
 Tail-Range $parts 3 1 $nodeMaximum
 if($isMeta){
  $bytes=[decimal]$shape.metadata_heap_bytes-(Sum $rows bytes)
  if($parts.Count-gt 4){
   $maximum=[decimal](Number $parts[3])
   if([decimal]$shape.metadata_bytes-gt 0){$maximum=[Math]::Min($maximum,[Math]::Floor($bytes/[decimal]$shape.metadata_bytes))}
   Tail-Range $parts 4 0 $maximum
  }
  if($parts.Count-gt 5){$expected=[decimal](Number $parts[4])*[decimal]$shape.metadata_bytes;if($expected-gt $bytes){throw 'Storage tail backing exceeds parent'};Tail-Range $parts 5 $expected $expected}
 }else{
  if($parts.Count-gt 4){$minimum=if($math){[decimal](Number $parts[3])}else{0};Tail-Range $parts 4 $minimum ([Math]::Min($elements,$slots))}
  if($parts.Count-gt 5){Tail-Range $parts 5 (Number $parts[4]) $slots}
  if($parts.Count-gt 6){
   $n=[decimal](Number $parts[3]);$e=[decimal](Number $parts[4]);$minimum=if($math){[Math]::Max([decimal]0,2*$n-$e)}else{0}
   Tail-Range $parts 6 $minimum ([Math]::Min($n,$e))
  }
  if($parts.Count-gt 7){
   $one=[decimal](Number $parts[6]);$maximum=[Math]::Min($n-$one,[Math]::Floor(($e-$one)/2));$minimum=if($e-gt $one){1}else{0}
   if($math){$minimum=$n-$one;$maximum=[Math]::Min($maximum,$minimum)}
   Tail-Range $parts 7 $minimum $maximum
  }
 }
}
function Export($rows,$file,$columns){$path=Join-Path $Directory $file;if(@($rows).Count){$rows|Select-Object $columns|Export-Csv $path -NoTypeInformation}else{($columns-join ',')|Set-Content $path}}
$parents=@(Import-Csv (Join-Path $Directory 'allocation-parse.csv')|Where-Object stage -CEQ 'syntax_and_parser_drop')
$shapes=@(Import-Csv (Join-Path $Directory 'allocation-shape.csv'))
$pending=if(Test-Path (Join-Path $Directory 'allocation-censored.csv')){@(Import-Csv (Join-Path $Directory 'allocation-censored.csv')|Where-Object{$_.scope-ceq 'parse'-and $_.call-ne ''})}else{@()}
foreach($process in (Import-Csv (Join-Path $Directory 'processes.csv'))){
 $interrupted=$process.status-in @('timeout','memory_limit','failed')
 $raw=Read-Phase8Csv -LiteralPath (Join-Path $Directory ($process.fixture+'.csv')) -Interrupted $interrupted
 $text=[IO.File]::ReadAllText((Join-Path $Directory ($process.fixture+'.stages.log')))
 $mode=@($raw.Rows|Where-Object{$_.kind-ceq 'meta-setup'-and $_.stage-ceq 'allocation_detail'})
 $own=@($parents|Where-Object fixture -CEQ $process.fixture)
 if($mode.Count-ne 1-or $mode[0].items-cne '1'){
  $started=@($raw.Rows|Where-Object kind -in @('setup','warmup','sample')).Count-gt 0-or $text-match '(?m)^(begin,|(alloc|builder|storage)-)'
  if($interrupted-and $mode.Count-eq 0-and $own.Count-eq 0-and -not $started){$censors+=[pscustomobject]@{fixture=$process.fixture;kind='setup';sample='';phase='setup';call='';reason=$process.status};continue}
  throw 'Storage requires detailed mode'
 }
 if($text.Length-and -not $text.EndsWith("`n",[StringComparison]::Ordinal)-and -not $interrupted){throw 'Unconfirmed storage tail in completed process'}
 $expected=@{};$shapeMap=@{};$seen=@{};$shaped=@{};$built=@{};$byCall=@{};$call=$null;$active=$null
 foreach($p in $own){if($expected.ContainsKey($p.call)){throw 'Duplicate storage parent'};$expected[$p.call]=$p}
 foreach($s in ($shapes|Where-Object fixture -CEQ $process.fixture)){if($shapeMap.ContainsKey($s.call)){throw 'Duplicate storage parent shape'};$shapeMap[$s.call]=$s}
 foreach($p in ($pending|Where-Object fixture -CEQ $process.fixture)){if(-not $expected.ContainsKey($p.call)){$expected[$p.call]=[pscustomobject]@{fixture=$p.fixture;kind=$p.kind;sample=$p.sample;phase=$p.phase;call=$p.call;complete='False'}}}
 $lines=@($text-split '\r?\n');$last=$lines.Count-1;while($last-ge 0-and $lines[$last]-eq ''){$last--}
 for($index=0;$index-le $last;$index++){
  $line=$lines[$index];$tail=$interrupted-and $index-eq $last-and -not $text.EndsWith("`n",[StringComparison]::Ordinal)
  if($tail-and $line.EndsWith("`r",[StringComparison]::Ordinal)){$line=$line.Substring(0,$line.Length-1)}
  $p=$line-split ','
  if($p[0]-ceq 'alloc-begin'){$call=$p[1];continue}
  if($p[0]-ceq 'alloc-end'){$call=$null;continue}
  if(-not $tail-and $p[0]-ceq 'alloc-metric'-and $p.Count-ge 3-and $p[2]-ceq 'syntax_and_parser_drop'){
   if($p.Count-ne 9-or $null-eq $call-or $p[1]-cne $call-or -not $expected.ContainsKey($call)-or $seen.ContainsKey($call)){throw 'Invalid numeric storage parent position'}
   for($n=0;$n-lt 6;$n++){if((Number $p[$n+3] ($n-eq 5))-ne (Number $expected[$call].($stats[$n]) ($n-eq 5))){throw 'Storage parent counters differ'}};$seen[$call]=$true;continue
  }
  if(-not $tail-and $p[0]-ceq 'alloc-shape'){
   if($p.Count-ne 8-or $null-eq $call-or $p[1]-cne $call-or -not $seen.ContainsKey($call)-or -not $shapeMap.ContainsKey($call)-or $shaped.ContainsKey($call)){throw 'Invalid storage shape position'}
   for($n=0;$n-lt 6;$n++){if((Number $p[$n+2])-ne (Number $shapeMap[$call].($shapeNames[$n]))){throw 'Storage parent shape differs'}};$shaped[$call]=$true;continue
  }
  if(-not $tail-and $p[0]-ceq 'builder-end'){
   if($p.Count-ne 3-or $null-eq $call-or $p[1]-cne $call-or $p[2]-cne 'complete'-or -not $shaped.ContainsKey($call)-or $built.ContainsKey($call)){throw 'Invalid preceding builder completion'};$built[$call]=$true;continue
  }
  $prefix=$tail-and $p.Count-eq 1-and $p[0].Length-gt 0-and 'storage-'.StartsWith($p[0],[StringComparison]::Ordinal)
  if(-not $line.StartsWith('storage-',[StringComparison]::Ordinal)-and -not $prefix){continue}
  if($null-eq $call-or -not $built.ContainsKey($call)){throw 'Storage precedes numeric shape/builder completion'}
  if($byCall.ContainsKey($call)-and $byCall[$call].ended){throw 'Storage follows completed frame'}
  if($tail){
   $token=if($null-eq $active){'storage-begin'}elseif($active.meta.Count-lt $active.meta_count){'storage-meta'}elseif($active.children.Count-lt $active.child_count){'storage-children'}else{'storage-end'}
   $limit=switch($token){storage-begin{4}storage-meta{6}storage-children{8}storage-end{3}}
   if($p.Count-gt $limit-or -not $token.StartsWith($p[0],[StringComparison]::Ordinal)-or ($p.Count-gt 1-and $p[0]-cne $token)){throw 'Invalid storage tail tag'}
   for($n=1;$n-lt $p.Count;$n++){
    $partial=$n-eq $p.Count-1
    $choices=if($n-eq 1){@([string]$call)}elseif($token-eq 'storage-end'){@('complete')}elseif($n-eq 2-and $token-in @('storage-meta','storage-children')){if($token-eq 'storage-meta'){@($metaNames|Select-Object -Skip ($active.last_meta+1))}else{@($childNames|Select-Object -Skip ($active.last_child+1))}}else{$null}
    if($null-ne $choices){if(@($choices|Where-Object{if($partial){$_.StartsWith($p[$n],[StringComparison]::Ordinal)}else{$_-ceq $p[$n]}}).Count-eq 0){throw 'Storage tail identity/order differs'}}
    else{if($p[$n]-cnotmatch $(if($partial){'^[0-9]*$'}else{'^[0-9]+$'})){throw 'Invalid storage tail number'};if($p[$n]-ne ''){$null=Number $p[$n]}}
   }
   Tail-Bounds $p $token $active $shapeMap[$call];continue
  }
  if($p.Count-lt 2-or $p[1]-cne $call){throw 'Storage identity differs'}
  if($p[0]-ceq 'storage-begin'){
   if($p.Count-ne 4-or $null-ne $active-or $byCall.ContainsKey($call)){throw 'Duplicate/invalid storage begin'}
   $mc=Number $p[2];$cc=Number $p[3];$shape=$shapeMap[$call]
   if($mc-gt 16-or $mc-gt [decimal]$shape.metadata_nodes-or (($mc-eq 0)-ne ([decimal]$shape.metadata_nodes-eq 0))-or $cc-lt 1-or $cc-gt 4-or $cc-gt [decimal]$shape.nodes){throw 'Invalid storage row counts'}
   $active=@{call=$call;meta_count=$mc;child_count=$cc;meta=@();children=@();last_meta=-1;last_child=-1;ended=$false};$byCall[$call]=$active;continue
  }
  if($null-eq $active-or $active.call-cne $call){throw 'Storage row without begin'}
  $parent=$expected[$call];$shape=$shapeMap[$call]
  if($p[0]-in @('storage-meta','storage-children')){
   $isMeta=$p[0]-ceq 'storage-meta';$names=if($isMeta){$metaNames}else{$childNames};$fields=if($isMeta){@('nodes','boxes','bytes')}else{@('nodes','elements','slots','one','wide')}
   $ordinal=[array]::IndexOf($names,$p[2]);$previous=if($isMeta){$active.last_meta}else{$active.last_child}
   if($ordinal-lt 0-or $ordinal-le $previous-or $p.Count-ne $fields.Count+3){throw 'Unknown/reordered storage row'}
   if(($isMeta-and ($active.meta.Count-ge $active.meta_count-or $active.children.Count))-or (-not $isMeta-and ($active.meta.Count-ne $active.meta_count-or $active.children.Count-ge $active.child_count))){throw 'Storage row order/count differs'}
   $row=[ordered]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$call;category=$p[2];complete=$false}
   for($n=0;$n-lt $fields.Count;$n++){$row[$fields[$n]]=Number $p[$n+3]}
   if($row.nodes-lt 1){throw 'Empty sparse storage row'}
   if($isMeta){if($row.boxes-gt $row.nodes-or [decimal]$row.bytes-ne [decimal]$row.boxes*[decimal]$shape.metadata_bytes){throw 'Invalid storage box backing'};$record=[pscustomobject]$row;$active.meta+=@($record);$metas+=@($record);$active.last_meta=$ordinal}
   else{Test-Phase8StorageChildDistribution ([pscustomobject]$row);$record=[pscustomobject]$row;$active.children+=@($record);$children+=@($record);$active.last_child=$ordinal}
   Bounds $active $shape $false;continue
  }
  if($p[0]-cne 'storage-end'-or $p.Count-ne 3-or $p[2]-cne 'complete'-or $active.meta.Count-ne $active.meta_count-or $active.children.Count-ne $active.child_count){throw 'Invalid storage completion'}
  Bounds $active $shape $true;$active.ended=$true;$active=$null
 }
 foreach($id in ($expected.Keys|Sort-Object {[UInt64]$_})){
  $parent=$expected[$id];$frame=$byCall[$id];$complete=$null-ne $frame-and $frame.ended-and $parent.complete-ceq 'True'
  if($parent.complete-ceq 'True'-and -not $complete){throw 'Completed parse missing storage frame'}
  if(-not $complete-and -not $interrupted){throw 'Incomplete storage in completed process'}
  if($complete){foreach($r in @($frame.meta)+@($frame.children)){$r.complete=$true}}
  else{$censors+=[pscustomobject]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$id;reason=$process.status}}
  $frames+=[pscustomobject]@{fixture=$process.fixture;kind=$parent.kind;sample=$parent.sample;phase=$parent.phase;call=$id;complete=$complete;meta_rows=$(if($null-ne $frame){$frame.meta.Count}else{''});child_rows=$(if($null-ne $frame){$frame.children.Count}else{''})}
 }
}
$identity=@('fixture','kind','sample','phase','call','category','complete')
Export $metas storage-meta.csv ($identity+@('nodes','boxes','bytes'))
Export $children storage-children.csv ($identity+@('nodes','elements','slots','one','wide'))
Export $frames storage-frames.csv @('fixture','kind','sample','phase','call','complete','meta_rows','child_rows')
Export $censors storage-censored.csv @('fixture','kind','sample','phase','call','reason')
Write-Output "Storage extraction: $($metas.Count) metadata/$($children.Count) child rows, $($censors.Count) censored calls"
