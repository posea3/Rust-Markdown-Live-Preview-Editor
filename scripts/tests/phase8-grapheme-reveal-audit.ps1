#Requires -Version 7.3
param([string]$CpuEvidence,[string]$AllocationEvidence)
$ErrorActionPreference='Stop'
if(-not $CpuEvidence-or -not $AllocationEvidence){throw 'Grapheme reveal real evidence paths required'}
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$legacy=Join-Path $repo target/phase-08-edit-source-costs
$before=@(Get-ChildItem -LiteralPath $legacy -Directory -ErrorAction SilentlyContinue|ForEach-Object Name)
& (Join-Path $PSScriptRoot phase8-edit-costs-audit.ps1) -CpuEvidence $CpuEvidence -AllocationEvidence $AllocationEvidence -Protocol 2 -ScratchRoot (Join-Path $repo target/phase-08-grapheme-reveal-costs)
$after=@(Get-ChildItem -LiteralPath $legacy -Directory -ErrorAction SilentlyContinue|ForEach-Object Name)
if(@($after|Where-Object {$_-cnotin $before}).Count){throw 'Edit-cost V2 suite wrote into legacy scratch'}
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
$root=Join-Path $repo ('target/phase-08-grapheme-reveal-costs/archive-faults-'+[guid]::NewGuid().ToString('N'))
$cases=0
foreach($fault in @('version','epoch','passes','bytes','emits','queries','groups','slots','overflow','reveal-capacity')){
 $dir=Join-Path $root $fault;New-Item -ItemType Directory $dir -Force|Out-Null
 Copy-Item -LiteralPath (Resolve-Path $CpuEvidence).ProviderPath -Destination (Join-Path $dir cpu) -Recurse -Force
 Copy-Item -LiteralPath (Resolve-Path $AllocationEvidence).ProviderPath -Destination (Join-Path $dir allocation) -Recurse -Force
 $left=Join-Path $dir cpu;$right=Join-Path $dir allocation;$path=Join-Path $left edit-0-total-optimized/stdout.log
 $lines=[IO.File]::ReadAllLines($path)
 for($i=0;$i-lt $lines.Count;$i++){
  $p=$lines[$i]-split ','
  if($fault-ceq 'reveal-capacity'){
   if($p[0]-ceq 'PROOF'-and $p[5]-ceq 'edit'){$p[23]='-1';$lines[$i]=$p-join ','}
  }elseif($p[0]-ceq 'ROW'-and $p[7]-ceq 'edit_total'){
   $index=@{version=1;epoch=21;passes=22;bytes=23;emits=24;queries=25;groups=26;slots=27;overflow=28}[$fault]
   $p[$index]=if($fault-ceq 'version'){'1'}else{[string]([long]$p[$index]+1)};$lines[$i]=$p-join ','
  }
 }
 [IO.File]::WriteAllLines($path,$lines)
 $manifest=Join-Path $left raw.manifest.json;$m=Get-Content $manifest -Raw|ConvertFrom-Json -AsHashtable
 $m.files['edit-0-total-optimized/stdout.log']=(Get-FileHash $path).Hash;$m|ConvertTo-Json -Depth 6|Set-Content $manifest
 $failed=$false;try{Invoke-Phase8EditCostAudit $left $right $repo -Protocol 2|Out-Null}catch{if($_.Exception.Message-notlike '*Edit-cost*'){throw};$failed=$true}
 if(-not $failed-or (Test-Path (Join-Path $left pair-complete.json))){throw "Grapheme reveal malformed archive certified: $fault"};$cases++
}
Write-Output "PASS: $cases grapheme reveal real counter/version/capacity archive mutations"
