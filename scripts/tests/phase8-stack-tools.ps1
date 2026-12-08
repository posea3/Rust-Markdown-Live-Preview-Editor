#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-stack-cpu.ps1)
Invoke-Phase8DiagnosticScratch -Repository $repo -Root (Join-Path $repo target/phase-08-stack-cpu-costs) -Work {
 param($directory)
 $pins=@{};foreach($name in 'sleepy.exe','dbghelpms.dll'){[IO.File]::WriteAllBytes((Join-Path $directory $name),[byte[]]@(1,2,3));$pins[$name]=(Get-FileHash (Join-Path $directory $name)).Hash}
 Assert-Phase8StackToolFiles $directory $pins;$cases=1
 foreach($fault in 'exe','dll','extra'){
  $path=Join-Path $directory $(if($fault-ceq 'exe'){'sleepy.exe'}elseif($fault-ceq 'dll'){'dbghelpms.dll'}else{'injected.dll'});[IO.File]::WriteAllBytes($path,[byte[]]@(4,5,6))
  $failed=$false;try{Assert-Phase8StackToolFiles $directory $pins}catch{$failed=$true};if(-not $failed){throw "Unpinned profiler accepted: $fault"};$cases++
  if($fault-ceq 'extra'){Remove-Item -LiteralPath $path}else{[IO.File]::WriteAllBytes($path,[byte[]]@(1,2,3))}
 }
 "PASS: $cases profiler executable/DLL identity cases"
}
