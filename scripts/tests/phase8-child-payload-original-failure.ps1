#Requires -Version 7.3
param([string]$Directory='')
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-child-payload-evidence.ps1)
if(-not $Directory){$Directory=Join-Path $repo docs/performance/2026-12-10-child-payload/captures/diagnosis-native/diagnosis-native-01-baseline-mixed-1mb-native-control}
$c=Get-Content (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
$p=Get-Content (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable
$v=Get-Content (Join-Path $Directory verification.json) -Raw|ConvertFrom-Json -AsHashtable
$s=Get-Content (Join-Path $Directory sampler.json) -Raw|ConvertFrom-Json -AsHashtable
if($p.status-cne 'completed'-or $v.valid-or $v.error-cne 'No tagged workload stack'-or -not $p.exit_available-or -not $s.exit_available){throw 'Original failed verification/lifetimes changed'}
Assert-Phase8ChildPayloadFailedVerification $Directory $c $p $v $v.error
$life=Get-Phase8ChildPayloadSamplerLifetime $s $p
if($life.sampler_pid-le 0-or $life.sampler_end-le $life.sampler_start){throw 'Original failed sampler lifetime lost'}
foreach($fault in 'reason','identity','cleanup'){
 $vv=$v.Clone();$pp=$p.Clone();$message=$v.error
 switch($fault){reason{$message+=' changed'}identity{$vv.failure_identity+=' changed'}cleanup{$pp.exit_available=$false}}
 $failed=$false;try{Assert-Phase8ChildPayloadFailedVerification $Directory $c $pp $vv $message}catch{$failed=$true};if(-not $failed){throw "Accepted changed original failure $fault"}
}
'PASS: 4 actual unresolved-symbol failure/reason/identity/closed-lifetime cases; raw untouched'
