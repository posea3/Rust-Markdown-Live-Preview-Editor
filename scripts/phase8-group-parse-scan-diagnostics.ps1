#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-evidence-identities.ps1)
. (Join-Path $PSScriptRoot phase8-edit-costs.ps1)
function Test-Phase8GroupParseScanDiagnostics {
 param([string]$Directory,[string]$Repository)
 $root=[IO.Path]::GetFullPath($Directory);$boundary=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 if(-not $root.StartsWith($boundary+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Group parse scan diagnostic root outside repository'}
 $matched=$false
 for($item=Get-Item -LiteralPath $root -Force;$null-ne $item;$item=$item.Parent){if($item.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Group parse scan linked diagnostic ancestor'};if($item.FullName-ceq $boundary){$matched=$true;break}}
 if(-not $matched){throw 'Group parse scan diagnostic ancestor differs'}
 $all=@(Get-ChildItem -LiteralPath $root -Force -Recurse)
 if(@($all|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Group parse scan linked diagnostic child'}
 $policy=Join-Path $PSScriptRoot phase8-group-parse-scan-diagnostics-inventory.json
 if('397CFAD8364E7243CCD9310C03E6837EA7B3479B333ACD46AC83E9E42CD6CC1D'-cnotin @(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes($policy)))){throw 'Group parse scan fixed diagnostic inventory differs'}
 $expected=Get-Content $policy -Raw|ConvertFrom-Json -AsHashtable
 $manifest=Get-Content (Join-Path $root raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable
 $files=@($all|Where-Object {-not $_.PSIsContainer}|ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')}|Where-Object {$_-cnotin @('raw.manifest.json','README.md')})
 if($manifest.schema-ne 1-or $expected.files.Count-ne 131-or $expected.attempts.Count-ne 13-or (Compare-Object -CaseSensitive @($files|Sort-Object) @($expected.files.Keys|Sort-Object))-or (Compare-Object -CaseSensitive @($manifest.files.Keys|Sort-Object) @($expected.files.Keys|Sort-Object))-or ($manifest.attempts|ConvertTo-Json -Depth 6)-cne ($expected.attempts|ConvertTo-Json -Depth 6)){throw 'Group parse scan retained inventory differs'}
 foreach($file in $expected.files.Keys){if($manifest.files[$file]-cne $expected.files[$file]-or (Get-FileHash (Join-Path $root $file)).Hash-cne $expected.files[$file]){throw 'Group parse scan retained raw pin differs'}}
 $catalog=@(Import-Csv (Join-Path $root catalog.csv))
 if($catalog.Count-ne 13-or @($catalog.directory|Select-Object -Unique).Count-ne 13){throw 'Group parse scan retained attempt membership differs'}
 foreach($attempt in $expected.attempts){
  $row=@($catalog|Where-Object directory -CEQ $attempt.directory)
  foreach($field in @('kind','protocol','status','exit_code')){if($row.Count-ne 1-or [string]$row[0].$field-cne [string]$attempt.$field){throw 'Group parse scan retained outcome differs'}}
  if($attempt.kind-ceq 'logical-census'){
   $text=[IO.File]::ReadAllText((Join-Path $root census.log))
   foreach($line in @('group-census,mixed-10kb,7503447036518884654,10001,300,128,472','group-census,mixed-1mb,558234832229340187,1000001,30169,12929,47409')){if(-not $text.Contains($line)){throw 'Group parse scan logical census differs'}}
   continue
  }
  $dir=Join-Path $root $attempt.directory;$p=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
  if($p.status-cne 'completed'-or $p.exit_code-ne 0-or -not $p.done){throw 'Group parse scan retained process outcome differs'}
  if($attempt.kind-ceq 'windowless'){
   $null=Read-Phase8EditCostRecords -Lines ([IO.File]::ReadAllLines((Join-Path $dir stdout.log))) -Cpu @(Import-Csv (Join-Path $dir cpu.csv)) -Capture (Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable) -Process $p -Protocol 3
  }elseif($attempt.kind-ceq 'native'){
   $v=Get-Content (Join-Path $dir verification.json) -Raw|ConvertFrom-Json
   if($v.protocol-ne 6-or $v.mapping_proofs-ne 3-or -not $v.formal){throw 'Group parse scan native mapping proof differs'}
  }else{throw 'Group parse scan unknown diagnostic attempt kind'}
 }
 'Group parse scan diagnostics: 13 retained attempts / 131 pinned files'
}
