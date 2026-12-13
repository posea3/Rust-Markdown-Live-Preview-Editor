#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-stack-evidence.ps1)
. (Join-Path $PSScriptRoot phase8-editor-memory.ps1)
function Invoke-Phase8EditorCpuReplay {
 param([string]$Directory,[string]$Repository,[switch]$VerifyExisting,[switch]$Publish)
 if($VerifyExisting-eq $Publish){throw 'Editor CPU replay requires exactly one validation/publication mode'}
 $source=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository)
 $comparison=Get-Phase8DiagnosticScratchComparison
 if(-not $source.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Editor CPU source outside repository'}
 $matched=$false
 for($entry=Get-Item -LiteralPath $source -Force;$null-ne $entry;$entry=$entry.Parent){
  if($entry.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Editor CPU source linked ancestor'}
  if([string]::Equals($entry.FullName,$repo,$comparison)){$matched=$true;break}
 }
 if(-not $matched){throw 'Editor CPU source ancestry differs'}
 $outputs=@('verification.json','intervals.csv','summary.csv','preparation-summary.csv')
 if($Publish){
  $owned=Join-Path $repo target/phase-08-noalloc-editor
  $null=Assert-Phase8DiagnosticScratchRoot $repo $source
  if(-not $source.StartsWith($owned+[IO.Path]::DirectorySeparatorChar,$comparison)){throw 'Editor CPU publication outside owned task'}
  foreach($name in $outputs){if(Test-Path -LiteralPath (Join-Path $source $name)){throw 'Editor CPU initial publication cannot overwrite originals'}}
 }else{foreach($name in $outputs){if(-not(Test-Path -LiteralPath (Join-Path $source $name) -PathType Leaf)){throw 'Editor CPU original success output missing'}}}
 $files=@(Get-ChildItem -LiteralPath $source -Force -File)
 foreach($file in $files){if($file.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Editor CPU linked raw file'}}
 $result=Invoke-Phase8DiagnosticScratch $repo (Join-Path $repo target/phase-08-noalloc-editor/cpu-replay) {
  param($scratch)
  foreach($file in $files){Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $scratch $file.Name)}
  $null=& (Join-Path $repo scripts/extract-phase8-native.ps1) -Directory $scratch
  $verification=Get-Content -LiteralPath (Join-Path $scratch verification.json) -Raw|ConvertFrom-Json
  if($verification.protocol-ne 6){throw 'Editor memory study requires protocol6 CPU proof'}
  if($VerifyExisting){
   Assert-Phase8StackVerdict $verification (Join-Path $source verification.json)
   foreach($name in $outputs[1..3]){Assert-Phase8StackTable @(Import-Csv -LiteralPath (Join-Path $scratch $name)) (Join-Path $source $name)}
  }else{foreach($name in $outputs){Copy-Item -LiteralPath (Join-Path $scratch $name) -Destination (Join-Path $source $name)}}
  [pscustomobject]@{verification=$verification;intervals=@(Import-Csv -LiteralPath (Join-Path $scratch intervals.csv));summary=@(Import-Csv -LiteralPath (Join-Path $scratch summary.csv));preparation=@(Import-Csv -LiteralPath (Join-Path $scratch preparation-summary.csv))}
 }
 if(@($result).Count-ne 1){throw 'Editor CPU replay result coverage differs'}
 $result
}
