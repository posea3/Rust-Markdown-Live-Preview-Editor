#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-metadata-cpu.ps1)
$policy=Get-Content -LiteralPath (Join-Path $repo scripts/phase8-noalloc-inventory.json) -Raw|ConvertFrom-Json -AsHashtable
$entry=@($policy.builds|Where-Object kind -CEQ cpu)[0]
$legacy=Get-Content -LiteralPath (Join-Path $repo ('docs/performance/2026-12-13-noalloc-editor/'+$entry.manifest)) -Raw|ConvertFrom-Json -AsHashtable
function Copy-Build($b) { $b|ConvertTo-Json -Depth 30|ConvertFrom-Json -AsHashtable }
$a=Copy-Build $legacy;$a.kind='metadata-cpu';$a.variant='baseline';$a.runtime_commit='1'*40;$a.controller_commit='3'*40;$a.features='consumer-kernel';$a.debug=0
$a.cargo_arguments=@(Get-Phase8MetadataCargoArguments $a.recipe $a.kind 'C:\metadata-source\Cargo.toml' 'C:\metadata-cache')
$b=Copy-Build $a;$b.variant='candidate';$b.runtime_commit='2'*40
Assert-Phase8MetadataBuildPair @($a,$b)
$passed=1
$originalRecords=@(foreach($variant in 'baseline','candidate'){foreach($kind in Get-Phase8MetadataKinds){
 $copy=Copy-Build $(if($variant-ceq'baseline'){$a}else{$b});$copy.kind=$kind;$copy.features=@(Get-Phase8MetadataFeatures $kind)-join','
 $copy.cargo_arguments=@(Get-Phase8MetadataCargoArguments $copy.recipe $kind 'C:\metadata-source\Cargo.toml' 'C:\metadata-cache')
 $record=[ordered]@{};foreach($key in $copy.Keys){$record[$key]=$copy[$key]};$record
}})
# The real builder passes OrderedDictionary records before JSON serialization.
Assert-Phase8MetadataBuildPair $originalRecords;$passed++
foreach($kind in Get-Phase8MetadataKinds){
 $c=Copy-Build $a;$c.kind=$kind;$c.features=@(Get-Phase8MetadataFeatures $kind)-join','
 $c.cargo_arguments=@(Get-Phase8MetadataCargoArguments $c.recipe $kind 'C:\metadata-source\Cargo.toml' 'C:\metadata-cache')
 Assert-Phase8MetadataCargoCommand $c $kind
 if($kind-ceq'cpu'-and $c.cargo_arguments-ccontains'--features'){throw 'Ordinary CPU has diagnostic features'}
 if($kind-ceq'metadata-cpu'-and $c.features-cne'consumer-kernel'){throw 'Dedicated CPU has counters/labels'}
 if($kind-ceq'metadata-requests'-and $c.features-cne'consumer-kernel,metadata-profiling'){throw 'Allocator scope feature differs'}
 $passed++
 $c.cargo_arguments+=@('--features','builder-stack-labels')
 $caught=$false;try{Assert-Phase8MetadataCargoCommand $c $kind}catch{$caught=$true}
 if(-not$caught){throw 'Duplicate/instrumented feature command admitted'};$passed++
}
$bad=@(
 {param($b)$b.cargo_arguments=@(Get-Phase8MetadataCargoArguments $b.recipe $b.kind 'C:\other-source\Cargo.toml' 'C:\metadata-cache')},
 {param($b)$b.cargo_arguments=@(Get-Phase8MetadataCargoArguments $b.recipe $b.kind 'C:\metadata-source\Cargo.toml' 'C:\other-cache')},
 {param($b)$b.variant='baseline'},
 {param($b)$b.runtime_commit='1'*40},
 {param($b)$b.controller_commit='4'*40},
 {param($b)$b.recipe.compiler_sha256='A'*64},
 {param($b)$b.recipe.cargo_sha256='B'*64},
 {param($b)$b.features='consumer-kernel,metadata-profiling'},
 {param($b)$b.debug=1}
)
foreach($change in $bad){$c=Copy-Build $b;&$change $c;$caught=$false;try{Assert-Phase8MetadataBuildPair @($a,$c)}catch{$caught=$true};if(-not$caught){throw 'Mismatched source/cache/recipe pair admitted: '+$change};$passed++}
"Metadata build models: $passed passed"
