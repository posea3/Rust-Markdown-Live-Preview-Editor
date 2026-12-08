#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-growth-copy.ps1)
function Records([string]$Kind){
 $symbol=$Kind.StartsWith('symbol-');$name=if($symbol){'stack_cpu_profile'}else{'owned_payload_profile'}
 $features=if($symbol){@(Get-Phase8OwnedPayloadFeatures ($Kind.Replace('symbol-','')+'-cpu'))}else{@(Get-Phase8OwnedPayloadFeatures $Kind)}
 $r=@(foreach($n in @($name,'mdedit_markdown','mdedit_core','pulldown_cmark')){@{reason='compiler-artifact';package_id='path+file:///repo/vendor/pulldown-cmark#0.13.6';target=@{name=$n;kind=@($(if($n-ceq $name){'example'}else{'lib'}))};profile=@{opt_level='3';test=$false;debug_assertions=$false;overflow_checks=$false;debuginfo=[int]$symbol};features=@($(if($n-cin @($name,'mdedit_markdown')){$features}elseif($n-ceq 'pulldown_cmark'-and $Kind-ceq 'constructor-growth'){@('mdedit-copy-profiling','mdedit-storage-profiling')}));executable='C:\frozen\sample.exe'}})
 $ref=($r[-1]|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable;$ref.package_id='registry+https://github.com/rust-lang/crates.io-index#pulldown-cmark@0.13.6';$ref.features=@();$r+=$ref;$r+=@{reason='build-finished';success=$true};$r
}
$cases=0
foreach($kind in 'parse-cpu','parse-allocation','constructor-cpu','constructor-growth','symbol-parse','symbol-constructor'){
 $r=@(Records $kind);$null=Get-Phase8GrowthCopyArtifact @($r|ForEach-Object {$_|ConvertTo-Json -Depth 8 -Compress}) $kind;$cases++
 foreach($fault in 'debug','feature','duplicate','failed','overflow'){
  $bad=($r|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable
  switch($fault){debug{$bad[0].profile.debuginfo=2}feature{$bad[1].features+=@('cost-profiling')}duplicate{$bad=@($bad[0])+$bad}failed{$bad[-1].success=$false}overflow{$bad[0].profile.overflow_checks=$true}}
  $failed=$false;try{Get-Phase8GrowthCopyArtifact @($bad|ForEach-Object {$_|ConvertTo-Json -Depth 8 -Compress}) $kind|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted $kind/$fault"};$cases++
 }
}
"PASS: $cases growth/copy producer recipe/feature cases"
