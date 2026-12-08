#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-growth-copy.ps1)
$root=Assert-Phase8GrowthCopyOutput $repo (Join-Path $repo ('target/phase-08-growth-copy-hotpath/test-ancestor-'+[guid]::NewGuid().ToString('N')))
New-Item -ItemType Directory $root|Out-Null;$outside=Join-Path $root redirected;New-Item -ItemType Directory $outside|Out-Null;$link=Join-Path $root link
New-Item -ItemType $(if($IsWindows){'Junction'}else{'SymbolicLink'}) -Path $link -Target $outside|Out-Null
$failures=@();$cases=0
foreach($entry in 'phase8-growth-copy-output.ps1','phase8-growth-copy-audit.ps1'){
 $leaf=$entry.Replace('.ps1','');$failed=$false
 try{& (Join-Path $PSScriptRoot $entry) -FixtureDirectory (Join-Path $link $leaf)|Out-Null}catch{if($_.Exception.Message-match 'linked|fresh owned'){$failed=$true}}
 if((Test-Path -LiteralPath (Join-Path $outside $leaf))-or -not $failed){$failures+=@($entry+' wrote through redirected ancestor or failed for an unrelated reason')};$cases++
}
if($failures.Count){throw ($failures-join '; ')}
"PASS: $cases actual test entrypoint redirected-ancestor cases"
