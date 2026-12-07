#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-edit-costs.ps1)
function Get-Phase8EditCostSchedule {
 foreach($r in @(@('10kb','baseline',0),@('10kb','optimized',1),@('100kb','optimized',0),@('100kb','baseline',1))){
  [pscustomobject]@{cohort=('control-'+$r[0]+'-'+$r[1]);fixture=('mixed-'+$r[0]);role='total';policy=$r[1];samples=3;warmups=1;block=-1;position=$r[2]}
 }
 for($block=0;$block-lt 2;$block++){
  $roles=if($block-eq 0){@('total','stages')}else{@('stages','total')};$policies=if($block-eq 0){@('baseline','optimized')}else{@('optimized','baseline')}
  foreach($role in $roles){for($position=0;$position-lt 2;$position++){
   $policy=$policies[$position];[pscustomobject]@{cohort="edit-$block-$role-$policy";fixture='mixed-1mb';role=$role;policy=$policy;samples=1;warmups=0;block=$block;position=$position}
  }}
 }
}
function Get-Phase8EditCostComparison {
 param([object[]]$Roots,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 $schedule=@(Get-Phase8EditCostSchedule);$map=@{}
 if($Roots.Count-ne 24){throw 'Edit-cost complete CPU/allocation membership differs'}
 foreach($r in $Roots){
  $s=@($schedule|Where-Object cohort -CEQ $r.cohort)
  $key=$r.measurement+'/'+$r.cohort
  if($s.Count-ne 1-or $r.measurement-cnotin @('cpu','allocation')-or $map.ContainsKey($key)){throw 'Edit-cost comparison identity/duplicate differs'}
  foreach($field in @('policy','fixture','role')){if($r.$field-cne $s[0].$field){throw 'Edit-cost comparison schedule differs'}}
  foreach($field in @('process_ns','wall_ns','requests','bytes_allocated','source_calls','source_input_bytes','source_chunks','projection_capacity','stop_capacity','widget_heap_bytes','display_capacity')){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$field)}
  if($Protocol-ge 2){foreach($field in @('reveal_heap_bytes','owner_queries','reveal_groups')+$(if($Protocol-ge 3){@('extension_heap_bytes','parse_events','parse_nodes','scan_candidates','scan_accepted','inline_groups','reveal_slots','scan_match_slots')}else{@()})){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$field)}}
  $bytes=if($s[0].fixture-ceq 'mixed-10kb'){10000}elseif($s[0].fixture-ceq 'mixed-100kb'){100000}else{1000000}
  if($r.source_calls-ne 5-or $r.source_input_bytes-ne 5*($bytes+1)-or $r.source_chunks-lt 5-or -not $r.semantics){throw 'Edit-cost comparison source work differs'}
  if($Protocol-ge 3){
   if($r.parse_events-le 0-or $r.parse_nodes-le 1-or $r.parse_nodes-gt [decimal]$r.parse_events+1-or $r.scan_accepted-le 0-or $r.scan_accepted-gt $r.scan_candidates-or $r.scan_match_slots-lt $r.scan_accepted){throw 'Edit-cost root parse/scan work bounds differ'}
   if($r.scan_match_slots-ne (Get-Phase8EditCostScanSlots $r.scan_accepted $r.policy -Protocol $Protocol)){throw 'Edit-cost root scan storage policy differs'}
   if($r.inline_groups-gt $r.reveal_groups-or ($Protocol-eq 3-and $r.policy-ceq 'baseline'-and $r.inline_groups-ne 0)-or [decimal]$r.reveal_slots+$r.inline_groups-ne $r.owner_queries-or [decimal]$r.reveal_heap_bytes-ne [decimal]$r.reveal_groups*40+[decimal]$r.reveal_slots*12-or [decimal]$r.extension_heap_bytes-lt [decimal]$r.scan_match_slots*72){throw 'Edit-cost root retained proof disagrees with work/layout'}
  }
  $map[$key]=$r
 }
 foreach($s in $schedule){
  $a=$map['cpu/'+$s.cohort];$b=$map['allocation/'+$s.cohort]
  if($Protocol-ge 3){foreach($field in @('inline_groups','reveal_slots','scan_match_slots','reveal_heap_bytes','extension_heap_bytes')){if($a.$field-ne $b.$field){throw 'Edit-cost CPU/allocation retained work differs'}}}
  if($a.semantics-cne $b.semantics-or $a.source_chunks-ne $b.source_chunks){throw 'Edit-cost CPU/allocation semantic work differs'}
 }
 foreach($fixture in @('mixed-10kb','mixed-100kb','mixed-1mb')){
  $group=@($Roots|Where-Object fixture -CEQ $fixture)
  foreach($field in @('semantics','source_calls','source_input_bytes','source_chunks')){if(@($group|ForEach-Object {[string]$_.$field}|Select-Object -Unique).Count-ne 1){throw 'Edit-cost fixture semantic work differs across controls/roles/blocks'}}
  if($Protocol-ge 2){foreach($field in @('owner_queries','reveal_groups')+$(if($Protocol-ge 3){@('parse_events','parse_nodes','scan_candidates','scan_accepted')}else{@()})){if(@($group|ForEach-Object {[string]$_.$field}|Select-Object -Unique).Count-ne 1){throw 'Edit-cost traversal work differs across policies/roles/kinds'}}}
  if($Protocol-ge 3){foreach($policy in @('baseline','optimized')){
   $samePolicy=@($group|Where-Object policy -CEQ $policy)
   foreach($field in @('inline_groups','reveal_slots','scan_match_slots')){if(@($samePolicy|ForEach-Object {[string]$_.$field}|Select-Object -Unique).Count-ne 1){throw 'Edit-cost equivalent output storage differs across roles/blocks/kinds'}}
  }}
  if($Protocol-ge 4){foreach($field in @('inline_groups','reveal_slots','scan_match_slots','reveal_heap_bytes','extension_heap_bytes')){
   if(@($group|ForEach-Object {[string]$_.$field}|Select-Object -Unique).Count-ne 1){throw 'Edit-cost PR39 group/scan baseline differs across parser policies'}
  }}
 }
 $pairs=[Collections.Generic.List[object]]::new()
 foreach($block in 0..1){foreach($role in @('total','stages')){
  $a=$map["cpu/edit-$block-$role-baseline"];$b=$map["cpu/edit-$block-$role-optimized"]
  $aa=$map["allocation/edit-$block-$role-baseline"];$bb=$map["allocation/edit-$block-$role-optimized"]
  foreach($two in @(@($a,$b),@($aa,$bb))){if($two[0].semantics-cne $two[1].semantics-or $two[0].source_chunks-ne $two[1].source_chunks){throw 'Edit-cost paired semantics/work differ'}}
  $saved=([decimal]$a.process_ns-[decimal]$b.process_ns)/1000000
  $capacity=$true;foreach($field in @('projection_capacity','stop_capacity','widget_heap_bytes','display_capacity')+$(if($Protocol-ge 2){@('reveal_heap_bytes')+$(if($Protocol-ge 3){@('extension_heap_bytes','scan_match_slots')}else{@()})}else{@()})){$capacity=$capacity-and [long]$bb.$field-le [long]$aa.$field}
  $pairs.Add([pscustomobject]@{block=$block;role=$role;baseline_cpu_ms=([decimal]$a.process_ns/1000000);optimized_cpu_ms=([decimal]$b.process_ns/1000000);cpu_saved_ms=$saved;cpu_non_regression=($saved-ge -31.25);baseline_requests=[long]$aa.requests;optimized_requests=[long]$bb.requests;baseline_bytes=[long]$aa.bytes_allocated;optimized_bytes=[long]$bb.bytes_allocated;allocation_reduction=([long]$bb.requests-lt [long]$aa.requests-and [long]$bb.bytes_allocated-lt [long]$aa.bytes_allocated);capacity_non_regression=$capacity;baseline_wall_ms=([decimal]$a.wall_ns/1000000);optimized_wall_ms=([decimal]$b.wall_ns/1000000)})
 }}
 $total=@($pairs|Where-Object role -CEQ total)
 $baseline=([decimal]$total[0].baseline_cpu_ms+[decimal]$total[1].baseline_cpu_ms)/2;$optimized=([decimal]$total[0].optimized_cpu_ms+[decimal]$total[1].optimized_cpu_ms)/2
 $accepted=@($total|Where-Object {-not $_.cpu_non_regression-or -not $_.allocation_reduction-or -not $_.capacity_non_regression}).Count-eq 0-and $optimized-$baseline-le 31.25
 $result=[pscustomobject]@{complete=$true;cohorts=24;optimization_accepted=$accepted;cpu_speedup_claim=($accepted-and $baseline-gt 0-and @($total|Where-Object cpu_saved_ms -LE 31.25).Count-eq 0-and ($baseline-$optimized)/$baseline-ge 0.1);median_baseline_cpu_ms=$baseline;median_optimized_cpu_ms=$optimized;total_pairs=$total;pairs=$pairs.ToArray();max_cpu_increase_ms=31.25;required_cpu_saving_ms_exclusive=31.25;required_cpu_reduction_percent=10}
 if($Protocol-eq 5){$result|Add-Member matched_cpu_thresholds_met $result.cpu_speedup_claim;$result.cpu_speedup_claim=$false;$result|Add-Member cpu_baseline_kind 'shared-private-text-adapter'}
 $result
}
function Assert-Phase8EditCostProofAgreement {
 param([object[]]$Proofs,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 if(-not $Proofs.Count){throw 'Edit-cost proof states missing'}
 $states=@{};$retained=@{};$retentionRows=@{}
 $retainedFields=@('projection_capacity','stop_capacity','widget_heap_bytes','display_capacity','reveal_heap_bytes')+$(if($Protocol-ge 3){@('extension_heap_bytes')}else{@()})
 foreach($proof in $Proofs){
  if($proof.fixture-cnotin @('mixed-10kb','mixed-100kb','mixed-1mb')-or $proof.point-cnotin @('before','edit','reset')){throw 'Edit-cost logical proof identity differs'}
  $state=if($proof.point-ceq 'edit'){'edited'}else{'original'}
  $key=$proof.fixture+'/'+$state
  $semantic=@(foreach($field in @('source_bytes','source_digest','display_bytes','display_digest','projection_digest','caret_digest','stops','widgets')+$(if($Protocol-ge 3){@('extension_digest')}else{@()})){[string]$proof.$field})-join '|'
  if($states.ContainsKey($key)-and $states[$key]-cne $semantic){throw 'Edit-cost logical proof state differs across all runs'}
  $states[$key]=$semantic
  if($Protocol-ge 2){
   if($proof.policy-cnotin @('baseline','optimized')){throw 'Edit-cost retained policy identity differs'}
   $retention=@(foreach($field in @('projection_capacity','stop_capacity','widget_heap_bytes','display_capacity','reveal_heap_bytes')+$(if($Protocol-ge 3){@('extension_heap_bytes')}else{@()})){[string]$proof.$field})-join '|'
   $retentionKey=$key+'/'+$proof.policy
   if($retained.ContainsKey($retentionKey)-and $retained[$retentionKey]-cne $retention){throw 'Edit-cost equivalent retained proofs differ across roles/kinds'}
   $retained[$retentionKey]=$retention
   if($Protocol-ge 3){
    foreach($field in $retainedFields){$null=ConvertTo-Phase8EditCostNumber ([string]$proof.$field)}
    if([long]$proof.extension_heap_bytes-lt (Get-Phase8EditCostExtensionMinimum $proof.fixture)){throw 'Edit-cost retained proof below fixture output storage'}
    $retentionRows[$retentionKey]=$proof
   }
  }
 }
 if($states.Count-ne 6){throw 'Edit-cost complete fixture/proof-state membership differs'}
 if($Protocol-ge 3){foreach($key in $states.Keys){
  $a=$retentionRows[$key+'/baseline'];$b=$retentionRows[$key+'/optimized']
  if($null-eq $a-or $null-eq $b){throw 'Edit-cost retained proof policy membership differs'}
  foreach($field in $retainedFields){if([long]$b.$field-gt [long]$a.$field){throw "Edit-cost paired original/edited retained budget regressed: $field"}}
  if($Protocol-ge 4){foreach($field in @('reveal_heap_bytes','extension_heap_bytes')){if([long]$a.$field-ne [long]$b.$field){throw 'Edit-cost PR39 original/edited group/scan proof differs across parser policies'}}}
 }}
}

function Assert-Phase8TraversalPublishedVerdict {
 param($Comparison,[bool]$ExpectedSpeedup=$false)
 if($Comparison.complete-isnot [bool]-or -not $Comparison.complete-or $Comparison.cohorts-ne 24-or $Comparison.optimization_accepted-isnot [bool]-or -not $Comparison.optimization_accepted-or $Comparison.cpu_speedup_claim-isnot [bool]-or $Comparison.cpu_speedup_claim-ne $ExpectedSpeedup){throw "Edit-cost published verdict differs from accepted=true/speedup=$($ExpectedSpeedup.ToString().ToLowerInvariant())/24cohorts"}
}
