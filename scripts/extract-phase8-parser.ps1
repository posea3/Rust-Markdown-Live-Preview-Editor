#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
$names=@{init=@('init_total','init_setup','block_scan','line_scan');decode=@('event_next','inline_pass1','emphasis','emit_event')}
$rows=@();$censored=@();$completed=@{};$confirmedSegments=@{};$outerRows=@();$unknown=0;$openOuter=@{}
foreach($process in (Import-Csv (Join-Path $Directory 'processes.csv'))){
 $outerRows+=@(Import-Csv (Join-Path $Directory ($process.fixture+'.csv'))|Where-Object{$_.stage-eq 'parse'-and $_.kind-in @('warmup','sample')})
 $transcript=[IO.File]::ReadAllText([IO.Path]::GetFullPath((Join-Path $Directory ($process.fixture+'.stages.log'))))
 $lines=@($transcript-split '\r?\n');$last=$lines.Count-1
 while($last-ge 0-and $lines[$last]-eq ''){$last--}
 $outer=$null;$call=$null;$segment=$null;$next=0;$initDone=$false
 for($index=0;$index-le $last;$index++){
  $line=$lines[$index];if($line-eq ''){continue};$p=$line-split ','
  $tail=$index-eq $last-and -not $transcript.EndsWith("`n",[StringComparison]::Ordinal)-and $process.status-in @('timeout','memory_limit','failed')
   if($tail-and 'begin'.StartsWith($p[0],[StringComparison]::Ordinal)-and ($p[0]-cne 'begin'-or $p.Count-lt 6)){
    if($null-ne $segment){throw 'New outer with incomplete parser phase'}
    $valid=$p.Count-le 5-and ($p[0]-ceq 'begin'-or $p.Count-eq 1)
    for($field=1;$field-lt $p.Count-and $valid;$field++){
     $lastField=$field-eq $p.Count-1
     if($field-eq 3){$valid=$p[$field]-match $(if($lastField){'^[0-9]*$'}else{'^[0-9]+$'});continue}
     $choices=switch($field){1{@([string]$process.fixture)}2{@('warmup','sample')}4{@('load','edit')}}
     $valid=@($choices|Where-Object{if($lastField){$_.StartsWith($p[$field],[StringComparison]::Ordinal)}else{$_-ceq $p[$field]}}).Count-gt 0
    }
    if(-not $valid){throw 'Malformed torn outer begin'}
    # This begins a later outer call but does not identify it. Do not leave
    # the preceding parse marked open or invent a new invocation/censor.
    $outer=$null;$call=$null;$initDone=$false;$unknown++;continue
   }
  if($p[0]-eq 'begin'){
   if($null-ne $segment){throw 'New outer with incomplete parser phase'}
   if($p.Count-ne 6){throw 'Malformed outer begin'}
   $outer=$p;$call=$null;$initDone=$false
   continue
  }
  $known=@('parser-begin','parser-metric','parser-end')-contains $p[0]
  if($tail-and -not $known-and @('parser-begin','parser-metric','parser-end'|Where-Object{$_.StartsWith($p[0],[StringComparison]::Ordinal)}).Count){
   if($null-ne $outer-and $outer[5]-eq 'parse'){$unknown++}
   continue
  }
  if(-not $known){continue}
  if($null-eq $outer-or $outer[5]-ne 'parse'){throw 'Unassociated parser record'}
  $completeBegin=$p[0]-eq 'parser-begin'-and $p.Count-eq 3-and $p[1]-match '^[0-9]+$'-and $p[2]-ceq $(if($initDone){'decode'}else{'init'})
  if($tail-and -not $completeBegin){
   # A killed writer has not confirmed a complete line. Validate observed
   # identity prefixes, retain earlier metrics, and never invent a duration.
   $valid=$p.Count-le $(if($p[0]-eq 'parser-metric'){5}else{4})
   if($p.Count-ge 2){$valid=$valid-and ($p[1]-match '^[0-9]*$')-and ($null-eq $call-or $call.StartsWith($p[1],[StringComparison]::Ordinal))}
   if($p.Count-ge 3){
    $expected=if($p[0]-eq 'parser-metric'-and $null-ne $segment-and $next-lt 4){$names[$segment][$next]}elseif($p[0]-eq 'parser-end'){$segment}else{if($initDone){'decode'}else{'init'}}
    $valid=$valid-and $null-ne $expected-and $expected.StartsWith($p[2],[StringComparison]::Ordinal)
   }
    if($p.Count-ge 4){
     $valid=$valid-and $(if($p[0]-eq 'parser-metric'){$p[3]-match '^[0-9]*$'}else{
      $statuses=if($segment-eq 'decode'){@('complete','dropped')}else{@('complete')}
      @($statuses|Where-Object{$_.StartsWith($p[3],[StringComparison]::Ordinal)}).Count-gt 0
     })
    }
   if($p.Count-ge 5){$valid=$valid-and $p[4]-match '^[0-9]*$'}
   if(-not $valid){throw 'Malformed torn parser record'}
   $unknown++;continue
  }
  $key=@($outer[1],$outer[2],$outer[3],$outer[4])-join '|'
  if($p[0]-eq 'parser-begin'){
   if($p.Count-ne 3-or $p[1]-notmatch '^[0-9]+$'-or $null-ne $segment){throw 'Malformed/nested parser phase'}
   $expected=if($initDone){'decode'}else{'init'}
   if($p[2]-cne $expected-or ($null-ne $call-and $call-cne $p[1])){throw 'Changed/out-of-order parser phase'}
   if($completed.ContainsKey($key)){throw 'Multiple parser invocations in outer parse'}
   $call=$p[1];$segment=$p[2];$next=0
  }elseif($p[0]-eq 'parser-metric'){
   if($p.Count-ne 5-or $null-eq $segment-or $p[1]-cne $call-or $next-ge 4-or $p[2]-cne $names[$segment][$next]){throw 'Unexpected parser metric identity/order'}
   $ns=0L;$count=0L
   if($p[3]-notmatch '^[0-9]+$'-or $p[4]-notmatch '^[0-9]+$'-or -not [long]::TryParse($p[3],[ref]$ns)-or -not [long]::TryParse($p[4],[ref]$count)-or ($count-eq 0-and $ns-ne 0)){throw 'Invalid parser aggregate'}
   $rows+=[pscustomobject]@{fixture=$outer[1];kind=$outer[2];sample=$outer[3];phase=$outer[4];call=$call;segment=$segment;stage=$p[2];ns=$ns;calls=$count}
   $next++
  }else{
   if($p.Count-ne 4-or $null-eq $segment-or $p[1]-cne $call-or $p[2]-cne $segment-or $next-ne 4-or $p[3]-notin @('complete','dropped')){throw 'Malformed/incomplete parser phase end'}
   if($segment-eq 'init'){
    if($p[3]-ne 'complete'){throw 'Dropped initialization cannot complete'}
    $initDone=$true
   }elseif($p[3]-eq 'complete'){$completed[$key]=$call}else{
    if($process.status-eq 'completed'){throw 'Completed benchmark dropped its parser'}
    $censored+=[pscustomobject]@{fixture=$outer[1];kind=$outer[2];sample=$outer[3];phase=$outer[4];call=$call;segment=$segment;reason='dropped'}
   }
    if($p[3]-eq 'complete'){$confirmedSegments[($key+'|'+$call+'|'+$segment)]=$true}
   $segment=$null
  }
 }
 if($null-ne $segment){
  if($process.status-eq 'completed'){throw 'Completed process left parser phase open'}
  $censored+=[pscustomobject]@{fixture=$outer[1];kind=$outer[2];sample=$outer[3];phase=$outer[4];call=$call;segment=$segment;reason=$process.status}
 }
 if($process.status-in @('timeout','memory_limit','failed')-and $null-ne $outer-and $outer[5]-eq 'parse'){$openOuter[(@($outer[1],$outer[2],$outer[3],$outer[4])-join '|')]=$true}
}
$outerKeys=@{}
foreach($outer in $outerRows){
 $key=@($outer.fixture,$outer.kind,$outer.sample,$outer.phase)-join '|'
 if($outerKeys.ContainsKey($key)-or -not $completed.ContainsKey($key)){throw 'Missing/duplicate completed outer parser invocation'}
 $outerKeys[$key]=$true
}
foreach($key in $completed.Keys){if(-not $outerKeys.ContainsKey($key)-and -not $openOuter.ContainsKey($key)){throw 'Completed parser has no completed/open outer parse'}}
if(@($rows|Group-Object fixture,kind,sample,phase,stage|Where-Object Count -gt 1).Count){throw 'Duplicate parser aggregate identity'}
if($rows.Count){$rows|Export-Csv (Join-Path $Directory 'parser-metrics.csv') -NoTypeInformation -Encoding utf8}else{'"fixture","kind","sample","phase","call","segment","stage","ns","calls"'|Set-Content (Join-Path $Directory 'parser-metrics.csv')}
if($censored.Count){$censored|Export-Csv (Join-Path $Directory 'parser-censored.csv') -NoTypeInformation -Encoding utf8}else{'"fixture","kind","sample","phase","call","segment","reason"'|Set-Content (Join-Path $Directory 'parser-censored.csv')}
$summary=@(foreach($group in ($rows|Where-Object{
 $_.kind-eq 'sample'-and $confirmedSegments.ContainsKey((@($_.fixture,$_.kind,$_.sample,$_.phase,$_.call,$_.segment)-join '|'))
}|Group-Object fixture,phase,stage)){
 $first=$group.Group[0];$values=@($group.Group|ForEach-Object{[double]$_.ns/1e6}|Sort-Object);$counts=@($group.Group|ForEach-Object{[long]$_.calls}|Sort-Object);$middle=[int][Math]::Floor($values.Count/2)
 [pscustomobject]@{fixture=$first.fixture;phase=$first.phase;stage=$first.stage;completed_samples=$values.Count;min_ms=$values[0];median_ms=if($values.Count%2){$values[$middle]}else{($values[$middle-1]+$values[$middle])/2};max_ms=$values[-1];min_calls=$counts[0];max_calls=$counts[-1]}
})
if($summary.Count){$summary|Sort-Object fixture,phase,stage|Export-Csv (Join-Path $Directory 'parser-summary.csv') -NoTypeInformation -Encoding utf8}else{'"fixture","phase","stage","completed_samples","min_ms","median_ms","max_ms","min_calls","max_calls"'|Set-Content (Join-Path $Directory 'parser-summary.csv')}
[pscustomobject]@{metric_rows=$rows.Count;completed_vendor_calls=$completed.Count;completed_outer_calls=$outerKeys.Count;censored_phases=$censored.Count;unidentified_tails=$unknown}|ConvertTo-Json -Compress
