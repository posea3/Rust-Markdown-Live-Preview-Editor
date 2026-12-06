#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-evidence-identities.ps1)
$script:editCostSourceCache=@{}
function Get-Phase8EditCostSources {
 param([string]$Repository,[string]$Commit)
 if($Commit-cnotmatch '^[a-f0-9]{40}$'){throw 'Edit-cost source commit differs'}
 $paths=@(git -C $Repository ls-tree -r --name-only $Commit -- Cargo.toml rust-toolchain.toml .cargo crates examples/ime-lab vendor/pulldown-cmark vendor/winit scripts/build-phase8-edit-costs.ps1 scripts/profile-phase8-edit-costs.ps1 scripts/phase8-edit-costs.ps1 scripts/phase8-edit-costs-provenance.ps1 scripts/tests/phase8-edit-costs.ps1 scripts/tests/phase8-edit-costs-provenance.ps1 | Sort-Object)
 if($LASTEXITCODE-ne 0-or $paths.Count-lt 100){throw 'Edit-cost source inventory unavailable'}
 return $paths
}
function Get-Phase8EditCostSourcePins {
 param([string]$Repository,[string]$Commit)
 $paths=@(Get-Phase8EditCostSources $Repository $Commit)
 # One immutable Git archive avoids hundreds of process launches per capture.
 $bytes=Read-Phase8GitBytes $Repository (@('-c','core.autocrlf=false','-c','core.eol=lf','archive','--format=tar',$Commit,'--')+$paths) 'Edit-cost source archive unavailable'
 $stream=[IO.MemoryStream]::new($bytes,$false);$reader=[System.Formats.Tar.TarReader]::new($stream,$false);$pins=@{}
 try{
  while($null-ne ($entry=$reader.GetNextEntry())){
   if($entry.Name-cin $paths-and $null-ne $entry.DataStream){$pins[$entry.Name]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($entry.DataStream))}
  }
 }finally{$reader.Dispose();$stream.Dispose()}
 if((Compare-Object @($pins.Keys|Sort-Object) $paths)){throw 'Edit-cost archived source membership differs'}
 return $pins
}
function Assert-Phase8EditCostProducer {
 param($Build,[string]$Repository,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 $commit=[string]$Build.source_commit
 $paths=@(Get-Phase8EditCostSources $Repository $commit)
 $driver='examples/ime-lab/src/edit_costs/driver.rs'
 if($driver-cnotin $paths){throw 'Edit-cost producer handshake missing'}
 $wire=Read-Phase8GitBytes $Repository @('show',($commit+':'+$driver)) 'Edit-cost producer unavailable'
 $matches=[regex]::Matches([Text.Encoding]::UTF8.GetString($wire),'"HELLO,([0-9]+),')
 if($matches.Count-ne 1-or $matches[0].Groups[1].Value-cne [string]$Protocol){throw 'Edit-cost producer protocol differs'}
 if($Build.source_sha256-isnot [Collections.IDictionary]-or (Compare-Object @($Build.source_sha256.Keys|Sort-Object) $paths)){throw 'Edit-cost source inventory differs'}
 $cacheKey=[IO.Path]::GetFullPath($Repository)+'/'+$commit
 if(-not $script:editCostSourceCache.ContainsKey($cacheKey)){
  $pins=Get-Phase8EditCostSourcePins $Repository $commit
  $script:editCostSourceCache[$cacheKey]=$pins
 }
 foreach($path in $paths){
  $pin=[string]$Build.source_sha256[$path]
  if($pin-cnotmatch '^[A-Fa-f0-9]{64}$'-or $pin.ToUpperInvariant()-cne $script:editCostSourceCache[$cacheKey][$path]){throw "Edit-cost source pin differs: $path"}
 }
}
function Read-Phase8EditCostBuild {
 param([string]$Manifest,[string]$Binary,[string]$Repository,[string]$Measurement,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 $build=Get-Content -LiteralPath $Manifest -Raw|ConvertFrom-Json -AsHashtable
 $features=@(Get-Phase8EditCostFeatures $Measurement)-join ','
 if($build.schema-ne 1-or $build.protocol-ne $Protocol-or $build.measurement-cne $Measurement-or $build.features-cne $features-or $build.lock_sha256-cnotmatch '^[A-Fa-f0-9]{64}$'-or $build.recipe_sha256-cnotmatch '^[A-Fa-f0-9]{64}$'-or $build.binary_sha256-cne (Get-FileHash -LiteralPath $Binary).Hash){throw 'Edit-cost frozen build identity differs'}
 Assert-Phase8EditCostProducer $build $Repository -Protocol $Protocol
 return $build
}
function Get-Phase8EditCostFeatures {
 param([string]$Measurement,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 if($Measurement-ceq 'cpu'){@('edit-cost-profiling')}
 elseif($Measurement-ceq 'allocation'){@('allocation-profiling','edit-cost-allocation-profiling','edit-cost-profiling')}
 else{throw 'Edit-cost measurement kind differs'}
}
function Get-Phase8EditCostArtifact {
 param([AllowEmptyCollection()][string[]]$Lines,[string]$Measurement,[ValidateSet(1,2,3,4,5)][int]$Protocol=1)
 $expected=@(Get-Phase8EditCostFeatures $Measurement -Protocol $Protocol)
 $records=@($Lines|ForEach-Object {$_|ConvertFrom-Json})
 $finished=@($records|Where-Object reason -CEQ build-finished)
 if($finished.Count-ne 1-or $records.Count-lt 2-or $records[-1].reason-cne 'build-finished'-or $finished[0].success-isnot [bool]-or -not $finished[0].success){throw 'Edit-cost Cargo build completion differs'}
 $artifacts=@(foreach($row in $records){
  if($row.reason-ceq 'compiler-artifact'-and $row.target.name-ceq 'mdedit-ime-lab'-and 'bin'-cin $row.target.kind-and $row.executable){$row}
 })
 if($artifacts.Count-ne 1){throw 'Edit-cost Cargo artifact membership differs'}
 $artifact=$artifacts[0]
 $absolute=[IO.Path]::IsPathFullyQualified([string]$artifact.executable)-or [string]$artifact.executable-cmatch '^[A-Za-z]:[\\/]'
 if(-not $absolute-or $artifact.profile.opt_level-cne '3'-or $artifact.profile.test-isnot [bool]-or $artifact.profile.test-or $artifact.profile.debug_assertions-isnot [bool]-or $artifact.profile.debug_assertions-or (@($artifact.features|Sort-Object)-join ',')-cne (@($expected|Sort-Object)-join ',')){throw 'Edit-cost Cargo artifact recipe/features differ'}
 if($Protocol-ge 3){
  # The bin feature list alone does not identify the streaming parser path.
  $dependencies=@{mdedit_core=@('source-text-profiling');mdedit_markdown=@('cost-profiling');mdedit_live=@('cost-profiling');pulldown_cmark=@()}
  if($Protocol-ge 4){$dependencies.pulldown_cmark=@('mdedit-storage-profiling')}
  foreach($name in $dependencies.Keys){
   $matches=@($records|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq $name})
   if($matches.Count-ne 1){throw "Edit-cost Cargo dependency membership differs: $name"}
   $dependency=$matches[0]
   if((@($dependency.target.kind)-join ',')-cne 'lib'-or $dependency.profile.opt_level-cne '3'-or $dependency.profile.test-isnot [bool]-or $dependency.profile.test-or $dependency.profile.debug_assertions-isnot [bool]-or $dependency.profile.debug_assertions-or (@($dependency.features|Sort-Object)-join ',')-cne (@($dependencies[$name]|Sort-Object)-join ',')){throw "Edit-cost Cargo dependency recipe/features differ: $name"}
  }
 }
 return [string]$artifact.executable
}
