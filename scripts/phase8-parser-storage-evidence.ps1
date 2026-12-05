#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-edit-costs-evidence.ps1)
function Get-Phase8ParserStorageBaselineBudgets {
 # Fixed PR39 x64/Rust1.90 workload budgets; general comparisons may retain
 # rejected experiments, but a published parser-only result needs this baseline.
 @{
  'control-10kb-baseline'=@('mixed-10kb','total',3008,892223)
  'control-100kb-baseline'=@('mixed-100kb','total',27583,8440871)
  'edit-0-total-baseline'=@('mixed-1mb','total',272102,94770267)
  'edit-1-total-baseline'=@('mixed-1mb','total',272102,94770267)
  'edit-0-stages-baseline'=@('mixed-1mb','stages',272702,94790843)
  'edit-1-stages-baseline'=@('mixed-1mb','stages',272702,94790843)
 }
}
function Assert-Phase8ParserStorageBaselineOccurrence {
 param([object[]]$Rows,[string]$Cohort,[string]$Fixture,[string]$Role)
 $budgets=Get-Phase8ParserStorageBaselineBudgets
 if(-not $budgets.ContainsKey($Cohort)){throw 'Edit-cost PR39 baseline occurrence cohort differs'}
 $e=$budgets[$Cohort];$control=$Cohort.StartsWith('control-',[StringComparison]::Ordinal)
 $expected=if($control){@('warmup/0','sample/0','sample/1','sample/2')}else{@('sample/0')}
 $edits=@($Rows|Where-Object stage -CEQ edit_total);$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($Fixture-cne $e[0]-or $Role-cne $e[1]-or $edits.Count-ne $expected.Count){throw 'Edit-cost PR39 baseline occurrence membership differs'}
 foreach($row in $edits){
  $key=$row.kind+'/'+$row.sample
  if($key-cnotin $expected-or -not $seen.Add($key)){throw 'Edit-cost PR39 baseline occurrence identity differs'}
  $requests=(ConvertTo-Phase8EditCostNumber ([string]$row.allocations))+(ConvertTo-Phase8EditCostNumber ([string]$row.reallocations))
  $bytes=ConvertTo-Phase8EditCostNumber ([string]$row.bytes_allocated)
  # PR39's first warmup has one additional448-byte request on each control.
  $extra=if($row.kind-ceq 'warmup'){1}else{0}
  if($requests-ne $e[2]+$extra-or $bytes-ne $e[3]+448*$extra){throw 'Edit-cost PR39 baseline occurrence request/byte budget differs'}
 }
}
function Assert-Phase8ParserStorageBaseline {
 param([object[]]$Roots)
 $expected=Get-Phase8ParserStorageBaselineBudgets
 $rows=@($Roots|Where-Object {$_.measurement-ceq 'allocation'-and $_.policy-ceq 'baseline'})
 if($Roots.Count-ne 24-or $rows.Count-ne 6){throw 'Edit-cost PR39 baseline membership differs'}
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($row in $rows){
  if(-not $expected.ContainsKey($row.cohort)-or -not $seen.Add($row.cohort)){throw 'Edit-cost PR39 baseline cohort differs'}
  $e=$expected[$row.cohort]
  $requests=ConvertTo-Phase8EditCostNumber ([string]$row.requests);$bytes=ConvertTo-Phase8EditCostNumber ([string]$row.bytes_allocated)
  if($row.fixture-cne $e[0]-or $row.role-cne $e[1]-or $requests-ne $e[2]-or $bytes-ne $e[3]){throw 'Edit-cost PR39 baseline request/byte budget differs'}
 }
}
