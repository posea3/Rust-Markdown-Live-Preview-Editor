#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-secondpass-evidence.ps1)
$archive=Join-Path $repo docs/performance/2026-12-08-secondpass
$p=Assert-Phase8SecondpassInventory $archive $repo
if($p.attempts.Count-ne 168-or $p.builds.Count-ne 12-or $p.candidate_accepted){throw 'Published second-pass coverage/decision differs'}
$token=[guid]::NewGuid().ToString('N');$expected=Join-Path $repo ('target/phase-08-contiguous-secondpass/archive-test-'+$token)
$fixture=Assert-Phase8SecondpassOutput $repo $expected
New-Item -ItemType Directory $fixture|Out-Null;Copy-Item -LiteralPath $archive -Destination (Join-Path $fixture archive) -Recurse;$copy=Join-Path $fixture archive;$cases=1
[IO.File]::WriteAllText((Join-Path $fixture .secondpass-test-owner),$token)
$file=@($p.files.Keys|Sort-Object)[0];$path=Join-Path $copy $file;$bytes=[IO.File]::ReadAllBytes($path)
foreach($fault in 'bytes','missing','extra','manifest','duplicate-manifest'){
 $extra=Join-Path $copy unexpected.txt;$manifest=Join-Path $copy raw.manifest.json;$manifestBytes=[IO.File]::ReadAllBytes($manifest)
 switch($fault){bytes{[IO.File]::WriteAllText($path,'changed')}missing{Remove-Item -LiteralPath $path}extra{[IO.File]::WriteAllText($extra,'extra')}manifest{$m=Get-Content -LiteralPath $manifest -Raw|ConvertFrom-Json -AsHashtable;$m.files[$file]='0'*64;$m|ConvertTo-Json -Depth 6|Set-Content -LiteralPath $manifest}'duplicate-manifest'{$text=[IO.File]::ReadAllText($manifest);$text=$text.Replace('"schema": 1','"schema": 1, "schema": 1');[IO.File]::WriteAllText($manifest,$text)}}
 $failed=$false;try{Assert-Phase8SecondpassInventory $copy $repo|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted second-pass archive $fault"};$cases++
 [IO.File]::WriteAllBytes($path,$bytes);[IO.File]::WriteAllBytes($manifest,$manifestBytes);if(Test-Path -LiteralPath $extra){Remove-Item -LiteralPath $extra}
}
$resolved=Assert-Phase8DiagnosticScratchRoot $repo $fixture
if(-not [string]::Equals($resolved,[IO.Path]::GetFullPath($expected),(Get-Phase8DiagnosticScratchComparison))-or [IO.File]::ReadAllText((Join-Path $resolved .secondpass-test-owner))-cne $token-or @(Get-ChildItem -LiteralPath $resolved -Recurse -Force|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Second-pass test cleanup ownership differs'}
Remove-Item -LiteralPath $resolved -Recurse -Force
"PASS: $cases second-pass archive membership/bytes/typed manifest mutations"
