# Builder-aware frozen fork of extract-phase8-allocations.ps1 at68de340.
# Only adds context resolution for a torn builder prefix; historical tools stay immutable.
#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'phase8-csv-records.ps1')
$stages=@('source_text','parser_init','decode_events','syntax_and_parser_drop','source_drop','total')
$outerStages=@{
 setup=@('font_system')
 load=@('document','buffer_create','snapshot','parse','scan','blocks','delimiters','projection','buffer_set_text','shape_viewport')
 edit=@('transaction','snapshot','parse','scan','blocks','delimiters','projection','buffer_set_text','shape_viewport','caret_stops')
}
$metrics=@('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
$outerRows=@();$parseRows=@();$shapes=@();$censored=@();$unknown=0
function Key($parts){$parts-join '|'}
function Matches-Field($value,$expected,$partial){if($partial){$expected.StartsWith($value,[StringComparison]::Ordinal)}else{$value-ceq $expected}}
function Read-Number([string]$value,[bool]$signed=$false,[bool]$partial=$false){
 $pattern=if($signed){if($partial){'^-?[0-9]*$'}else{'^-?[0-9]+$'}}else{if($partial){'^[0-9]*$'}else{'^[0-9]+$'}}
 if($value-notmatch $pattern){throw 'Invalid allocation counter number'}
 if($partial-and $value-in @('','-')){return 0L}
 $number=0L;if(-not [long]::TryParse($value,[ref]$number)){throw 'Allocation counter overflow'}
 return $number
}
function Counter-Row($scope,$identity,$call,$stage,$values){
 $row=[ordered]@{scope=$scope;fixture=$identity[0];kind=$identity[1];sample=$identity[2];phase=$identity[3];call=$call;stage=$stage;complete=$false}
 for($i=0;$i-lt 6;$i++){$row[$metrics[$i]]=$values[$i]}
 [pscustomobject]$row
}
function Censor($scope,$identity,$call,$stage,$reason){
 [pscustomobject]@{scope=$scope;fixture=$identity[0];kind=$identity[1];sample=$identity[2];phase=$identity[3];call=$call;stage=$stage;reason=$reason}
}
foreach($process in (Import-Csv (Join-Path $Directory 'processes.csv'))){
 $interrupted=$process.status-in @('timeout','memory_limit','failed')
 $csv=Read-Phase8Csv -LiteralPath (Join-Path $Directory ($process.fixture+'.csv')) -Interrupted $interrupted
 $raw=@($csv.Rows);if($csv.UnconfirmedTail){$unknown++}
 $transcript=[IO.File]::ReadAllText([IO.Path]::GetFullPath((Join-Path $Directory ($process.fixture+'.stages.log'))))
 $counter=@($raw|Where-Object{$_.kind-eq 'meta-setup'-and $_.stage-eq 'allocation_counter'})
 $detail=@($raw|Where-Object{$_.kind-eq 'meta-setup'-and $_.stage-eq 'allocation_detail'})
 if($counter.Count-ne 1-or $detail.Count-ne 1){
  $validObserved=$counter.Count-le 1-and $detail.Count-le 1-and ($counter.Count-eq 0-or $counter[0].items-eq '1')-and ($detail.Count-eq 0-or $detail[0].items-in @('0','1'))
  $started=@($raw|Where-Object kind -in @('setup','warmup','sample')).Count-gt 0-or $transcript-match '(?m)^alloc-(outer|begin|metric|shape|end),'
  if($interrupted-and $validObserved-and -not $started){if(-not $csv.UnconfirmedTail){$unknown++};continue}
 }
 if($counter.Count-ne 1-or $counter[0].items-ne '1'-or $detail.Count-ne 1-or $detail[0].items-notin @('0','1')){throw 'Missing/calibration-incompatible allocation mode'}
 $detailed=$detail[0].items-eq '1'
 $timings=@{};$records=@{};$invocations=@{};$outer=$null;$active=$null
 foreach($row in ($raw|Where-Object kind -in @('setup','warmup','sample'))){
  $key=Key @($row.fixture,$row.kind,$row.sample,$row.phase,$row.stage)
  if($timings.ContainsKey($key)){throw 'Duplicate outer timing identity'}
  $timings[$key]=$row
 }
 $lines=@($transcript-split '\r?\n');$last=$lines.Count-1
 while($last-ge 0-and $lines[$last]-eq ''){$last--}
 for($index=0;$index-le $last;$index++){
  $line=$lines[$index];if($line-eq ''){continue};$p=$line-split ','
  $tail=$interrupted-and $index-eq $last-and -not $transcript.EndsWith("`n",[StringComparison]::Ordinal)
  # A lone b is shared by begin and the new builder records. Resolve only
  # where the producer may emit a builder record; keep it unidentified.
  $candidate=if($tail-and $line.EndsWith("`r",[StringComparison]::Ordinal)){$line.Substring(0,$line.Length-1)}else{$line}
  if($tail-and $candidate-ceq 'b'-and $null-ne $active-and $active.rows.Count-eq 6-and $null-ne $active.shape-and $index-gt 0){
   $previous=$lines[$index-1];$id=[regex]::Escape([string]$active.call)
   if($previous-cmatch ('^(ownership-end,'+$id+',complete|builder-(metric|shape),'+$id+',.+)$')){$unknown++;continue}
  }
  $knownOuterStage=$p.Count-eq 6-and $outerStages.ContainsKey($p[4])-and $p[5]-cin $outerStages[$p[4]]
  if($tail-and 'begin'.StartsWith($p[0],[StringComparison]::Ordinal)-and ($p[0]-cne 'begin'-or -not $knownOuterStage)){
   if($null-ne $active){throw 'Later outer begin with pending allocation invocation'}
   $valid=$p.Count-le 6-and ($p[0]-ceq 'begin'-or $p.Count-eq 1)
   for($field=1;$field-lt $p.Count-and $valid;$field++){
    $partial=$field-eq $p.Count-1
    if($field-eq 3){$null=Read-Number $p[$field] $false $partial;continue}
    $choices=switch($field){1{@([string]$process.fixture)}2{@('setup','warmup','sample')}4{@('setup','load','edit')}5{if($outerStages.ContainsKey($p[4])){@($outerStages[$p[4]])}else{@()}}}
    $valid=@($choices|Where-Object{Matches-Field $p[$field] $_ $partial}).Count-gt 0
   }
   if(-not $valid){throw 'Malformed torn outer begin'}
   $outer=$null;$unknown++;continue
  }
  if($p[0]-ceq 'begin'){
   if($null-ne $active-or $p.Count-ne 6-or $p[1]-cne $process.fixture-or $p[2]-notin @('setup','warmup','sample')-or -not $knownOuterStage){throw 'Malformed/nested outer begin'}
   $null=Read-Number $p[3];$outer=@($p[1],$p[2],$p[3],$p[4],$p[5]);continue
  }
  $known=$p[0]-cin @('alloc-outer','alloc-begin','alloc-metric','alloc-shape','alloc-end')
  if(-not $known){
   if($tail-and $p.Count-eq 1-and @('alloc-outer','alloc-begin','alloc-metric','alloc-shape','alloc-end'|Where-Object{$_.StartsWith($p[0],[StringComparison]::Ordinal)}).Count){$unknown++;continue}
   if($p[0].StartsWith('alloc-',[StringComparison]::Ordinal)){throw 'Unknown allocation record'}
   continue
  }
  if($null-eq $outer){throw 'Allocation record has no outer association'}
  $key=Key $outer
  if($p[0]-ceq 'alloc-outer'){
   if($p.Count-gt 12-or (-not $tail-and $p.Count-ne 12)){throw 'Malformed outer counter record'}
   for($i=1;$i-lt [Math]::Min($p.Count,6);$i++){if(-not (Matches-Field $p[$i] $outer[$i-1] ($tail-and $i-eq $p.Count-1))){throw 'Outer allocation identity changed'}}
   $values=@(for($i=6;$i-lt $p.Count;$i++){Read-Number $p[$i] ($i-eq 11) ($tail-and $i-eq $p.Count-1)})
   if($tail){$unknown++;continue}
   if($records.ContainsKey($key)){throw 'Duplicate outer counter identity'}
   $record=Counter-Row 'outer' $outer '' $outer[4] $values
   $records[$key]=$record;$outerRows+=$record;continue
  }
  if(-not $detailed-or $outer[4]-cne 'parse'){throw 'Unexpected/unassociated detailed allocation record'}
  if($p[0]-ceq 'alloc-begin'){
   if($null-ne $active-or $invocations.ContainsKey($key)){throw 'Duplicate/nested allocation invocation'}
   $complete=$p.Count-eq 3-and $p[1]-match '^[0-9]+$'-and $p[2]-ceq 'streaming'
   if(-not $complete){
    if(-not $tail-or $p.Count-gt 3){throw 'Malformed allocation begin'}
    if($p.Count-ge 2){$null=Read-Number $p[1] $false ($p.Count-eq 2)}
    if($p.Count-eq 3-and -not ('streaming'.StartsWith($p[2],[StringComparison]::Ordinal))){throw 'Malformed allocation begin prefix'}
    $unknown++;continue
   }
   $active=@{identity=$outer;call=$p[1];rows=@();shape=$null;status='pending'}
   $invocations[$key]=$active;continue
  }
  if($null-eq $active){throw 'Allocation metric/end without a pending call'}
  $expected=if($active.rows.Count-lt 6){$stages[$active.rows.Count]}else{$null}
  if($p.Count-ge 2-and -not (Matches-Field $p[1] $active.call ($tail-and $p.Count-eq 2))){throw 'Allocation call ID changed'}
  if($p[0]-ceq 'alloc-metric'){
   if($null-eq $expected-or $p.Count-gt 9-or (-not $tail-and $p.Count-ne 9)){throw 'Missing/reordered allocation stage'}
   if($p.Count-ge 3-and -not (Matches-Field $p[2] $expected ($tail-and $p.Count-eq 3))){throw 'Allocation stage identity changed'}
   $values=@(for($i=3;$i-lt $p.Count;$i++){Read-Number $p[$i] ($i-eq 8) ($tail-and $i-eq $p.Count-1)})
   if($tail){$unknown++;continue}
   $record=Counter-Row 'parse' $outer $active.call $expected $values
   $active.rows+=@($record);$parseRows+=$record;continue
  }
  if($active.rows.Count-ne 6){throw 'Allocation shape/end before all stages'}
  if($p[0]-ceq 'alloc-shape'){
   if($null-ne $active.shape-or $p.Count-gt 8-or (-not $tail-and $p.Count-ne 8)){throw 'Malformed/duplicate allocation shape'}
   $values=@(for($i=2;$i-lt $p.Count;$i++){Read-Number $p[$i] $false ($tail-and $i-eq $p.Count-1)})
   if($tail){$unknown++;continue}
   if($values[0]-lt 1-or $values[2]-gt $values[0]-or $values[3]-lt 1-or $values[4]-lt 1){throw 'Invalid allocation shape'}
   $active.shape=[pscustomobject]@{fixture=$outer[0];kind=$outer[1];sample=$outer[2];phase=$outer[3];call=$active.call;complete=$false;nodes=$values[0];child_slots=$values[1];metadata_nodes=$values[2];node_bytes=$values[3];metadata_bytes=$values[4];metadata_heap_bytes=$values[5]}
   $shapes+=$active.shape;continue
  }
  if($null-eq $active.shape-or $p.Count-gt 3-or (-not $tail-and $p.Count-ne 3)){throw 'Malformed allocation end'}
  if($tail){
   if($p.Count-eq 3-and @('complete','dropped'|Where-Object{$_.StartsWith($p[2],[StringComparison]::Ordinal)}).Count-eq 0){throw 'Invalid allocation status prefix'}
   $unknown++;continue
  }
  if($p[2]-cnotin @('complete','dropped')-or ($p[2]-ceq 'dropped'-and -not $interrupted)){throw 'Invalid allocation status'}
  foreach($metric in $metrics){
   $sum=[decimal]0;foreach($row in $active.rows[0..4]){$sum+=[decimal]$row.$metric}
   if($sum-ne [decimal]$active.rows[5].$metric){throw 'Allocation stage counters do not sum to total'}
  }
  $active.status=$p[2];$active=$null
 }
 $lastKey=if($null-ne $outer){Key $outer}else{$null}
 $censoredOuter=@{}
 foreach($key in $timings.Keys){
  if($records.ContainsKey($key)){$records[$key].complete=$true}
  elseif($interrupted-and $key-ceq $lastKey){$censoredOuter[$key]=$true}
  else{throw 'Completed outer timing missing allocation counters'}
  if($detailed-and $timings[$key].stage-ceq 'parse'-and (-not $invocations.ContainsKey($key)-or $invocations[$key].status-cne 'complete')){throw 'Completed parse missing complete allocation attribution'}
 }
 foreach($key in $records.Keys){
  if(-not $timings.ContainsKey($key)){
   if(-not $interrupted-or $key-cne $lastKey){throw 'Orphan outer allocation counter'}
   $censoredOuter[$key]=$true
  }
 }
 if($interrupted-and $null-ne $outer-and -not $records.ContainsKey($lastKey)){$censoredOuter[$lastKey]=$true}
 foreach($key in $censoredOuter.Keys){$identity=$key-split '\|';$censored+=Censor 'outer' $identity '' $identity[4] $process.status}
 foreach($key in $invocations.Keys){
  $invocation=$invocations[$key]
  if(-not $timings.ContainsKey($key)-and (-not $interrupted-or $key-cne $lastKey)){throw 'Orphan detailed allocation invocation'}
  if($invocation.status-ceq 'complete'){
   foreach($row in $invocation.rows){$row.complete=$true};$invocation.shape.complete=$true
  }else{
   if(-not $interrupted){throw 'Completed process left allocation call incomplete'}
   $reason=if($invocation.status-ceq 'dropped'){'dropped'}else{$process.status}
   $censored+=Censor 'parse' $invocation.identity $invocation.call 'parse' $reason
  }
 }
}
function Save-Csv($rows,$name,$header){
 $path=Join-Path $Directory $name
 if(@($rows).Count){$rows|Export-Csv $path -NoTypeInformation -Encoding utf8}else{$header|Set-Content $path -Encoding utf8}
}
$counterHeader='scope,fixture,kind,sample,phase,call,stage,complete,'+($metrics-join ',')
Save-Csv $outerRows 'allocation-outer.csv' $counterHeader
Save-Csv $parseRows 'allocation-parse.csv' $counterHeader
Save-Csv $shapes 'allocation-shape.csv' 'fixture,kind,sample,phase,call,complete,nodes,child_slots,metadata_nodes,node_bytes,metadata_bytes,metadata_heap_bytes'
Save-Csv $censored 'allocation-censored.csv' 'scope,fixture,kind,sample,phase,call,stage,reason'
$values=@(foreach($row in (@($outerRows)+@($parseRows))){
 if($row.kind-ceq 'sample'-and $row.complete){foreach($metric in $metrics){
  [pscustomobject]@{scope=$row.scope;fixture=$row.fixture;phase=$row.phase;stage=$row.stage;metric=$metric;value=[decimal]$row.$metric}
 }}
})
$summary=@(foreach($group in ($values|Group-Object scope,fixture,phase,stage,metric)){
 $first=$group.Group[0];$sorted=@($group.Group.value|Sort-Object);$middle=[int][Math]::Floor($sorted.Count/2)
 [pscustomobject]@{scope=$first.scope;fixture=$first.fixture;phase=$first.phase;stage=$first.stage;metric=$first.metric;completed_samples=$sorted.Count;min=$sorted[0];median=if($sorted.Count%2){$sorted[$middle]}else{($sorted[$middle-1]+$sorted[$middle])/2};max=$sorted[-1]}
})
Save-Csv $summary 'allocation-summary.csv' 'scope,fixture,phase,stage,metric,completed_samples,min,median,max'
[pscustomobject]@{outer_rows=$outerRows.Count;parse_rows=$parseRows.Count;shapes=$shapes.Count;censored=$censored.Count;unidentified_tails=$unknown}|ConvertTo-Json -Compress
