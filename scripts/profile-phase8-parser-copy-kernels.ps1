#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Binary,[Parameter(Mandatory)][string]$BuildManifest,[Parameter(Mandatory)][string]$Directory,
 [ValidateSet('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense')][string]$Fixture='mixed-1mb',
 [ValidateSet('parse','constructor','growth')][string]$Route='parse',[ValidateSet('baseline','optimized','pr39')][string]$Policy='baseline',
 [ValidateRange(1,64)][int]$Iterations=8)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-parser-copy-kernels.ps1)
if(-not $IsWindows){throw 'Parser copy formal process CPU capture requires Windows'}
$binaryPath=(Resolve-Path -LiteralPath $Binary).ProviderPath;$build=Get-Content -LiteralPath $BuildManifest -Raw|ConvertFrom-Json -AsHashtable
$head=(git -C $repo rev-parse HEAD).Trim();$mode=[string]$build.mode
$ordinary=$build.kernel_kind-ceq 'ordinary-parse'
if(@(git -C $repo status --porcelain -uno).Count-or $build.schema-ne 1-or $build.binary_sha256-cne (Get-FileHash $binaryPath).Hash-or $build.lock_sha256-cne (Get-FileHash (Join-Path $repo Cargo.lock)).Hash){throw 'Parser copy frozen build/lock differs'}
if($ordinary){
 . (Join-Path $PSScriptRoot phase8-parser-storage-diagnostics.ps1)
 Assert-Phase8ParserCopyOrdinaryBuild $build $repo
 if($build.harness_commit-cne $head-or $Route-cne 'parse'-or $Policy-cne $(if($build.source_commit-ceq 'b263f6db7b7f84f200f526e9175b8f9a2e5a2ff3'){'baseline'}else{'optimized'})){throw 'Parser copy ordinary product/policy/harness differs'}
 $null=Get-Phase8ParserCopyOrdinaryArtifact ([IO.File]::ReadAllLines((Join-Path (Split-Path $BuildManifest -Parent) cpu-cargo.jsonl)))
}else{
 if($build.source_commit-cne $head-or $build.features-cne (@(Get-Phase8ParserCopyKernelFeatures $mode)-join ',')){throw 'Parser copy frozen source/features differ'}
 $recipe=Read-Phase8GitBytes $repo @('show',($head+':'+$build.recipe_path)) 'Parser copy recipe unavailable';Assert-Phase8Identity $build.recipe_sha256 $recipe 'Parser copy recipe pin differs'
 $null=Get-Phase8ParserCopyKernelArtifact ([IO.File]::ReadAllLines((Join-Path (Split-Path $BuildManifest -Parent) ($mode+'-cargo.jsonl')))) $mode
}
$pins=Get-Phase8EditCostSourcePins $repo $build.source_commit
if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($build.source_sha256.Keys|Sort-Object))){throw 'Parser copy frozen source inventory differs'}
foreach($key in $pins.Keys){if($pins[$key]-cne $build.source_sha256[$key]){throw 'Parser copy frozen source pin differs'}}
$output=[IO.Path]::GetFullPath($Directory);if(Test-Path -LiteralPath $output){throw 'Parser copy capture requires fresh directory'};New-Item -ItemType Directory $output|Out-Null
$id=[guid]::NewGuid().ToString('N');$started=[DateTimeOffset]::UtcNow
$tools=@{};foreach($file in 'scripts/profile-phase8-parser-copy-kernels.ps1','scripts/phase8-parser-copy-kernels.ps1'){$tools[$file]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $file))))[0]}
$capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=0;fixture=$Fixture;route=$Route;policy=$Policy;iterations=$Iterations;mode=$mode;source_commit=$build.source_commit;binary_sha256=$build.binary_sha256;started_utc=$started.ToString('o');tool_sha256=$tools}
if($ordinary){$capture.kernel_kind='ordinary-parse';$capture.harness_commit=$build.harness_commit;$capture.build_manifest_sha256=(Get-FileHash -LiteralPath $BuildManifest).Hash}
$capture|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output capture.json)
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$binaryPath;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.Environment['MDEDIT_COPY_RUN_ID']=$id
foreach($arg in @($Fixture,$Route,$Policy,[string]$Iterations)){$info.ArgumentList.Add($arg)}
$child=[Diagnostics.Process]::new();$child.StartInfo=$info;$watch=[Diagnostics.Stopwatch]::StartNew();$cpu=[Collections.Generic.List[object]]::new()
$stream=[IO.File]::Open((Join-Path $output stdout.log),[IO.FileMode]::CreateNew);$buffer=[byte[]]::new(4096);$pending=[Text.StringBuilder]::new()
$status='failed';$failure='';$peak=0L;$creation=0L;$exitTime=0L;$exitCode=-1;$done=$false;$doneAt=0.0;$childPid=0;$errors=$null
try{
 if(-not $child.Start()){throw 'Parser copy process did not start'};$childPid=$child.Id;$capture.pid=$childPid;$creation=$child.StartTime.ToUniversalTime().ToFileTimeUtc();$errors=$child.StandardError.ReadToEndAsync()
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
 if(-not $child.WaitForExit(5000)-or -not $done-or $child.ExitCode-ne 0){throw 'Parser copy incomplete process'}
 if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count){throw 'Parser copy sources changed during capture'}
 $status='completed'
}catch{$failure=$_.Exception.Message}
finally{
 if($childPid){if(-not $child.HasExited){$child.Kill($true);$child.WaitForExit()};$child.Refresh();$peak=[Math]::Max($peak,$child.PeakWorkingSet64);$exitCode=$child.ExitCode;$exitTime=$child.ExitTime.ToUniversalTime().ToFileTimeUtc()}
 $watch.Stop();$stream.Dispose();$cpu|Export-Csv (Join-Path $output cpu.csv) -NoTypeInformation
 [IO.File]::WriteAllText((Join-Path $output stderr.log),$(if($errors){$errors.GetAwaiter().GetResult()}else{''}),[Text.UTF8Encoding]::new($false))
 $capture|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output capture.json)
 $process=@{schema=1;run_id=$id;pid=$childPid;status=$status;exit_code=$exitCode;done=$done;error=$failure;process_creation_100ns=[string]$creation;process_exit_100ns=[string]$exitTime;elapsed_ms=$watch.Elapsed.TotalMilliseconds;observed_peak_working_set_bytes=$peak;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;stopwatch_frequency=[Diagnostics.Stopwatch]::Frequency;logical_processors=[Environment]::ProcessorCount}
 $process|ConvertTo-Json|Set-Content (Join-Path $output process.json);$child.Dispose()
}
if($status-cne 'completed'){throw "Parser copy failed capture retained: $failure"}
try{$result=Read-Phase8ParserCopyKernel ([IO.File]::ReadAllLines((Join-Path $output stdout.log))) $capture $cpu.ToArray() $process;@{schema=1;valid=$true;run_id=$id}|ConvertTo-Json|Set-Content (Join-Path $output verification.json)}
catch{@{schema=1;valid=$false;run_id=$id;error=$_.Exception.Message}|ConvertTo-Json|Set-Content (Join-Path $output verification.json);throw}
$result|ConvertTo-Json -Depth 4|Set-Content (Join-Path $output result.json)
"Captured parser copy $mode/$Fixture/$Route/$Policy/$id"
