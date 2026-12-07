#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
$failures=[Collections.Generic.List[string]]::new();$cases=0
function ReviewRecords([string]$Prefix,[string]$Cohort,[int]$Protocol){
 $dir=Join-Path $repo "docs/performance/2026-12-04-$Prefix-cpu/$Cohort"
 @{Lines=[IO.File]::ReadAllLines((Join-Path $dir stdout.log));Cpu=@(Import-Csv (Join-Path $dir cpu.csv));Capture=(Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable);Process=(Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable);Protocol=$Protocol}
}

# Splat explicitly, rather than relying on position for dictionary arguments.
$request=ReviewRecords edit-source edit-0-total-baseline 1;$v1=Read-Phase8EditCostRecords @request
if('reveal_heap_bytes'-cin $v1.proofs[0].PSObject.Properties.Name){$failures.Add('V1 exposed unmeasured reveal column')};$cases++
foreach($fault in @('zero','before-zero','redistribute')){
 $r=ReviewRecords grapheme-reveal edit-0-stages-optimized 2
 for($i=0;$i-lt $r.Lines.Count;$i++){
  $p=$r.Lines[$i]-split ','
  if($fault-ceq 'zero'-and $p[0]-ceq 'PROOF'-and $p[5]-ceq 'edit'){$p[23]='0'}
  if($fault-ceq 'before-zero'-and $p[0]-ceq 'PROOF'-and $p[5]-ceq 'before'){$p[23]='0'}
  if($fault-ceq 'redistribute'-and $p[0]-ceq 'ROW'){
   if($p[7]-ceq 'reveal.assign'){$queries=$p[25];$p[25]='0';$p[26]='30169';$p[27]='47409'}
   if($p[7]-ceq 'reveal.collect'){$p[25]=$queries;$p[26]='0';$p[27]='0'}
  }
  $r.Lines[$i]=$p-join ','
 }
 $failed=$false;try{Read-Phase8EditCostRecords @r|Out-Null}catch{if($_.Exception.Message-notlike '*Edit-cost*'){throw};$failed=$true}
 if(-not $failed){$failures.Add("V2 accepted $fault")};$cases++
}
foreach($flag in @('optimization_accepted','cpu_speedup_claim')){
 $r=@{complete=$true;cohorts=24;optimization_accepted=$true;cpu_speedup_claim=$false};$r[$flag]=-not $r[$flag]
 $failed=$false
 try{Assert-Phase8TraversalPublishedVerdict $r}catch{if($_.Exception.Message-like '*Edit-cost*'){$failed=$true}else{$failures.Add("Published assertion unavailable: $($_.Exception.Message)")}}
 if(-not $failed){$failures.Add("Published CI accepted wrong $flag")};$cases++
}
if(-not (Get-Command (Join-Path $PSScriptRoot phase8-edit-costs-audit.ps1)).Parameters.ContainsKey('ScratchRoot')){$failures.Add('Shared suite has no explicit scratch root')};$cases++
if($failures.Count){$failures|Write-Output;throw "Edit-cost final review regression failures: $($failures.Count)"}
Write-Output "PASS: $cases final review attribution/capacity/V1/published/scratch cases"
