#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-evidence-identities.ps1)
. (Join-Path $PSScriptRoot phase8-edit-costs.ps1)
function Test-Phase8TraversalDiagnostics {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$boundary=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 if(-not $root.StartsWith($boundary+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Grapheme reveal diagnostic root outside repository'}
 $matched=$false
 for($item=Get-Item -LiteralPath $root -Force;$null-ne $item;$item=$item.Parent){if($item.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Grapheme reveal linked diagnostic ancestor'};if($item.FullName-ceq $boundary){$matched=$true;break}}
 if(-not $matched){throw 'Grapheme reveal diagnostic ancestor differs'}
 $all=@(Get-ChildItem -LiteralPath $root -Recurse -Force)
 if(@($all|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Grapheme reveal linked diagnostic child'}
 $policy=Join-Path $PSScriptRoot phase8-grapheme-reveal-diagnostics-inventory.json
 if('B544D0B6758489154A90B3EC011466F7A577F8A7AEF185EFEA959A6C28477A4B'-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes($policy)))){throw 'Grapheme reveal fixed diagnostic policy differs'}
 $expected=Get-Content $policy -Raw|ConvertFrom-Json -AsHashtable
 $manifest=Get-Content (Join-Path $root raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 $actual=@($all|Where-Object {-not $_.PSIsContainer}|ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')}|Where-Object {$_-cnotin @('raw.manifest.json','README.md')})
 if($expected.files.Count-ne 133-or $expected.attempts.Count-ne 13-or (Compare-Object -CaseSensitive @($actual|Sort-Object) @($expected.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($manifest.files.Keys|Sort-Object) @($expected.files.Keys|Sort-Object))-or ($manifest.attempts|ConvertTo-Json -Depth 6)-cne ($expected.attempts|ConvertTo-Json -Depth 6)){throw 'Grapheme reveal retained inventory differs'}
 foreach($file in $expected.files.Keys){if($manifest.files[$file]-cne $expected.files[$file]-or (Get-FileHash (Join-Path $root $file)).Hash-cne $expected.files[$file]){throw 'Grapheme reveal retained raw pin differs'}}
 $catalog=@(Import-Csv (Join-Path $root catalog.csv))
 if($catalog.Count-ne 13-or @($catalog.directory|Select-Object -Unique).Count-ne 13){throw 'Grapheme reveal retained attempt count differs'}
 foreach($attempt in $expected.attempts){
  $row=@($catalog|Where-Object directory -CEQ $attempt.directory)
  foreach($field in @('protocol','status','exit_code','child_started')){if($row.Count-ne 1-or [string]$row[0].$field-cne [string]$attempt.$field){throw 'Grapheme reveal retained outcome differs'}}
  if($attempt.child_started){
   $dir=Join-Path $root $attempt.directory;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
   if($p.status-cne 'completed'-or $p.exit_code-ne 0-or -not $p.done){throw 'Grapheme reveal retained process outcome differs'}
   if($attempt.protocol-eq 2){$null=Read-Phase8EditCostRecords -Lines ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) -Cpu @(Import-Csv (Join-Path $dir cpu.csv)) -Capture (Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable) -Process $p -Protocol 2}
   else{$v=Get-Content (Join-Path $dir verification.json) -Raw|ConvertFrom-Json;if($v.protocol-ne 6-or $v.mapping_proofs-ne 3-or -not $v.formal){throw 'Grapheme reveal native proof differs'}}
  }elseif(Test-Path (Join-Path $root ($attempt.directory+'/process.json'))){throw 'Grapheme reveal startup failure unexpectedly started a child'}
 }
 return 'Grapheme reveal diagnostics: 13 retained attempts / 133 pinned files'
}
