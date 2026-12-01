function Assert-Phase8LatencyIdentity($Left,$Right){
 foreach($field in @('fixture','source_bytes','source_digest','syntax_digest','node_bytes','root_children')){if([string]$Left.$field-cne [string]$Right.$field){throw "Latency semantic identity differs: $field"}}
}
function Get-Phase8LatencyWaitBound([decimal]$SampleWallNs,$ProcessCpuMs,[bool]$Complete){
 if(-not $Complete){return $null}
 $cpu=0.0;if(-not [double]::TryParse([string]$ProcessCpuMs,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$cpu)-or -not [double]::IsFinite($cpu)-or $cpu-lt 0-or $SampleWallNs-lt 0){throw 'Invalid CPU/wall observation'}
 # Counter-relative bound, with two observed Windows15.625ms ticks as margin.
 # Whole-process CPU includes setup/verification/warmups, unlike sample wall.
 return [Math]::Max([decimal]0,$SampleWallNs/1000000-[decimal]$cpu-[decimal]31.25)
}
function Get-Phase8LatencySchedule {
 function Row($name,$experiment,$kind,$policy,$role,$fixture,$samples,$warmups,$block=-1,$position=-1){[pscustomobject]@{cohort=$name;experiment=$experiment;kind=$kind;policy=$policy;role=$role;fixture=$fixture;samples=$samples;warmups=$warmups;block=$block;position=$position}}
 $orders=@(@('old','canonical','math','current'),@('canonical','current','old','math'),@('math','old','current','canonical'),@('current','math','canonical','old'))
 foreach($role in @('normal','stage')){for($b=0;$b-lt 4;$b++){for($p=0;$p-lt 4;$p++){$policy=$orders[$b][$p];Row "factor-$role-$b-$policy" factorial kernel $policy $role mixed-1mb 20 2 $b $p}}}
 foreach($role in @('normal','stage')){foreach($fixture in @('mixed-100kb','single-line','metadata-dense')){foreach($policy in @('old','current')){Row "control-$role-$fixture-$policy" factorial kernel $policy $role $fixture 10 2}}}
 foreach($policy in @('old','current')){Row "scale-normal-$policy" factorial kernel $policy normal mixed-10mb 3 1}
 foreach($pair in @(@('a1','old'),@('b1','current'),@('b2','current'),@('a2','old'))){Row ('pipeline-'+$pair[0]) factorial pipeline $pair[1] normal mixed-1mb 5 1}
 foreach($experiment in @('inline','pinned')){
  $after=if($experiment-ceq 'inline'){'inline'}else{'outline'};$prefix=if($experiment-ceq 'inline'){'opt'}else{'pinned'}
  $orders=@(@('baseline',$after),@($after,'baseline'),@($after,'baseline'),@('baseline',$after))
  foreach($role in @('normal','stage')){for($b=0;$b-lt 4;$b++){for($p=0;$p-lt 2;$p++){if($experiment-ceq 'pinned'-and $role-ceq 'stage'-and ($b-ne 0-or $p-ne 0)){continue};$policy=$orders[$b][$p];Row "$prefix-$role-$b-$policy" $experiment kernel $policy $role mixed-1mb 20 2 $b $p}}}
  if($experiment-ceq 'inline'){foreach($pair in @(@('a1','baseline'),@('b1','inline'),@('b2','inline'),@('a2','baseline'))){Row ('optpipe-'+$pair[0]) inline pipeline $pair[1] normal mixed-1mb 5 1}}
 }
 $orders=@(@('baseline','cgu1'),@('cgu1','baseline'),@('cgu1','baseline'),@('baseline','cgu1'))
 foreach($experiment in @('cgu1','confirm')){for($b=0;$b-lt 4;$b++){for($p=0;$p-lt 2;$p++){$policy=$orders[$b][$p];Row "$experiment-normal-$b-$policy" $experiment kernel $policy normal mixed-1mb 20 2 $b $p}}}
 foreach($pair in @(@('a1','baseline'),@('b1','cgu1'),@('b2','cgu1'),@('a2','baseline'))){Row ('cgupipe-'+$pair[0]) cgu1 pipeline $pair[1] normal mixed-1mb 5 1}
 $orders=@(@('batch','between'),@('between','batch'),@('between','batch'),@('batch','between'))
 for($b=0;$b-lt 4;$b++){for($p=0;$p-lt 2;$p++){$mode=$orders[$b][$p];Row "output-normal-$b-$mode" output kernel $mode normal mixed-1mb 20 2 $b $p}}
}
function Assert-Phase8LatencySchedule($Rows){
 $expected=@(Get-Phase8LatencySchedule)
 if(@($Rows).Count-ne $expected.Count){throw 'Latency cohort membership differs'}
 for($index=0;$index-lt $expected.Count;$index++){foreach($field in @('cohort','experiment','kind','policy','role','fixture','samples','warmups','block','position')){if([string]$Rows[$index].$field-cne [string]$expected[$index].$field){throw "Latency cohort schedule differs: $index/$field"}}}
}
