#Requires -Version 7.3
param([string]$Directory='')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-metadata-cpu.ps1)
if(-not$Directory){$Directory=Join-Path $repo docs/performance/2026-12-14-metadata-cpu/diagnosis-ordinary/diagnosis-ordinary-01-baseline-mixed-1mb-parse}
$source=[IO.Path]::GetFullPath($Directory)
$dest=Join-Path $repo ('target/phase-08-metadata-cpu/tests/legacy-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($dest)|Out-Null
$hashes=@{}
foreach($file in 'capture.json','process.json','stdout.log','stderr.log','cpu.csv'){
 $path=Join-Path $source $file;$hashes[$file]=(Get-FileHash -LiteralPath $path).Hash
 [IO.File]::WriteAllBytes((Join-Path $dest $file),[IO.File]::ReadAllBytes($path))
}
$r=Read-Phase8MetadataWorkload $dest
if($r.fixture-cne'mixed-1mb'-or $r.route-cne'parse'-or $r.mode-cne'cpu'-or $r.iterations-ne16-or $r.process_ns-le0-or (ConvertTo-Phase8ConsumerEventProof $r.event_proof)-cne'36254,284460,86200,9636073198472685358'){throw 'Real legacy producer event/CPU proof differs'}
[IO.File]::AppendAllText((Join-Path $dest stderr.log),('unexpected'+[char]10))
$caught=$false
try{$null=Read-Phase8MetadataWorkload $dest}catch{$caught=$true}
if(-not$caught){throw 'Extra legacy stderr was admitted'}
foreach($file in $hashes.Keys){if((Get-FileHash -LiteralPath (Join-Path $source $file)).Hash-cne$hashes[$file]){throw 'Original failed-validation record changed'}}
'Metadata real legacy EVENTS/stderr: 3 passed'
