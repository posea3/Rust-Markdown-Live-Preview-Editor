#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-noalloc-comparison.ps1)
$base=Get-ChildItem (Join-Path $repo docs/performance/2026-12-12-leaf-string) -Recurse -Filter result.json|ForEach-Object {Get-Content -LiteralPath $_.FullName -Raw|ConvertFrom-Json}|Where-Object {$_.mode-ceq 'allocation'-and $_.route-ceq 'parse'-and $_.variant-ceq 'baseline'}
if(@($base).Count-ne 9){throw 'Original allocation model coverage differs'}
function Model {
 $rows=@()
 foreach($a in $base){$b=$a|ConvertTo-Json -Depth 20|ConvertFrom-Json;$b.variant='candidate';$boxes=[decimal]$b.census.head[4];$b.census.head[7]='80';$b.census.head[5]=[string]($boxes*80);$b.bytes_allocated-=8*$boxes;$rows+=@($a,$b)};$rows
}
$r=@(Model);$v=Get-Phase8NoallocAllocationComparison $r
if(-not $v.accepted){throw 'Allocation-free storage reduction rejected'};$cases=1
foreach($fault in 'requests','bytes','layout','unchanged-bytes','metadata-boxes','source','string','children','empty-layout'){
 $r=@(Model);$b=$r|Where-Object {$_.fixture-ceq 'mixed-1mb'-and $_.variant-ceq 'candidate'}
 switch($fault){requests{$b.requests+=1}bytes{$b.bytes_allocated=1000000000}layout{$b.census.head[7]='72'}'unchanged-bytes'{$b.census.head[5]=[string]([decimal]$b.census.head[4]*88)}'metadata-boxes'{$b.census.head[4]='0'}source{$b.syntax_digest='1'}string{$b.census.strings[0][7]='999999999'}children{$b.census.children[0][6]='999999999'}'empty-layout'{$b.census.head[7]=$null}}
 $bad=$false;try{$bad=-not (Get-Phase8NoallocAllocationComparison $r).accepted}catch{$bad=$true};if(-not $bad){throw "Accepted resource $fault"};$cases++
}
"PASS:$cases nine-fixture allocation/retained/layout/resource models"
$growth=@(Get-ChildItem (Join-Path $repo docs/performance/2026-12-12-leaf-string) -Recurse -Filter result.json|ForEach-Object {Get-Content -LiteralPath $_.FullName -Raw|ConvertFrom-Json}|Where-Object {$_.mode-ceq 'growth'-and $_.variant-ceq 'baseline'})
if($growth.Count-ne 9){throw 'Original growth model coverage differs'}
$combined=@(Model)
foreach($a in $growth){$b=$a|ConvertTo-Json -Depth 20|ConvertFrom-Json;$b.variant='candidate';$combined+=@($a,$b)}
if(-not (Get-Phase8NoallocResourceComparison $combined).accepted){throw 'Combined36 resource model differs'}
'PASS:combined36 allocation/growth rows preserve every resource gate'
