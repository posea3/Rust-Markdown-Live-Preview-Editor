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
function Assert-Phase8NativeProducerProtocol {
 param($Build,[ValidateSet(1,2,3,4,5,6)][int]$Protocol,[string]$Repository)
 . (Join-Path $PSScriptRoot 'phase8-evidence-identities.ps1')
 $sourceFile='examples/ime-lab/src/native_profile.rs'
 if($Build.source_commit-cnotmatch '^[a-f0-9]{40}$'){throw 'Native producer protocol revision differs'}
 $bytes=Read-Phase8GitBytes $Repository @('show',($Build.source_commit+':'+$sourceFile)) 'Native producer protocol source unavailable; fetch full Git history'
 Assert-Phase8Identity $Build.source_sha256.$sourceFile $bytes 'Native producer protocol source identity differs'
 $versions=@([regex]::Matches([Text.Encoding]::UTF8.GetString($bytes),'"hello,([1-6]),')|ForEach-Object {$_.Groups[1].Value}|Sort-Object -Unique)
 if($versions.Count-ne 1-or [int]$versions[0]-ne $Protocol){throw 'Native producer protocol differs from frozen source handshake'}
}
