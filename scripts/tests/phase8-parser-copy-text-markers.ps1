#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-parser-storage-diagnostics.ps1)
$source=Join-Path $repo docs/performance/2026-12-06-parser-storage-diagnostics
$captures=@(foreach($variant in 'baseline','candidate'){foreach($mode in 'normal','detail'){foreach($fixture in 'mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense'){
 [pscustomobject]@{variant=$variant;mode=$mode;fixture=$fixture;rows=@(Import-Csv (Join-Path $source ($variant+'-parse-'+$mode+'/'+$fixture+'.csv')))}
}}})
Assert-Phase8ParserStorageSemantics $captures;$cases=1
foreach($mode in 'normal','detail'){
 foreach($fault in 'allocation_counter','allocation_detail','missing','value'){
  $bad=($captures|ConvertTo-Json -Depth 7)|ConvertFrom-Json -AsHashtable
  $at=if($mode-ceq 'normal'){0}else{6};$rows=$bad[$at].rows
  $markers=@($rows|Where-Object {$_.kind-ceq 'meta-setup'-and $_.stage-cin @('allocation_counter','allocation_detail')})
  if($fault-cin @('allocation_counter','allocation_detail')){foreach($r in $markers){$r.stage=$fault}}
  elseif($fault-ceq 'missing'){$bad[$at].rows=@($rows|Where-Object {$_.kind-cne 'meta-setup'-or $_.stage-cne 'allocation_detail'})}
  else{$markers[0].items=$(if($mode-ceq 'normal'){'1'}else{'0'})}
  $failure=$null;try{Assert-Phase8ParserStorageSemantics $bad}catch{$failure=$_.Exception.Message}
  if(-not $failure-or $failure-notlike '*Parser storage*'){throw "Parser storage mode marker mutation accepted: $mode/$fault"};$cases++
 }
}
"PASS: $cases distinct parser mode marker cases across ordinary/detailed captures"
