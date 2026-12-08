#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-stack-cpu.ps1)
$fixture=Join-Path $repo ('target/phase-08-stack-cpu-costs/output-tests-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $fixture|Out-Null
$outside=Join-Path $fixture redirected;New-Item -ItemType Directory $outside|Out-Null;$link=Join-Path $fixture link
New-Item -ItemType $(if($IsWindows){'Junction'}else{'SymbolicLink'}) -Path $link -Target $outside|Out-Null
$passed=$false;$cases=0
try{
 # Reproduce the original wrapper's write through a pre-existing link.
 $output=Join-Path $link native
 try{& (Join-Path $repo scripts/capture-phase8-native-stack.ps1) -BuildDirectory $fixture -Profiler (Join-Path $fixture missing.exe) -Directory $output|Out-Null}catch{}
 if(Test-Path (Join-Path $outside native)){throw 'Native wrapper wrote through linked output before rejecting inputs'};$cases++
 $normal=Join-Path $fixture fresh;if((Assert-Phase8StackOutput $repo $normal)-cne [IO.Path]::GetFullPath($normal)){throw 'Fresh owned output rejected'};$cases++
 foreach($bad in @($fixture,(Join-Path $link fresh),(Join-Path $repo target/phase-08-other/output),(Join-Path $repo docs/output))){$failed=$false;try{Assert-Phase8StackOutput $repo $bad|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Unsafe/existing output accepted'};$cases++}
 $passed=$true;"PASS: $cases writer containment/linked-ancestor/freshness cases"
}finally{
 if($passed){Remove-Item -LiteralPath $link -Force;$full=[IO.Path]::GetFullPath($fixture);$bound=[IO.Path]::GetFullPath((Join-Path $repo target/phase-08-stack-cpu-costs))+[IO.Path]::DirectorySeparatorChar;if(-not $full.StartsWith($bound,[StringComparison]::Ordinal)-or @(Get-ChildItem $full -Recurse -Force|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Output fixture cleanup boundary differs'};Remove-Item -LiteralPath $full -Recurse -Force}
}
