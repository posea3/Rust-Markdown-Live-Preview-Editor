#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-growth-copy.ps1)
$program=Assert-Phase8GrowthCopyOutput $repo (Join-Path $repo ('target/phase-08-growth-copy-hotpath/exit-check-'+[guid]::NewGuid().ToString('N')+'.ps1'))
$text="`$ErrorActionPreference='Stop'`n`$global:LASTEXITCODE=0`n"
foreach($test in 'coordination','native-identity','isolation'){$path=(Join-Path $repo ('scripts/tests/phase8-growth-copy-'+$test+'.ps1')).Replace("'","''");$text+="& '$path'`n"}
$text+="exit `$LASTEXITCODE`n";[IO.File]::WriteAllText($program,$text)
$shell=Join-Path $PSHOME $(if($IsWindows){'pwsh.exe'}else{'pwsh'})
$output=(& $shell -NoProfile -File $program 2>&1|Out-String)
if($LASTEXITCODE-ne 0){throw ('Passing tests left a failing GitHub-style native exit status: '+$output)}
'PASS: 1 GitHub-style native exit-status case'
