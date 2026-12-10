#Requires -Version 7.3
param([ValidateSet('native-failure','history')][string]$Case)
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent;. (Join-Path $repo scripts/phase8-builder-assembly-evidence.ps1)
if($Case-ceq 'native-failure'){
 $d=Join-Path $repo docs/performance/2026-12-09-builder-assembly/captures/diagnosis-native/diagnosis-native-01-baseline-mixed-1mb-native-control
 $c=Get-Content (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$p=Get-Content (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable
 $c.minimum_tagged_seconds=0.1;$r=Read-Phase8BuilderAssemblyWorkload $d;$errorText=''
 try{$null=Read-Phase8BuilderAssemblyNative $d $c $p $r}catch{$errorText=$_.Exception.Message}
 if(-not $errorText){throw 'Native failure fixture did not fail'}
 $v=@{valid=$false;run_id=$c.run_id;error=$errorText}
 Assert-Phase8BuilderAssemblyFailedVerification $d $c $p $v $errorText
 $failed=$false;try{Assert-Phase8BuilderAssemblyFailedVerification $d $c $p $v 'different original reason'}catch{$failed=$true};if(-not $failed){throw 'Original native failure reason changed'}
 Invoke-Phase8DiagnosticScratch $repo (Join-Path $repo target/phase-08-builder-assembly/native-failure-model) {param($scratch)
  foreach($file in Get-ChildItem -LiteralPath $d -File){if($file.Name-cne 'profile.sleepy'){Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $scratch $file.Name)}}
  $zip=[IO.Compression.ZipFile]::Open((Join-Path $scratch profile.sleepy),[IO.Compression.ZipArchiveMode]::Create);try{$null=$zip.CreateEntry('wrong.txt')}finally{$zip.Dispose()}
  $cc=Get-Content (Join-Path $scratch capture.json) -Raw|ConvertFrom-Json -AsHashtable;$nativeError='Build/drop native native parts/minidump differ'
  foreach($extract in $false,$true){$failed=$false;try{$null=Read-Phase8BuilderAssemblyValidation $scratch $cc $p -ExtractNativeParts:$extract}catch{$failed=$_.Exception.Message-ceq $nativeError};if(-not $failed){throw 'Collection/replay native parts stage differs'}}
  Assert-Phase8BuilderAssemblyFailedVerification $scratch $cc $p @{valid=$false;run_id=$cc.run_id;error=$nativeError} $nativeError
 }
 'PASS: 5 native coverage/parts/exact-reason collection and failure-replay regressions'
}else{
 function Row([int]$Sequence,[string]$Status,[long]$Tick,[bool]$Included=$true){[pscustomobject]@{group='cpu';cohort='first';sequence=$Sequence;status=$Status;included=$Included;started_utc=([DateTimeOffset]::FromUnixTimeSeconds($Tick).ToString('o'));pid=1;start=([DateTimeOffset]::FromUnixTimeSeconds($Tick).UtcDateTime.ToFileTimeUtc());end=([DateTimeOffset]::FromUnixTimeSeconds($Tick+1).UtcDateTime.ToFileTimeUtc())}}
 $good=@((Row 1 completed 1),(Row 2 rejected 3 $false),(Row 2 failed 5 $false),(Row 2 completed 7),(Row 3 completed 9));$good[1].pid=0;$good[1].start=0;$good[1].end=0;$good[2].pid=0;$good[2].start=0;$good[2].end=0
 $good[2].cohort='failure';$good[3].cohort='retry';$good[4].cohort='retry';Assert-Phase8BuilderAssemblyAttemptHistory $good;$cases=1
 foreach($fault in 'initial-skip','initial-failure','rejected-skip','failed-skip','excluded-skip','phase','timestamp','partial-lifetime','overlap','next-before-exit','invented-prelaunch','sampler-open','sampler-overlap'){
  $rows=@($good|ForEach-Object {$_.PSObject.Copy()})
  switch($fault){initial-skip{$rows[0].sequence=48}initial-failure{$rows[0].sequence=48;$rows[0].status='failed';$rows[0].included=$false;$rows[0].pid=0;$rows[0].start=0;$rows[0].end=0}rejected-skip{$rows[1].sequence=48}failed-skip{$rows[2].sequence=48}excluded-skip{$rows[0].included=$false;$rows[0].sequence=48}phase{$rows[1].group='native'}timestamp{$rows[1].started_utc=$rows[0].started_utc}partial-lifetime{$rows[2].pid=2;$rows[2].start=$rows[0].start;$rows[2].end=0}overlap{$rows[3].start=$rows[0].start}next-before-exit{$rows[0].end=$rows[3].end}invented-prelaunch{$rows[1].start=1}sampler-open{$rows[0]|Add-Member sampler_pid 2;$rows[0]|Add-Member sampler_start $rows[0].start;$rows[0]|Add-Member sampler_end 0;$rows[0]|Add-Member sampler_exit_available $false}sampler-overlap{$rows[0]|Add-Member sampler_pid 2;$rows[0]|Add-Member sampler_start $rows[0].start;$rows[0]|Add-Member sampler_end $rows[3].end;$rows[0]|Add-Member sampler_exit_available $true}}
  $failed=$false;try{Assert-Phase8BuilderAssemblyAttemptHistory $rows}catch{$failed=$true};if(-not $failed){throw "Accepted all-attempt history $fault"};$cases++
 }
 # A completed excluded occurrence may be retried but cannot skip another occurrence.
 $excluded=@((Row 1 completed 1 $false),(Row 1 completed 3),(Row 2 completed 5));$excluded[1].cohort='retry';$excluded[2].cohort='retry';Assert-Phase8BuilderAssemblyAttemptHistory $excluded;$cases++
 $excluded=@((Row 1 completed 1 $false),(Row 2 completed 3 $false),(Row 1 completed 5),(Row 2 completed 7));$excluded[2].cohort='retry';$excluded[3].cohort='retry';Assert-Phase8BuilderAssemblyAttemptHistory $excluded;$cases++
 "PASS: $cases all-attempt sequence/retry/catalog/lifetime regressions"
}
