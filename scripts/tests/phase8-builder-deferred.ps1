#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $PSScriptRoot phase8-build-drop-comparison.ps1)
$actual=Get-Content (Join-Path $repo docs/performance/2026-12-09-build-drop-native/captures/diagnosis/diagnosis-01-baseline-mixed-1mb-build/result.json) -Raw|ConvertFrom-Json
$m=Model;$model=$m.results[$m.schedule[0].directory]
foreach($name in 'source_digest','syntax_digest','event_proof'){
 if($model.PSObject.Properties.Name-ccontains $name-and $actual.PSObject.Properties.Name-cnotcontains $name){throw "Native comparison model invents proof property: $name"}
}
& (Join-Path $PSScriptRoot phase8-build-drop-protocol.ps1) -Case protocol
'PASS: native proof model matches real result shape; wire source rejection retained'
