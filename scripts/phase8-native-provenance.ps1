function Get-Phase8NativeArtifact {
 param([AllowEmptyCollection()][string[]]$Lines)
 $paths=@(foreach($line in $Lines){
  $row=$line|ConvertFrom-Json
  if($row.reason-ceq 'compiler-artifact'-and $row.target.name-ceq 'mdedit-ime-lab'-and 'bin'-cin $row.target.kind-and $row.executable){[string]$row.executable}
 })
 if($paths.Count-ne 1-or -not [IO.Path]::IsPathFullyQualified($paths[0])){throw 'Native Cargo executable artifact membership differs'}
 return $paths[0]
}
function Read-Phase8NativeBuild {
 param([string]$Manifest,[string]$Binary,[string]$Repository)
 $m=Get-Content -LiteralPath $Manifest -Raw|ConvertFrom-Json -AsHashtable
 if($m.schema-ne 2-or $m.source_commit-cnotmatch '^[a-f0-9]{40}$'-or $m.features-cne 'native-host-profiling'-or $m.binary_sha256-cne (Get-FileHash -LiteralPath $Binary).Hash-or $m.source_sha256.Count-lt 1){throw 'Native frozen build/binary provenance differs'}
 foreach($file in $m.source_sha256.Keys){if([IO.Path]::IsPathRooted($file)-or $file-match '(^|[\\/])\.\.([\\/]|$)'-or $m.source_sha256[$file]-cne (Get-FileHash -LiteralPath (Join-Path $Repository $file)).Hash){throw 'Native frozen source/tool provenance differs'}}
 return $m
}
