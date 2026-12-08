#Requires -Version 7.3
param([string]$FixtureDirectory='')
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-growth-copy-evidence.ps1)
$archive=Join-Path $repo docs/performance/2026-12-08-growth-copy
$p=Assert-Phase8GrowthCopyInventory $archive $repo
if($p.attempts.Count-lt 106-or $p.builds.Count-ne 12){throw 'Published growth/copy coverage differs'}
$fixture=if($FixtureDirectory){$FixtureDirectory}else{Join-Path $repo ('target/phase-08-growth-copy-hotpath/audit-tests-'+[guid]::NewGuid().ToString('N'))};$fixture=Assert-Phase8GrowthCopyOutput $repo $fixture;New-Item -ItemType Directory $fixture|Out-Null
Copy-Item -LiteralPath $archive -Destination (Join-Path $fixture archive) -Recurse;$copy=Join-Path $fixture archive;$cases=1
$file=@($p.files.Keys|Sort-Object)[0];$path=Join-Path $copy $file;$original=[IO.File]::ReadAllBytes($path)
foreach($fault in 'bytes','missing','extra','manifest'){
 $extra=Join-Path $copy unexpected.txt;$manifest=Join-Path $copy raw.manifest.json;$manifestBytes=[IO.File]::ReadAllBytes($manifest)
 switch($fault){bytes{[IO.File]::WriteAllText($path,'changed')}missing{Remove-Item -LiteralPath $path}extra{[IO.File]::WriteAllText($extra,'unexpected')}manifest{$m=Get-Content $manifest -Raw|ConvertFrom-Json -AsHashtable;$m.files[$file]='0'*64;$m|ConvertTo-Json -Depth 5|Set-Content $manifest}}
 $failed=$false;try{Assert-Phase8GrowthCopyInventory $copy $repo|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted archive $fault"};$cases++
 [IO.File]::WriteAllBytes($path,$original);[IO.File]::WriteAllBytes($manifest,$manifestBytes);if(Test-Path -LiteralPath $extra){Remove-Item -LiteralPath $extra}
}
"PASS: $cases growth/copy fixed archive membership/byte/manifest cases"
