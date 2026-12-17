#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildManifest,[Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][string]$DiagnosticBaseline,[string]$CandidateCommit='',
 [ValidateSet('mixed-10kb','mixed-100kb','mixed-1mb')][string]$Fixture='mixed-1mb',
 [ValidateSet('total','stages')][string]$Role='total',[ValidateSet('edit','selection')][string]$Action='edit',
 [ValidateRange(1,10)][int]$Samples=1,[ValidateRange(0,3)][int]$Warmups=0,[IO.FileStream]$CaptureLease)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-editor-memory-run.ps1)
foreach($entry in @(@($Fixture,@('mixed-10kb','mixed-100kb','mixed-1mb')),@($Role,@('total','stages')),@($Action,@('edit','selection')))){
 if($entry[0]-cnotin $entry[1]){throw 'Editor memory argument case differs'}
}
$lease=Use-Phase8GrowthCopyCapture $repo $CaptureLease
try{
 if(-not $IsWindows-or [IntPtr]::Size-ne 8-or @(git -C $repo status --porcelain -uno).Count){throw 'Editor memory capture requires clean Windows64'}
 $head=(git -C $repo rev-parse HEAD).Trim();$build=Read-Phase8EditorMemoryBuild $repo $BuildManifest $DiagnosticBaseline $CandidateCommit
 $binary=Join-Path (Split-Path $BuildManifest -Parent) native-editor.exe
 $output=Assert-Phase8NoallocOutput $repo $Directory;New-Item -ItemType Directory $output|Out-Null
 Copy-Item -LiteralPath $BuildManifest -Destination (Join-Path $output build-manifest.json)
 Copy-Item -LiteralPath (Join-Path (Split-Path $BuildManifest -Parent) native-editor-cargo.jsonl) -Destination (Join-Path $output native-editor-cargo.jsonl)
 $run=[guid]::NewGuid().ToString('N');$pipe=Get-Phase8EditorMemoryPipe $run
 $run|Set-Content -LiteralPath (Join-Path $output .native-profile-run)
 $tools=@{};foreach($file in Get-Phase8EditorMemoryTools){$tools[$file]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $file))))[0]}
 $capture=@{schema=6;memory_observer_schema=1;kind='native-editor';mode='cpu-memory';policy='optimized';variant=$build.variant;controller_commit=$head;tool_sha256=$tools;preparation='indexed';anchor_layout='optimized';refresh_reuse='optimized';first_refresh='optimized';action=$Action;formal=$true;build_manifest_sha256=(Get-FileHash -LiteralPath $BuildManifest).Hash;run_id=$run;source_commit=$build.runtime_commit;source_dirty=$false;binary_sha256=$build.binary_sha256;fixture=$Fixture;role=$Role;samples=$Samples;warmups=$Warmups;features='native-host-profiling';started_utc=[DateTimeOffset]::UtcNow.ToString('o')}
 $capture|ConvertTo-Json -Depth 6|Set-Content -LiteralPath (Join-Path $output capture.json)
 if($null-eq ('Phase8EditorMemoryObserver'-as [type])){Add-Type -Path @((Join-Path $PSScriptRoot phase8-editor-memory-fixture.cs),(Join-Path $PSScriptRoot phase8-editor-memory-observer.cs))}
 $observer=[Phase8EditorMemoryObserver]::new($pipe,$output,$run,$Fixture,$Role,$Samples,$Warmups,$build.binary_sha256,$build.runtime_commit,'indexed','optimized','optimized','optimized',$Action,6)
 $child=$null;$stdout=$null;$stderr=$null;$outTask=$null;$errTask=$null;$accepted=$false;$failure='';$ownedPid=0;$creation=0L;$exitTime=0L;$exitAvailable=$false;$exitCode=-1;$outComplete=$false;$errComplete=$false
 try{
  $info=[Diagnostics.ProcessStartInfo]::new($binary);$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.WorkingDirectory=$repo;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
  foreach($key in @($info.Environment.Keys)){if($key.StartsWith('MDEDIT_')){$null=$info.Environment.Remove($key)}}
  foreach($pair in @(@('PIPE',$pipe),@('RUN',$run),@('FIXTURE',$Fixture),@('ROLE',$Role),@('PREPARATION','indexed'),@('ANCHOR_LAYOUT','optimized'),@('REFRESH_REUSE','optimized'),@('FIRST_REFRESH','optimized'),@('ACTION',$Action),@('SAMPLES',[string]$Samples),@('WARMUPS',[string]$Warmups))){$info.Environment['MDEDIT_NATIVE_'+$pair[0]]=$pair[1]}
  $stdout=[IO.File]::Open((Join-Path $output stdout.log),[IO.FileMode]::CreateNew);$stderr=[IO.File]::Open((Join-Path $output stderr.log),[IO.FileMode]::CreateNew)
  $child=[Diagnostics.Process]::Start($info);$ownedPid=$child.Id;$creation=$child.StartTime.ToUniversalTime().ToFileTimeUtc()
  $outTask=$child.StandardOutput.BaseStream.CopyToAsync($stdout);$errTask=$child.StandardError.BaseStream.CopyToAsync($stderr)
  $accepted=$observer.Run($child)
  if(-not $accepted){$failure=(Get-Content -LiteralPath (Join-Path $output process.json) -Raw|ConvertFrom-Json).error}
 }catch{$failure=$_.Exception.Message}
 finally{
  try{if($null-ne $child){if(-not $child.HasExited){$child.Kill($true);if(-not $child.WaitForExit(5000)){throw 'Editor memory target shutdown deadline'}};$exitCode=$child.ExitCode;$exitTime=$child.ExitTime.ToUniversalTime().ToFileTimeUtc();$exitAvailable=$true}}catch{$failure+='; '+$_.Exception.Message}
  foreach($name in 'out','err'){
   $task=if($name-ceq 'out'){$outTask}else{$errTask};$complete=$false
   try{if($null-ne $task){if(-not $task.Wait(5000)){throw 'Editor memory stream drain deadline'};$null=$task.GetAwaiter().GetResult();$complete=$true}}catch{$failure+='; '+$_.Exception.Message}
   if($name-ceq 'out'){$outComplete=$complete}else{$errComplete=$complete}
  }
  foreach($stream in @($stdout,$stderr)){if($null-ne $stream){$stream.Dispose()}};$observer.Dispose();if($null-ne $child){$child.Dispose()}
  @{schema=1;run_id=$run;pid=$ownedPid;process_creation_100ns=[string]$creation;process_exit_100ns=[string]$exitTime;exit_available=$exitAvailable;exit_code=$exitCode;stdout_complete=$outComplete;stderr_complete=$errComplete;stdout_sha256=$(if(Test-Path (Join-Path $output stdout.log)){(Get-FileHash (Join-Path $output stdout.log)).Hash}else{''});stderr_sha256=$(if(Test-Path (Join-Path $output stderr.log)){(Get-FileHash (Join-Path $output stderr.log)).Hash}else{''});error=$failure}|ConvertTo-Json|Set-Content (Join-Path $output runner.json)
 }
 if(-not $accepted-or $failure){throw "Editor memory failed attempt retained: $failure"}
 if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count){throw 'Editor memory source changed during capture'}
 try{$result=Read-Phase8EditorMemoryRun $output $repo -Publish;@{schema=1;valid=$true;run_id=$run;memory_observer_schema=1}|ConvertTo-Json|Set-Content (Join-Path $output memory-verification.json)}catch{@{schema=1;valid=$false;run_id=$run;memory_observer_schema=1;error=$_.Exception.Message}|ConvertTo-Json|Set-Content (Join-Path $output memory-verification.json);throw}
 $result|ConvertTo-Json -Depth 12|Set-Content (Join-Path $output result.json)
 "Captured editor $($build.variant)/$Fixture/$Action/$Role/$run"
}finally{if($lease.owned){$lease.stream.Dispose()}}
