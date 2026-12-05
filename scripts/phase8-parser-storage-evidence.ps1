#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-edit-costs-evidence.ps1)
function Assert-Phase8ParserStorageBaseline {
 param([object[]]$Roots)
 # Fixed PR39 x64/Rust1.90 workload budgets; general comparisons may retain
 # rejected experiments, but a published parser-only result needs this baseline.
 $expected=@{
  'control-10kb-baseline'=@('mixed-10kb','total',3008,892223)
  'control-100kb-baseline'=@('mixed-100kb','total',27583,8440871)
  'edit-0-total-baseline'=@('mixed-1mb','total',272102,94770267)
  'edit-1-total-baseline'=@('mixed-1mb','total',272102,94770267)
  'edit-0-stages-baseline'=@('mixed-1mb','stages',272702,94790843)
  'edit-1-stages-baseline'=@('mixed-1mb','stages',272702,94790843)
 }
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
