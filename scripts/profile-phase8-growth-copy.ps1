#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Binary,[Parameter(Mandatory)][string]$BuildManifest,[Parameter(Mandatory)][string]$Directory,
 [ValidateSet('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense','metadata-scalars','deep-single','deep-wide')][string]$Fixture='mixed-1mb',
 [ValidateSet('parse','constructor','growth')][string]$Route='parse',[ValidateSet('baseline','optimized')][string]$Policy='optimized',
 [ValidateRange(1,64)][int]$Iterations=8,[string]$CandidateCommit='',[IO.FileStream]$CaptureLease)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-growth-copy.ps1)
$lease=Use-Phase8GrowthCopyCapture $repo $CaptureLease
try{
if(-not $IsWindows){throw 'Parser copy formal process CPU capture requires Windows'}
$binaryPath=(Resolve-Path -LiteralPath $Binary).ProviderPath;$build=Get-Content -LiteralPath $BuildManifest -Raw|ConvertFrom-Json -AsHashtable
$head=(git -C $repo rev-parse HEAD).Trim();$mode=if($build.kind-ceq 'parse-allocation'){'allocation'}elseif($build.kind-ceq 'constructor-growth'){'growth'}else{'cpu'}
if($build.kind-cnotin @('parse-cpu','parse-allocation','constructor-cpu','constructor-growth')){throw 'Normal stack comparison kind differs'}
$expectedRuntime=Get-Phase8GrowthCopyRuntime $build.variant $CandidateCommit
$expectedRoute=if($build.kind-ceq 'constructor-cpu'){'constructor'}elseif($build.kind-ceq 'constructor-growth'){'growth'}else{'parse'}
Assert-Phase8StackFreshBuild $build
Assert-Phase8GrowthCopyBuildController $repo $build.controller_commit $head $expectedRuntime
if(@(git -C $repo status --porcelain -uno).Count-or $build.runtime_commit-cne $expectedRuntime-or $build.binary_sha256-cne (Get-FileHash $binaryPath).Hash-or $build.lock_sha256-cne (Get-FileHash (Join-Path $repo Cargo.lock)).Hash-or $build.debug-ne 0-or $build.features-cne (@(Get-Phase8OwnedPayloadFeatures $build.kind)-join ',')-or $Route-cne $expectedRoute-or $Policy-cne 'optimized'){throw 'Stack CPU frozen producer differs'}
$null=Get-Phase8GrowthCopyArtifact ([IO.File]::ReadAllLines((Join-Path (Split-Path $BuildManifest -Parent) ($build.kind+'-cargo.jsonl')))) $build.kind
$pins=Get-Phase8StackRuntimePins $repo $build.runtime_commit
if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($build.source_sha256.Keys|Sort-Object))){throw 'Stack CPU source inventory differs'}
foreach($key in $pins.Keys){if($pins[$key]-cne $build.source_sha256[$key]){throw 'Stack CPU source pin differs'}}
$output=Assert-Phase8GrowthCopyOutput $repo $Directory;New-Item -ItemType Directory $output|Out-Null
$id=[guid]::NewGuid().ToString('N');$started=[DateTimeOffset]::UtcNow
$tools=@{};foreach($file in 'scripts/profile-phase8-growth-copy.ps1','scripts/phase8-growth-copy.ps1','scripts/phase8-owned-payload.ps1'){$tools[$file]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $file))))[0]}
$capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=0;fixture=$Fixture;route=$Route;policy=$Policy;iterations=$Iterations;mode=$mode;kind=$build.kind;source_commit=$build.runtime_commit;controller_commit=$head;build_controller_commit=$build.controller_commit;variant=$build.variant;binary_sha256=$build.binary_sha256;started_utc=$started.ToString('o');tool_sha256=$tools}
$capture|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output capture.json)
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$binaryPath;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.Environment['MDEDIT_COPY_RUN_ID']=$id
foreach($arg in @($Fixture,$Route,$Policy,[string]$Iterations)){$info.ArgumentList.Add($arg)}
$child=[Diagnostics.Process]::new();$child.StartInfo=$info;$watch=[Diagnostics.Stopwatch]::StartNew();$cpu=[Collections.Generic.List[object]]::new()
$stream=[IO.File]::Open((Join-Path $output stdout.log),[IO.FileMode]::CreateNew);$buffer=[byte[]]::new(4096);$pending=[Text.StringBuilder]::new()
$errorStream=[IO.File]::Open((Join-Path $output stderr.log),[IO.FileMode]::CreateNew)
$status='failed';$failure='';$peak=0L;$creation=0L;$exitTime=0L;$exitCode=-1;$done=$false;$doneAt=0.0;$childPid=0;$errors=$null
try{
 if(-not $child.Start()){throw 'Parser copy process did not start'};$childPid=$child.Id;$capture.pid=$childPid;$creation=$child.StartTime.ToUniversalTime().ToFileTimeUtc();$errors=$child.StandardError.BaseStream.CopyToAsync($errorStream)
 $read=$child.StandardOutput.BaseStream.ReadAsync($buffer,0,$buffer.Length)
 while($true){
  $child.Refresh();$peak=[Math]::Max($peak,$child.PeakWorkingSet64)
  if($watch.Elapsed.TotalSeconds-ge 90-or $peak-gt 1500000000-or ($done-and -not $child.HasExited-and $watch.Elapsed.TotalSeconds-$doneAt-ge 5)){throw 'Parser copy process deadline/working-set/shutdown guard'}
  if(-not $read.Wait(50)){continue};$count=$read.Result
  if($count-eq 0){if($pending.Length){throw 'Parser copy torn final record'};break};$stream.Write($buffer,0,$count)
  for($i=0;$i-lt $count;$i++){
   $b=$buffer[$i];if($b-gt 127){throw 'Parser copy wire encoding differs'}
   if($b-ne 10){$null=$pending.Append([char]$b);continue}
   $line=$pending.ToString().TrimEnd("`r");$null=$pending.Clear()
   if($line-ceq "READY,1,$id"-or $line.StartsWith("END,1,$id,",[StringComparison]::Ordinal)){
    $point=if($line.StartsWith('READY,',[StringComparison]::Ordinal)){'READY'}else{'END'};$child.Refresh()
    $cpu.Add([pscustomobject]@{point=$point;run_id=$id;user_100ns=$child.UserProcessorTime.Ticks;kernel_100ns=$child.PrivilegedProcessorTime.Ticks;observer_tick=[Diagnostics.Stopwatch]::GetTimestamp()})
    $child.StandardInput.WriteLine($(if($point-ceq 'READY'){"GO,1,$id"}else{"PROOF,1,$id"}));$child.StandardInput.Flush()
   }elseif($line-ceq "DONE,1,$id"){if($done){throw 'Parser copy duplicate DONE'};$done=$true;$doneAt=$watch.Elapsed.TotalSeconds}
  }
  $read=$child.StandardOutput.BaseStream.ReadAsync($buffer,0,$buffer.Length)
 }
 if(-not $done){throw 'Parser copy incomplete process'}
 if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count){throw 'Parser copy sources changed during capture'}
 $status='completed'
}catch{$failure=$_.Exception.Message}
finally{
 $completion=[pscustomobject]@{original_error=$failure;cleanup_error='';exit_available=$false;exit_code=$null;exit_100ns=$null;stderr_complete=$false;peak=0L}
 if($childPid){$completion=Complete-Phase8OwnedPayloadChild $child $errors $failure ($status-cne 'completed')}
 $peak=[Math]::Max($peak,$completion.peak);$exitCode=$completion.exit_code;$exitTime=$completion.exit_100ns;$failure=$completion.original_error
 if($completion.cleanup_error-or ($completion.exit_available-and $exitCode-ne 0)){$status='failed';if(-not $failure){$failure=if($completion.cleanup_error){$completion.cleanup_error}else{'Child exit code '+$exitCode}}}
 $watch.Stop();$stream.Dispose();$child.Dispose();$errorStream.Dispose();$cpu|Export-Csv (Join-Path $output cpu.csv) -NoTypeInformation
 $capture|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output capture.json)
 $process=@{schema=1;run_id=$id;pid=$childPid;status=$status;exit_code=$exitCode;exit_available=$completion.exit_available;stderr_complete=$completion.stderr_complete;cleanup_error=$completion.cleanup_error;done=$done;error=$failure;process_creation_100ns=[string]$creation;process_exit_100ns=$exitTime;elapsed_ms=$watch.Elapsed.TotalMilliseconds;observed_peak_working_set_bytes=$peak;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;stopwatch_frequency=[Diagnostics.Stopwatch]::Frequency;logical_processors=[Environment]::ProcessorCount}
 $process|ConvertTo-Json|Set-Content (Join-Path $output process.json)
}
if($status-cne 'completed'){throw "Parser copy failed capture retained: $failure"}
try{$result=Read-Phase8OwnedPayload ([IO.File]::ReadAllLines((Join-Path $output stdout.log))) $capture $cpu.ToArray() $process;@{schema=1;valid=$true;run_id=$id}|ConvertTo-Json|Set-Content (Join-Path $output verification.json)}
catch{@{schema=1;valid=$false;run_id=$id;error=$_.Exception.Message}|ConvertTo-Json|Set-Content (Join-Path $output verification.json);throw}
$result|ConvertTo-Json -Depth 4|Set-Content (Join-Path $output result.json)
"Captured owned payload $mode/$Fixture/$Route/$Policy/$id"
}finally{if($lease.owned){$lease.stream.Dispose()}}
