#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-noalloc-allocation.ps1)
$source=Get-ChildItem (Join-Path $repo docs/performance/2026-12-12-leaf-string) -Recurse -Filter stdout.log|Where-Object {([IO.File]::ReadAllLines($_.FullName)[0]).StartsWith('PAYLOAD,')-and ([IO.File]::ReadAllLines($_.FullName)[0]).Contains(',parse,optimized,1,1,')}|Select-Object -First 1
if(-not $source){throw 'Original allocation fixture unavailable'}
$lines=[IO.File]::ReadAllLines($source.FullName);$old=Read-Phase8NoallocCensus $lines 88
$packed=@($lines);$h=$packed[3]-split ',';$h[7]='80';$h[5]=[string]([decimal]$h[4]*80);$packed[3]=$h-join ','
$new=Read-Phase8NoallocCensus $packed 80
if($new.head[7]-cne '80'-or $old.head[7]-cne '88'){throw 'Layout binding differs'};$cases=2
foreach($fault in 'wrong-baseline','wrong-candidate','byte-product','layout','counts','string','child','header'){
 $badLines=@($packed);$expected=80
 switch($fault){'wrong-baseline'{$expected=88}'wrong-candidate'{$badLines=$lines} 'byte-product'{$hh=$badLines[3]-split ',';$hh[5]=[string]([decimal]$hh[5]+1);$badLines[3]=$hh-join ','} layout{$expected=72}counts{$hh=$badLines[3]-split ',';$hh[4]=[string]([decimal]$hh[3]+1);$badLines[3]=$hh-join ','}string{$badLines[4]=$badLines[4]+',0'}child{$badLines[14]=$badLines[14]+',0'}header{$badLines[3]=$badLines[3].Replace('CENSUS,','census,')}}
 $bad=$false;try{$null=Read-Phase8NoallocCensus $badLines $expected}catch{$bad=$true};if(-not $bad){throw "Accepted allocation $fault"};$cases++
}
"PASS:$cases frozen88/80-byte census and logical backing cases"
