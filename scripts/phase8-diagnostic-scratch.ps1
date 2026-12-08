#Requires -Version 7.3
function Get-Phase8DiagnosticScratchComparison {
 if($IsWindows){[StringComparison]::OrdinalIgnoreCase}else{[StringComparison]::Ordinal}
}
function Test-Phase8DiagnosticScratchBoundary {
 param([string]$Repository,[string]$Root,[bool]$Windows=$IsWindows)
 $repo=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 $target=Join-Path $repo target;$path=[IO.Path]::GetFullPath($Root)
 $comparison=if($Windows){[StringComparison]::OrdinalIgnoreCase}else{[StringComparison]::Ordinal}
 $path.StartsWith($target+[IO.Path]::DirectorySeparatorChar,$comparison)
}
function Assert-Phase8DiagnosticScratchRoot {
 param([string]$Repository,[string]$Root)
 $repo=[IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar)
 $path=[IO.Path]::GetFullPath($Root)
 $comparison=Get-Phase8DiagnosticScratchComparison
 if(-not (Test-Phase8DiagnosticScratchBoundary $repo $path)){throw 'Diagnostic scratch outside target boundary'}
 $ancestor=$path;while(-not (Test-Path -LiteralPath $ancestor)){$ancestor=Split-Path $ancestor -Parent}
 $matched=$false;for($item=Get-Item -LiteralPath $ancestor -Force;$null-ne $item;$item=$item.Parent){if($item.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Diagnostic scratch linked ancestor'};if([string]::Equals($item.FullName,$repo,$comparison)){$matched=$true;break}}
 if(-not $matched){throw 'Diagnostic scratch repository ancestor differs'}
 $path
}
function Remove-Phase8DiagnosticScratch {
 param([string]$Repository,$Owned)
 $root=Assert-Phase8DiagnosticScratchRoot $Repository $Owned.root
 $comparison=Get-Phase8DiagnosticScratchComparison
 if($Owned.token-cnotmatch '^[a-f0-9]{32}$'-or -not [string]::Equals([IO.Path]::GetFullPath($Owned.directory),(Join-Path $root ('recompute-'+$Owned.token)),$comparison)){throw 'Diagnostic scratch ownership differs'}
 $dir=Get-Item -LiteralPath $Owned.directory -Force
 if(-not $dir.PSIsContainer-or $dir.Attributes-band [IO.FileAttributes]::ReparsePoint){throw 'Diagnostic scratch linked directory'}
 $marker=Join-Path $dir.FullName .phase8-diagnostic-scratch
 if(-not (Test-Path -LiteralPath $marker)-or [IO.File]::ReadAllText($marker)-cne ('phase8-diagnostic-scratch-v1/'+$Owned.token)){throw 'Diagnostic scratch ownership marker differs'}
 $files=@(Get-ChildItem -LiteralPath $dir.FullName -Force)
 if(@($files|Where-Object {$_.PSIsContainer-or $_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Diagnostic scratch nested/linked child'}
 foreach($file in $files){if(-not [string]::Equals((Split-Path $file.FullName -Parent),$dir.FullName,$comparison)){throw 'Diagnostic scratch child escaped'};Remove-Item -LiteralPath $file.FullName -Force}
 Remove-Item -LiteralPath $dir.FullName -Force
}
function Invoke-Phase8DiagnosticScratch {
 param([Alias('Repository')][string]$DiagnosticRepository,[Alias('Root')][string]$DiagnosticRoot,[Alias('Work')][scriptblock]$DiagnosticWork)
 $phase8ScratchRoot=Assert-Phase8DiagnosticScratchRoot $DiagnosticRepository $DiagnosticRoot;$phase8ScratchToken=[guid]::NewGuid().ToString('N');$phase8ScratchDirectory=Join-Path $phase8ScratchRoot ('recompute-'+$phase8ScratchToken)
 New-Item -ItemType Directory $phase8ScratchDirectory -Force|Out-Null
 [IO.File]::WriteAllText((Join-Path $phase8ScratchDirectory .phase8-diagnostic-scratch),('phase8-diagnostic-scratch-v1/'+$phase8ScratchToken))
 $phase8ScratchCompleted=$false
 try{& $DiagnosticWork $phase8ScratchDirectory;$phase8ScratchCompleted=$true}finally{if($phase8ScratchCompleted){Remove-Phase8DiagnosticScratch $DiagnosticRepository @{root=$phase8ScratchRoot;directory=$phase8ScratchDirectory;token=$phase8ScratchToken}}}
}
