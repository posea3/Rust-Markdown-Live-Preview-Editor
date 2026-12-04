function Read-Phase8ConstructorLatency {
 param([Parameter(Mandatory)][string]$Text)
 if(-not $Text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'Constructor log has an unconfirmed tail'}
 $text=$Text.Replace("`r`n","`n")
 $envelope='\A(?:   Compiling [^\n]+\n)*    Finished `release` profile \[optimized\] target\(s\) in [0-9.]+s\n     Running unittests [^\n]+\n\nrunning 1 test\ntest pulldown::latency_kernel_tests::tag_payload_latency_kernel \.\.\. (ctor,[^\n]+\n(?:ctor,[^\n]+\n){39})ok\n\ntest result: ok\. 1 passed; 0 failed; 0 ignored; 0 measured; [0-9]+ filtered out; finished in [0-9.]+s\n\n?\z'
 if($text-cnotmatch $envelope){
  throw 'Constructor release/test completion differs'
 }
 $rows=[Collections.Generic.List[object]]::new()
 foreach($line in ($text-split "`n")){
  if(-not $line.Contains('ctor,')){continue}
  if($line-cnotmatch '^(?:test pulldown::latency_kernel_tests::tag_payload_latency_kernel \.\.\. )?ctor,([0-9]+),([0-9]+),([0-9]+),([0-9]+),([0-9]+)$'){throw 'Constructor record is malformed'}
  $parts=@($Matches[1],$Matches[2],$Matches[3],$Matches[4],$Matches[5])
  $values=@(foreach($part in $parts){$n=0L;if(-not [long]::TryParse($part,[ref]$n)){throw 'Constructor integer overflows'};$n})
  $index=$rows.Count;$round=[int][Math]::Floor($index/4);$position=$index%4
  if($index-ge 40-or $parts[0]-cne [string]$round-or $parts[1]-cne [string]$position-or $parts[2]-cne [string](($round+$position)%4)-or $parts[3]-cne '200000'-or $values[4]-le 0){throw 'Constructor ordered membership/rotation/call count differs'}
  $rows.Add([pscustomobject]@{round=$round;position=$position;case=[int]$values[2];calls=200000;ns=$values[4]})
 }
 if($rows.Count-ne 40){throw 'Constructor membership is incomplete'}
 $names=@('heading_empty','quote_plain','list_unordered','quote_typed')
 $summary=@(for($case=0;$case-lt 4;$case++){
  $values=@($rows|Where-Object {$_.case-eq $case-and $_.round-ge 2}|ForEach-Object {[decimal]$_.ns/200000}|Sort-Object)
  [pscustomobject]@{case=$case;name=$names[$case];samples=$values.Count;calls_per_observation=200000;min_ns_per_call=$values[0];median_ns_per_call=(($values[3]+$values[4])/2);max_ns_per_call=$values[-1]}
 })
 return [pscustomobject]@{observations=$rows.Count;summary=$summary}
}
