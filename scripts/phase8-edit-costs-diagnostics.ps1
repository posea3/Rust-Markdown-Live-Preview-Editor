#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-evidence-identities.ps1)
function Test-Phase8EditCostDiagnostics {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$boundary=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 if(-not $root.StartsWith($boundary+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Edit-cost diagnostic root outside repository'}
 $item=Get-Item -LiteralPath $root -Force;$matched=$false
 for($parent=$item;$null-ne $parent;$parent=$parent.Parent){if($parent.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Edit-cost linked diagnostic ancestor'};if($parent.FullName-ceq $boundary){$matched=$true;break}}
 if(-not $matched){throw 'Edit-cost diagnostic repository ancestor differs'}
 $all=@(Get-ChildItem -LiteralPath $root -Recurse -Force)
 if(@($all|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Edit-cost linked diagnostic input'}
 $inventoryPath=Join-Path $PSScriptRoot phase8-edit-costs-diagnostics-inventory.json
 # Immutable archive policy, independent of the supplied manifest. Accept
 # checkout EOL conversion only; changing identities/outcomes requires review.
 if('455FE47770F2094D42EDAEF9D0D6C3F4B0E5F75E213EC71887495E0869ECCDB5'-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes($inventoryPath)))){throw 'Edit-cost fixed diagnostic inventory changed'}
 $expected=Get-Content -LiteralPath $inventoryPath -Raw|ConvertFrom-Json -AsHashtable
 $manifest=Get-Content -LiteralPath (Join-Path $root raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 $files=@($all|Where-Object {-not $_.PSIsContainer}|ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')}|Where-Object {$_-cnotin @('raw.manifest.json','README.md')})
 if($expected.schema-ne 1-or $expected.files.Count-ne 267-or $expected.attempts.Count-ne 33-or $manifest.schema-ne 1-or $manifest.files.Count-ne 267-or (Compare-Object -CaseSensitive @($files|Sort-Object) @($expected.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($manifest.files.Keys|Sort-Object) @($expected.files.Keys|Sort-Object))){throw 'Edit-cost complete diagnostic file inventory differs'}
 foreach($file in $expected.files.Keys){
  if($file.StartsWith('/')-or $file.Contains('\')-or @($file-split '/'|Where-Object {$_-cin @('','.','..')}).Count-or $file.Contains(':')){throw 'Edit-cost diagnostic path differs'}
  if($manifest.files[$file]-cne $expected.files[$file]-or (Get-FileHash -LiteralPath (Join-Path $root $file)).Hash-cne $expected.files[$file]){throw 'Edit-cost retained diagnostic bytes differ'}
 }
 $catalog=@(Import-Csv -LiteralPath (Join-Path $root catalog.csv));$observed=@{}
 if($catalog.Count-ne 33){throw 'Edit-cost retained attempt count differs'}
 foreach($row in $catalog){if($observed.ContainsKey($row.directory)){throw 'Edit-cost repeated diagnostic attempt'};$observed[$row.directory]=$row}
 foreach($attempt in $expected.attempts){
  if(-not $observed.ContainsKey($attempt.directory)){throw 'Edit-cost retained attempt identity missing'}
  $row=$observed[$attempt.directory];$process=Get-Content -LiteralPath (Join-Path $root ($attempt.directory+'/process.json')) -Raw|ConvertFrom-Json -AsHashtable
  if($row.group-cne $attempt.group-or $row.process_status-cne $attempt.process_status-or [string]$row.exit_code-cne [string]$attempt.exit_code-or $process.status-cne $attempt.process_status-or [string]$process.exit_code-cne [string]$attempt.exit_code){throw 'Edit-cost retained attempt outcome differs'}
 }
 [pscustomobject]@{files=267;attempts=33;failed=@($catalog|Where-Object process_status -CEQ failed).Count}
}
