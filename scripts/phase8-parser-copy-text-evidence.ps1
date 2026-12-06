#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-edit-costs-evidence.ps1)
function Get-Phase8ParserCopyTextBaselineBudgets {
 # Fixed PR40 x64/Rust1.90 workload budgets; general comparisons may retain
 # rejected experiments, but a published parser-only result needs this baseline.
 @{
  'control-10kb-baseline'=@('mixed-10kb','total',2882,836735)
  'control-100kb-baseline'=@('mixed-100kb','total',26297,8378663)
  'edit-0-total-baseline'=@('mixed-1mb','total',259182,87858027)
  'edit-1-total-baseline'=@('mixed-1mb','total',259182,87858027)
  'edit-0-stages-baseline'=@('mixed-1mb','stages',259782,87878603)
  'edit-1-stages-baseline'=@('mixed-1mb','stages',259782,87878603)
 }
}
function Assert-Phase8ParserCopyTextBaselineOccurrence {
 param([object[]]$Rows,[string]$Cohort,[string]$Fixture,[string]$Role)
 $budgets=Get-Phase8ParserCopyTextBaselineBudgets
 if(-not $budgets.ContainsKey($Cohort)){throw 'Edit-cost PR40 baseline occurrence cohort differs'}
 $e=$budgets[$Cohort];$control=$Cohort.StartsWith('control-',[StringComparison]::Ordinal)
 $expected=if($control){@('warmup/0','sample/0','sample/1','sample/2')}else{@('sample/0')}
 $edits=@($Rows|Where-Object stage -CEQ edit_total);$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($Fixture-cne $e[0]-or $Role-cne $e[1]-or $edits.Count-ne $expected.Count){throw 'Edit-cost PR40 baseline occurrence membership differs'}
 foreach($row in $edits){
  $key=$row.kind+'/'+$row.sample
  if($key-cnotin $expected-or -not $seen.Add($key)){throw 'Edit-cost PR40 baseline occurrence identity differs'}
  $requests=(ConvertTo-Phase8EditCostNumber ([string]$row.allocations))+(ConvertTo-Phase8EditCostNumber ([string]$row.reallocations))
  $bytes=ConvertTo-Phase8EditCostNumber ([string]$row.bytes_allocated)
  # PR40's first warmup has one additional448-byte request on each control.
  $extra=if($row.kind-ceq 'warmup'){1}else{0}
  if($requests-ne $e[2]+$extra-or $bytes-ne $e[3]+448*$extra){throw 'Edit-cost PR40 baseline occurrence request/byte budget differs'}
 }
}
function Assert-Phase8ParserCopyTextBaseline {
 param([object[]]$Roots)
 $expected=Get-Phase8ParserCopyTextBaselineBudgets
 $rows=@($Roots|Where-Object {$_.measurement-ceq 'allocation'-and $_.policy-ceq 'baseline'})
 if($Roots.Count-ne 24-or $rows.Count-ne 6){throw 'Edit-cost PR40 baseline membership differs'}
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($row in $rows){
  if(-not $expected.ContainsKey($row.cohort)-or -not $seen.Add($row.cohort)){throw 'Edit-cost PR40 baseline cohort differs'}
  $e=$expected[$row.cohort]
  $requests=ConvertTo-Phase8EditCostNumber ([string]$row.requests);$bytes=ConvertTo-Phase8EditCostNumber ([string]$row.bytes_allocated)
  if($row.fixture-cne $e[0]-or $row.role-cne $e[1]-or $requests-ne $e[2]-or $bytes-ne $e[3]){throw 'Edit-cost PR40 baseline request/byte budget differs'}
 }
}
