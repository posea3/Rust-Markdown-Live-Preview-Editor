#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildManifest,[Parameter(Mandatory)][string]$Profiler,
 [Parameter(Mandatory)][string]$Directory,[ValidateSet('mixed-1mb','mixed-10mb')][string]$Fixture,
 [ValidateSet('parse','constructor')][string]$Route,[string]$CandidateCommit='',[IO.FileStream]$CaptureLease)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-growth-copy.ps1)
$lease=Use-Phase8GrowthCopyCapture $repo $CaptureLease
try{
if(-not $IsWindows-or [IntPtr]::Size-ne 8-or @(git -C $repo status --porcelain -uno).Count){throw 'Native stack capture requires clean Windows64'}
$build=Get-Content -LiteralPath $BuildManifest -Raw|ConvertFrom-Json -AsHashtable
Assert-Phase8GrowthCopyNativeIdentity $repo $build ((git -C $repo rev-parse HEAD).Trim()) (Get-FileHash (Join-Path $repo Cargo.lock)).Hash
Assert-Phase8StackFreshBuild $build
$profilerIdentity=Assert-Phase8StackProfiler $Profiler
$kind='symbol-'+$Route;$base=Split-Path $BuildManifest -Parent;$binary=Join-Path $base ($kind+'.exe');$pdb=Join-Path $base ($kind+'.pdb')
$expected=Get-Phase8GrowthCopyRuntime $build.variant $CandidateCommit
if($build.kind-cne $kind-or $build.runtime_commit-cne $expected-or $build.debug-ne 1-or $build.features-cne $(if($Route-ceq 'constructor'){'constructor-profiling'}else{''})-or (Get-FileHash $binary).Hash-cne $build.binary_sha256-or (Get-FileHash $pdb).Hash-cne $build.pdb_sha256-or (Get-FileHash (Join-Path $repo crates/mdedit-markdown/examples/stack_cpu_profile.rs)).Hash-cne $build.stack_overlay_sha256){throw 'Native stack frozen producer differs'}
$null=Get-Phase8StackArtifact ([IO.File]::ReadAllLines((Join-Path $base ($kind+'-cargo.jsonl')))) $kind
$pins=Get-Phase8StackRuntimePins $repo $expected
if((Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($build.source_sha256.Keys|Sort-Object))){throw 'Native stack source inventory differs'}
foreach($key in $pins.Keys){if($pins[$key]-cne $build.source_sha256[$key]){throw 'Native stack source pin differs'}}
$output=Assert-Phase8GrowthCopyOutput $repo $Directory
New-Item -ItemType Directory $output|Out-Null;$profTemp=Join-Path $output profiler-temp;New-Item -ItemType Directory $profTemp|Out-Null
# Keep the PDB's original basename beside the byte-identical executable.
$producer=Join-Path $output producer;New-Item -ItemType Directory $producer|Out-Null
Copy-Item -LiteralPath $binary -Destination (Join-Path $producer stack_cpu_profile.exe)
Copy-Item -LiteralPath $pdb -Destination (Join-Path $producer stack_cpu_profile.pdb)
$binary=Join-Path $producer stack_cpu_profile.exe;$pdb=Join-Path $producer stack_cpu_profile.pdb
$id=[guid]::NewGuid().ToString('N');$policy='optimized'
$capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=0;fixture=$Fixture;route=$Route;policy=$policy;iterations=64;mode='cpu';kind=$kind;variant=$build.variant;source_commit=$expected;controller_commit=(git -C $repo rev-parse HEAD).Trim();build_controller_commit=$build.controller_commit;binary_sha256=$build.binary_sha256;pdb_sha256=$build.pdb_sha256;profiler_sha256=(Get-FileHash $Profiler).Hash;started_utc=[DateTimeOffset]::UtcNow.ToString('o');sample_seconds=3;weights='QPC stack residence; not exclusive CPU';minimum_samples=100;minimum_tagged_seconds=0.2;maximum_unresolved_fraction=0.05}
$capture|ConvertTo-Json|Set-Content (Join-Path $output capture.json)
$capture.pdb_identity=Get-Phase8StackPdbIdentity ([IO.File]::ReadAllBytes($binary)) ([IO.File]::ReadAllBytes($pdb))
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$binary;$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.Environment.Clear();$info.Environment['SystemRoot']=$env:SystemRoot;$info.Environment['PATH']=Join-Path $env:SystemRoot System32;$info.Environment['TEMP']=$profTemp;$info.Environment['TMP']=$profTemp;$info.Environment['MDEDIT_COPY_RUN_ID']=$id
foreach($arg in @($Fixture,$Route,$policy,'64')){$info.ArgumentList.Add($arg)}
$child=[Diagnostics.Process]::new();$child.StartInfo=$info;$prof=$null;$profStarted=$false;$cpu=[Collections.Generic.List[object]]::new();$lines=[Collections.Generic.List[string]]::new();$watch=[Diagnostics.Stopwatch]::StartNew();$status='failed';$failure='';$peak=0L;$creation=0L;$childPid=0;$done=$false;$doneAt=0.0;$errors=$null;$sampler=@{started=$false;tool_files=$profilerIdentity.files}
$errorStream=[IO.File]::Open((Join-Path $output stderr.log),[IO.FileMode]::CreateNew)
try{
 if(-not $child.Start()){throw 'Native target start failed'};$childPid=$child.Id;$capture.pid=$childPid;$creation=$child.StartTime.ToUniversalTime().ToFileTimeUtc();$errors=$child.StandardError.BaseStream.CopyToAsync($errorStream)
 while($true){
  $read=$child.StandardOutput.ReadLineAsync()
  while(-not $read.Wait(50)){$child.Refresh();$peak=[Math]::Max($peak,$child.PeakWorkingSet64);if($watch.Elapsed.TotalSeconds-ge 90-or $peak-gt 1500000000-or ($done-and $watch.Elapsed.TotalSeconds-$doneAt-ge 5)){throw 'Native target deadline/memory/shutdown guard'}}
  $line=$read.Result;if($null-eq $line){break};$lines.Add($line);$line|Add-Content (Join-Path $output stdout.log)
  if($line-ceq "READY,1,$id"){
   $child.Refresh();$capture.module_base=[string]$child.MainModule.BaseAddress.ToInt64();$capture.module_size=$child.MainModule.ModuleMemorySize
   $pi=[Diagnostics.ProcessStartInfo]::new();$pi.FileName=$profilerIdentity.path;$pi.UseShellExecute=$false;$pi.CreateNoWindow=$true;$pi.WindowStyle='Hidden'
   $pi.Environment['TEMP']=$profTemp;$pi.Environment['TMP']=$profTemp;$pi.Environment['_NT_SYMBOL_PATH']=$producer
   foreach($a in @(('/a:'+$childPid),('/o:'+(Join-Path $output profile.sleepy)),'/t:3','/q','/mt')){$pi.ArgumentList.Add($a)}
   $prof=[Diagnostics.Process]::new();$prof.StartInfo=$pi;if(-not $prof.Start()){throw 'Native sampler start failed'};$profStarted=$true
   $sampler=@{started=$true;tool_files=$profilerIdentity.files;pid=$prof.Id;creation_100ns=[string]$prof.StartTime.ToUniversalTime().ToFileTimeUtc();arguments=@($pi.ArgumentList);start_observer_tick=[Diagnostics.Stopwatch]::GetTimestamp()}
   # No external readiness signal is assumed. The workload tag and coverage
   # gate below exclude attach/protocol waits from interpreted stacks.
   $child.Refresh()
   $cpu.Add([pscustomobject]@{point='READY';run_id=$id;user_100ns=$child.UserProcessorTime.Ticks;kernel_100ns=$child.PrivilegedProcessorTime.Ticks;observer_tick=[Diagnostics.Stopwatch]::GetTimestamp()})
   $child.StandardInput.WriteLine("GO,1,$id");$child.StandardInput.Flush()
  }elseif($line.StartsWith("END,1,$id,",[StringComparison]::Ordinal)){
   $child.Refresh();$cpu.Add([pscustomobject]@{point='END';run_id=$id;user_100ns=$child.UserProcessorTime.Ticks;kernel_100ns=$child.PrivilegedProcessorTime.Ticks;observer_tick=[Diagnostics.Stopwatch]::GetTimestamp()})
   $remaining=[Math]::Max(0,[Math]::Min(30000,[int]((90-$watch.Elapsed.TotalSeconds)*1000)))
   if(-not $profStarted-or -not $prof.WaitForExit($remaining)-or $prof.ExitCode-ne 0){throw 'Native sampler completion failed'}
   $sampler.exit_code=$prof.ExitCode;$sampler.exit_100ns=[string]$prof.ExitTime.ToUniversalTime().ToFileTimeUtc()
   $child.StandardInput.WriteLine("PROOF,1,$id");$child.StandardInput.Flush()
  }elseif($line-ceq "DONE,1,$id"){$done=$true;$doneAt=$watch.Elapsed.TotalSeconds}
 }
 if(-not $done){throw 'Native target incomplete'};$status='completed'
}catch{$failure=$_.Exception.Message}
finally{
 $cleanup=Complete-Phase8StackProcesses $prof $profStarted $child $errors $failure ($status-cne 'completed');$completion=$cleanup.child
 foreach($key in 'exit_available','exit_code','exit_100ns','cleanup_error'){$sampler[$key]=$cleanup.sampler.$key}
 $cleanupError=$cleanup.cleanup_error;$peak=[Math]::Max($peak,$completion.peak);$failure=$completion.original_error
 if($cleanupError-or -not $completion.exit_available-or $completion.exit_code-ne 0){$status='failed';if(-not $failure){$failure=$cleanupError}}
 $watch.Stop();try{$errorStream.Dispose()}catch{$status='failed';$cleanupError+='; stderr dispose: '+$_.Exception.Message};try{$child.Dispose()}catch{$status='failed';$cleanupError+='; target dispose: '+$_.Exception.Message};$cpu|Export-Csv (Join-Path $output cpu.csv) -NoTypeInformation
 $capture|ConvertTo-Json|Set-Content (Join-Path $output capture.json);$sampler|ConvertTo-Json|Set-Content (Join-Path $output sampler.json)
 $process=@{schema=1;run_id=$id;pid=$childPid;status=$status;exit_code=$completion.exit_code;exit_available=$completion.exit_available;stderr_complete=$completion.stderr_complete;cleanup_error=$cleanupError;done=$done;error=$failure;process_creation_100ns=[string]$creation;process_exit_100ns=$completion.exit_100ns;elapsed_ms=$watch.Elapsed.TotalMilliseconds;observed_peak_working_set_bytes=$peak;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;stopwatch_frequency=[Diagnostics.Stopwatch]::Frequency;logical_processors=[Environment]::ProcessorCount}
 $process|ConvertTo-Json|Set-Content (Join-Path $output process.json)
}
if($status-cne 'completed'){throw "Native stack failed attempt retained: $failure"}
$result=Read-Phase8OwnedPayload $lines.ToArray() $capture $cpu.ToArray() $process
$result|ConvertTo-Json -Depth 4|Set-Content (Join-Path $output result.json)
$zip=[IO.Compression.ZipFile]::OpenRead((Join-Path $output profile.sleepy))
try{
 $expectedEntries=@('Callstacks.txt','IPCounts.txt','Stats.txt','Symbols.txt','Version 0.90 required')
 if((Compare-Object -CaseSensitive @($zip.Entries.FullName|Sort-Object) $expectedEntries)){throw 'Native profile parts/minidump differ'}
 foreach($entry in $zip.Entries){$reader=[IO.StreamReader]::new($entry.Open());try{$text=$reader.ReadToEnd();[IO.File]::WriteAllText((Join-Path $output $entry.FullName),$text)}finally{$reader.Dispose()}}
}finally{$zip.Dispose()}
$stats=[IO.File]::ReadAllLines((Join-Path $output Stats.txt));if($stats[0]-cne ('Filename: '+$binary)-or $stats[-1]-cnotmatch '^Samples: ([0-9]+)$'-or [long]$Matches[1]-lt 100){throw 'Native profile target/sample coverage differs'}
$samples=Read-Phase8StackSamples ([IO.File]::ReadAllLines((Join-Path $output Symbols.txt))) ([IO.File]::ReadAllLines((Join-Path $output IPCounts.txt))) ([IO.File]::ReadAllLines((Join-Path $output Callstacks.txt))) $Route stack_cpu_profile
if($samples.work_weight-lt 0.2D-or $samples.unresolved_weight-gt $samples.work_weight*0.05D){throw 'Native tagged/unresolved coverage differs'}
$samples.rows|Export-Csv (Join-Path $output stacks.csv) -NoTypeInformation
$samples|Select-Object * -ExcludeProperty rows,symbols|ConvertTo-Json|Set-Content (Join-Path $output samples.json)
"Captured native stack $($build.variant)/$Fixture/$Route"
}finally{if($lease.owned){$lease.stream.Dispose()}}
