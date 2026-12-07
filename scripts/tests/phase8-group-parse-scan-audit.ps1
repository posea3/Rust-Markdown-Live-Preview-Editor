#Requires -Version 7.3
param([string]$CpuEvidence,[string]$AllocationEvidence,[ValidateSet(3,4,5)][int]$Protocol=3,[string]$ScratchRoot='target/phase-08-group-parse-scan-costs')
$ErrorActionPreference='Stop'
if(-not $CpuEvidence-or -not $AllocationEvidence){throw 'Group parse scan real evidence required'}
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$own=Join-Path $repo $ScratchRoot
& (Join-Path $PSScriptRoot phase8-edit-costs-audit.ps1) -CpuEvidence $CpuEvidence -AllocationEvidence $AllocationEvidence -Protocol $Protocol -ScratchRoot $own
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
$root=Join-Path $own ('archive-faults-'+[guid]::NewGuid().ToString('N'));$cases=0
foreach($fault in @('version','inline','parse-events','parse-nodes','scan-candidates','scan-accepted','scan-slots','md-epoch','md-overflow','extension-heap','extension-digest','parse-leaf','scan-leaf','cpu-cargo-truncated','allocation-cargo-feature')){
 $dir=Join-Path $root $fault;New-Item -ItemType Directory $dir -Force|Out-Null
 Copy-Item -LiteralPath (Resolve-Path $CpuEvidence).ProviderPath -Destination (Join-Path $dir cpu) -Recurse
 Copy-Item -LiteralPath (Resolve-Path $AllocationEvidence).ProviderPath -Destination (Join-Path $dir allocation) -Recurse
 $left=Join-Path $dir cpu;$right=Join-Path $dir allocation
 $cohort=if($fault-like '*leaf'){'edit-0-stages-optimized'}else{'edit-0-total-optimized'}
 $path=Join-Path $left ($cohort+'/stdout.log');$lines=[IO.File]::ReadAllLines($path)
 for($i=0;$i-lt $lines.Count;$i++){
  $p=$lines[$i]-split ','
  if($p[0]-ceq 'PROOF'-and $p[5]-ceq 'edit'){
   if($fault-ceq 'extension-heap'){$p[24]='0'}
   if($fault-ceq 'extension-digest'){$p[25]='1'}
  }
  if($p[0]-ceq 'ROW'){
   if($p[7]-ceq 'edit_total'){
    $index=@{version=1;inline=29;'parse-events'=31;'parse-nodes'=32;'scan-candidates'=33;'scan-accepted'=34;'scan-slots'=35;'md-epoch'=30;'md-overflow'=36}[$fault]
    if($null-ne $index){$p[$index]=if($fault-ceq 'version'){'2'}else{[string]([long]$p[$index]+1)}}
   }
   if($fault-ceq 'parse-leaf'){
    if($p[7]-ceq 'parse.stream_build'){$events=$p[31];$nodes=$p[32];$p[31]='0';$p[32]='0'}
    if($p[7]-ceq 'parse.source_drop'){$p[31]=$events;$p[32]=$nodes}
   }
   if($fault-ceq 'scan-leaf'){
    if($p[7]-ceq 'scan.scanner.0'){$candidates=$p[33];$p[33]='0'}
    if($p[7]-ceq 'scan.conflict_merge'){$p[33]=$candidates}
   }
  }
  $lines[$i]=$p-join ','
 }
 [IO.File]::WriteAllLines($path,$lines)
 $manifest=Join-Path $left raw.manifest.json;$m=Get-Content $manifest -Raw|ConvertFrom-Json -AsHashtable
 $m.files[$cohort+'/stdout.log']=(Get-FileHash $path).Hash
 if($fault-like '*-cargo-*'){
  $kind=if($fault-ceq 'cpu-cargo-truncated'){'cpu'}else{'allocation'};$file=$kind+'-cargo.jsonl';$cargo=Join-Path $left $file
  $cargoLines=[IO.File]::ReadAllLines($cargo)
  if($fault-ceq 'cpu-cargo-truncated'){$cargoLines=$cargoLines[($cargoLines.Count-2)..($cargoLines.Count-1)]}else{
   $cargoLines=@(foreach($line in $cargoLines){$r=$line|ConvertFrom-Json -AsHashtable;if($r.reason-ceq 'compiler-artifact'-and $r.target.name-ceq 'mdedit_markdown'){$r.features+=@('streaming-parse-profiling');$line=$r|ConvertTo-Json -Depth 20 -Compress};$line})
  }
  [IO.File]::WriteAllLines($cargo,$cargoLines);$m.files[$file]=(Get-FileHash $cargo).Hash
 }
 $m|ConvertTo-Json -Depth 6|Set-Content $manifest
 $failed=$false;try{Invoke-Phase8EditCostAudit $left $right $repo -Protocol $Protocol|Out-Null}catch{if($_.Exception.Message-notlike '*Edit-cost*'){throw};$failed=$true}
 if(-not $failed-or (Test-Path (Join-Path $left pair-complete.json))){throw "Group parse scan malformed archive certified: $fault"};$cases++
}
Write-Output "PASS: $cases group parse scan real graph/work/retention/semantic mutations"
