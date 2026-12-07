#Requires -Version 7.3
param(
 [string]$CpuEvidence='docs/performance/2026-12-04-group-parse-scan-cpu',
 [string]$AllocationEvidence='docs/performance/2026-12-04-group-parse-scan-allocation'
)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
$left=[IO.Path]::GetFullPath((Join-Path $repo $CpuEvidence));$right=[IO.Path]::GetFullPath((Join-Path $repo $AllocationEvidence))
$cases=0;$accepted=[Collections.Generic.List[string]]::new()
function Reject-ReviewCase([string]$Name,[scriptblock]$Action){
 $script:cases++
 try{& $Action|Out-Null;$script:accepted.Add($Name)}catch{if($_.Exception.Message-notlike '*Edit-cost*'){throw}}
}
foreach($kind in @('cpu','allocation')){
 $lines=[IO.File]::ReadAllLines((Join-Path $left ($kind+'-cargo.jsonl')))
 $null=Get-Phase8EditCostArtifact -Lines $lines -Measurement $kind -Protocol 3;$cases++
 Reject-ReviewCase "$kind/truncated-dependencies" {Get-Phase8EditCostArtifact -Lines $lines[($lines.Count-2)..($lines.Count-1)] -Measurement $kind -Protocol 3}
 foreach($target in @('mdedit_core','mdedit_markdown','mdedit_live','pulldown_cmark')){
  foreach($fault in @('missing','duplicate','extra-feature','wrong-kind','debug','test')){
   $bad=[Collections.Generic.List[string]]::new()
   foreach($line in $lines){
    $r=$line|ConvertFrom-Json -AsHashtable
    if($r.reason-ceq 'compiler-artifact'-and $r.target.name-ceq $target){
     if($fault-ceq 'missing'){continue}
     if($fault-ceq 'duplicate'){$bad.Add($line)}
     switch($fault){
      extra-feature{$r.features+=@($(if($target-ceq 'mdedit_markdown'){'streaming-parse-profiling'}else{'unexpected-feature'}))}
      wrong-kind{$r.target.kind=@('bin')}
      debug{$r.profile.debug_assertions=$true}
      test{$r.profile.test=$true}
     }
     $line=$r|ConvertTo-Json -Depth 20 -Compress
    }
    $bad.Add($line)
   }
   Reject-ReviewCase "$kind/$target/$fault" {Get-Phase8EditCostArtifact -Lines $bad -Measurement $kind -Protocol 3}
  }
 }
}
function Read-ReviewWire([string[]]$Lines,[string]$Directory){
 Read-Phase8EditCostRecords -Lines $Lines -Cpu @(Import-Csv (Join-Path $Directory cpu.csv)) -Capture (Get-Content (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable) -Process (Get-Content (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable) -Protocol 3
}
foreach($side in @($left,$right)){
 $dir=Join-Path $side control-10kb-optimized;$lines=[IO.File]::ReadAllLines((Join-Path $dir stdout.log))
 $null=Read-ReviewWire $lines $dir;$cases++
 foreach($occurrence in @('sample','warmup')){
  $bad=@(foreach($line in $lines){$p=$line-split ',';if($p[0]-ceq 'ROW'-and $p[5]-ceq $occurrence-and $p[6]-ceq '0'-and $p[7]-ceq 'edit_total'){$p[31]=[string]([long]$p[31]+17)};$p-join ','})
  Reject-ReviewCase "$([IO.Path]::GetFileName($side))/$occurrence-work-hidden-by-median" {Read-ReviewWire $bad $dir}
 }
 $dir=Join-Path $side edit-0-total-optimized;$lines=[IO.File]::ReadAllLines((Join-Path $dir stdout.log))
 $bad=@(foreach($line in $lines){$p=$line-split ',';if($p[0]-ceq 'ROW'-and $p[7]-ceq 'edit_total'){$p[35]='16385'};$p-join ','})
 Reject-ReviewCase "$([IO.Path]::GetFileName($side))/scan-output-policy" {Read-ReviewWire $bad $dir}
 $bad=@(foreach($line in $lines){$p=$line-split ',';if($p[0]-ceq 'PROOF'-and $p[5]-cin @('before','reset')){$p[24]='0'};$p-join ','})
 Reject-ReviewCase "$([IO.Path]::GetFileName($side))/original-zero-heap" {Read-ReviewWire $bad $dir}
 $bad=@(foreach($line in $lines){$p=$line-split ',';if($p[0]-ceq 'PROOF'-and $p[5]-cin @('before','reset')){$p[24]='72'};$p-join ','})
 Reject-ReviewCase "$([IO.Path]::GetFileName($side))/original-sub-fixture-heap" {Read-ReviewWire $bad $dir}
}
$roots=@(Import-Csv (Join-Path $left roots.csv))+@(Import-Csv (Join-Path $right roots.csv))
foreach($r in $roots){foreach($p in $r.PSObject.Properties){if($p.Value-cmatch '^[0-9]+$'){$p.Value=[long]$p.Value}}}
if(-not (Get-Phase8EditCostComparison $roots -Protocol 3).optimization_accepted){throw 'Canonical V3 comparison no longer accepted'};$cases++
$bad=($roots|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable
foreach($r in $bad|Where-Object cohort -CEQ edit-0-total-optimized){$r.scan_match_slots=16385}
Reject-ReviewCase 'paired-regressed-scan-slots' {if((Get-Phase8EditCostComparison $bad -Protocol 3).optimization_accepted){return};throw 'Edit-cost regressed output rejected'}
$proofs=@(Import-Csv (Join-Path $left proofs.csv))+@(Import-Csv (Join-Path $right proofs.csv))
Assert-Phase8EditCostProofAgreement $proofs -Protocol 3;$cases++
foreach($fault in @('zero','sub-fixture','regression')){
 $bad=($proofs|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable
 foreach($p in $bad|Where-Object {$_.fixture-ceq 'mixed-1mb'-and $_.policy-ceq 'optimized'-and $_.point-cin @('before','reset')}){$p.extension_heap_bytes=switch($fault){zero{0}'sub-fixture'{72}regression{2653669}}}
 Reject-ReviewCase "original-proof-agreement/$fault" {Assert-Phase8EditCostProofAgreement $bad -Protocol 3}
}
if($accepted.Count){$accepted|ForEach-Object {Write-Output "ACCEPTED malformed review case: $_"};throw "Edit-cost final review regressions: $($accepted.Count) of $cases cases still accepted"}
Write-Output "PASS: $cases group parse scan final review provenance/occurrence/storage cases"
