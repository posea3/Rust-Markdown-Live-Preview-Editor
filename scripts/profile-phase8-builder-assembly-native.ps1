#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildManifest,[Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][string]$DiagnosticBaseline,[string]$CandidateCommit='',
 [ValidateSet('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense','metadata-scalars','deep-single','deep-wide')][string]$Fixture='mixed-1mb',
 [ValidateSet('build')][string]$Route='build',[ValidateRange(1,64)][int]$Iterations=16,
 [switch]$Native=$true,[string]$Profiler='',[IO.FileStream]$CaptureLease)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-builder-assembly.ps1)
$lease=Use-Phase8GrowthCopyCapture $repo $CaptureLease
try{
 if(-not $IsWindows-or [IntPtr]::Size-ne 8-or @(git -C $repo status --porcelain -uno).Count){throw 'Assembly native capture requires clean Windows64'}
 $head=(git -C $repo rev-parse HEAD).Trim();$build=Assert-Phase8BuilderAssemblyBuild $repo $BuildManifest $DiagnosticBaseline $CandidateCommit
 $kind=$build.kind;$base=Split-Path $BuildManifest -Parent;$binary=Join-Path $base ($kind+'.exe')
 if(-not $Native-or $kind-cnotin @('native','native-control')-or $Iterations-ne (Get-Phase8BuilderAssemblyBatch $Fixture $Route)){throw 'Native build/drop producer/route/batch differs'}
 $profilerIdentity=if($Native){Assert-Phase8StackProfiler $Profiler}else{$null}
 $output=Assert-Phase8BuilderAssemblyOutput $repo $Directory;New-Item -ItemType Directory $output|Out-Null
 $profTemp=Join-Path $output profiler-temp;New-Item -ItemType Directory $profTemp|Out-Null
 $pdbIdentity=''
 if($Native){
  $producer=Join-Path $output producer;New-Item -ItemType Directory $producer|Out-Null
  Copy-Item -LiteralPath $binary -Destination (Join-Path $producer consumer_native.exe)
  Copy-Item -LiteralPath (Join-Path $base ($kind+'.pdb')) -Destination (Join-Path $producer consumer_native.pdb)
  $binary=Join-Path $producer consumer_native.exe;$pdbIdentity=Get-Phase8StackPdbIdentity ([IO.File]::ReadAllBytes($binary)) ([IO.File]::ReadAllBytes((Join-Path $producer consumer_native.pdb)))
 }
 $id=[guid]::NewGuid().ToString('N');$mode=if($kind-ceq 'parse-allocation'){'allocation'}elseif($kind-ceq 'constructor-growth'){'growth'}else{'cpu'}
 $tools=@{};foreach($file in 'scripts/profile-phase8-builder-assembly-native.ps1','scripts/phase8-builder-assembly.ps1','scripts/phase8-builder-assembly-operations.csv','scripts/phase8-build-drop.ps1','scripts/phase8-consumer.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-growth-copy.ps1'){$tools[$file]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $file))))[0]}
 $capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=0;fixture=$Fixture;route=$Route;policy='optimized';iterations=$Iterations;mode=$mode;kind=$kind;variant=$build.variant;source_commit=$build.runtime_commit;controller_commit=$head;build_controller_commit=$build.controller_commit;binary_sha256=$build.binary_sha256;tool_sha256=$tools;validation_directory=$output;started_utc=[DateTimeOffset]::UtcNow.ToString('o')}
 if($Native){foreach($entry in @(@('pdb_identity',$pdbIdentity),@('pdb_sha256',$build.pdb_sha256),@('profiler_sha256',$profilerIdentity.binary_sha256),@('sample_seconds',3),@('attach_delay_ms',1000),@('weights','QPC stack residence; not exclusive CPU'),@('minimum_samples',100),@('minimum_tagged_seconds',0.2),@('maximum_unresolved_fraction',0.05))){$capture[$entry[0]]=$entry[1]}}
 $capture|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output capture.json)
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$binary;$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $info.Environment.Clear();$info.Environment['SystemRoot']=$env:SystemRoot;$info.Environment['PATH']=Join-Path $env:SystemRoot System32;$info.Environment['TEMP']=$profTemp;$info.Environment['TMP']=$profTemp;$info.Environment['MDEDIT_COPY_RUN_ID']=$id
 foreach($arg in @($Fixture,$Route,'optimized',[string]$Iterations)){$info.ArgumentList.Add($arg)}
 $child=[Diagnostics.Process]::new();$child.StartInfo=$info;$prof=$null;$profStarted=$false;$cpu=[Collections.Generic.List[object]]::new();$lines=[Collections.Generic.List[string]]::new()
 $watch=[Diagnostics.Stopwatch]::StartNew();$status='failed';$failure='';$peak=0L;$creation=0L;$childPid=0;$done=$false;$doneAt=0.0;$errors=$null;$sampler=@{started=$false}
 $errorStream=[IO.File]::Open((Join-Path $output stderr.log),[IO.FileMode]::CreateNew)
 try{
  if(-not $child.Start()){throw 'Assembly native target start failed'};$childPid=$child.Id;$capture.pid=$childPid;$creation=$child.StartTime.ToUniversalTime().ToFileTimeUtc();$errors=$child.StandardError.BaseStream.CopyToAsync($errorStream)
  $window='before-ready'
  while($true){
   $child.Refresh();$peak=[Math]::Max($peak,$child.PeakWorkingSet64);Assert-Phase8BuilderAssemblyGuard $watch.Elapsed.TotalSeconds $peak $done $doneAt
   $read=$child.StandardOutput.ReadLineAsync()
   while(-not $read.Wait(50)){$child.Refresh();$peak=[Math]::Max($peak,$child.PeakWorkingSet64);Assert-Phase8BuilderAssemblyGuard $watch.Elapsed.TotalSeconds $peak $done $doneAt}
   $line=$read.Result;Assert-Phase8BuilderAssemblyGuard $watch.Elapsed.TotalSeconds $peak $done $doneAt;if($null-eq $line){break};$lines.Add($line);$line|Add-Content (Join-Path $output stdout.log);$window=Move-Phase8BuilderAssemblyWindow $window $line $id
   if($line-ceq "READY,1,$id"){
    if($Native){
     $child.Refresh();$capture.module_base=[string]$child.MainModule.BaseAddress.ToInt64();$capture.module_size=$child.MainModule.ModuleMemorySize
     $pi=[Diagnostics.ProcessStartInfo]::new();$pi.FileName=$profilerIdentity.path;$pi.UseShellExecute=$false;$pi.CreateNoWindow=$true;$pi.WindowStyle='Hidden'
     $pi.Environment['TEMP']=$profTemp;$pi.Environment['TMP']=$profTemp;$pi.Environment['_NT_SYMBOL_PATH']=$producer
     foreach($a in @(('/a:'+$childPid),('/o:'+(Join-Path $output profile.sleepy)),'/t:3','/q','/mt')){$pi.ArgumentList.Add($a)}
     $prof=[Diagnostics.Process]::new();$prof.StartInfo=$pi;if(-not $prof.Start()){throw 'Assembly native sampler start failed'};$profStarted=$true
     $sampler=@{started=$true;tool_files=$profilerIdentity.files;pid=$prof.Id;creation_100ns=[string]$prof.StartTime.ToUniversalTime().ToFileTimeUtc();arguments=@($pi.ArgumentList);start_observer_tick=[Diagnostics.Stopwatch]::GetTimestamp()}
    }
    if($Native){Start-Sleep -Milliseconds 1000}
    Assert-Phase8BuilderAssemblyGuard $watch.Elapsed.TotalSeconds $peak $done $doneAt
    $cpu.Add((Get-Phase8SecondpassCpuObservation $child $id READY ([ref]$peak)))
    $child.StandardInput.WriteLine("GO,1,$id");$child.StandardInput.Flush()
   }elseif($line.StartsWith("END,1,$id,",[StringComparison]::Ordinal)){
    $cpu.Add((Get-Phase8SecondpassCpuObservation $child $id END ([ref]$peak)))
    if($Native){$remaining=[Math]::Max(0,[Math]::Min(30000,[int]((90-$watch.Elapsed.TotalSeconds)*1000)));if(-not $profStarted-or -not $prof.WaitForExit($remaining)-or $prof.ExitCode-ne 0){throw 'Assembly native sampler completion failed'};$sampler.exit_code=$prof.ExitCode;$sampler.exit_100ns=[string]$prof.ExitTime.ToUniversalTime().ToFileTimeUtc()}
    Assert-Phase8BuilderAssemblyGuard $watch.Elapsed.TotalSeconds $peak $done $doneAt
    $child.StandardInput.WriteLine("PROOF,1,$id");$child.StandardInput.Flush()
   }elseif($line-ceq "DONE,1,$id"){$done=$true;$doneAt=$watch.Elapsed.TotalSeconds}
  }
  if(-not $done-or $window-cne 'done'){throw 'Assembly native target incomplete'}
  if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count){throw 'Assembly native sources changed during capture'};$status='completed'
 }catch{$failure=$_.Exception.Message}
 finally{
  $cleanup=Complete-Phase8StackProcesses $prof $profStarted $child $errors $failure ($status-cne 'completed');$completion=$cleanup.child
  foreach($key in 'exit_available','exit_code','exit_100ns','cleanup_error'){$sampler[$key]=$cleanup.sampler.$key}
  $cleanupError=$cleanup.cleanup_error;$peak=[Math]::Max($peak,$completion.peak);$failure=$completion.original_error
  if($cleanupError-or -not $completion.exit_available-or $completion.exit_code-ne 0){$status='failed';if(-not $failure){$failure=if($cleanupError){$cleanupError}else{'Child exit code '+$completion.exit_code}}}
  $watch.Stop();try{$errorStream.Dispose()}catch{$status='failed';$cleanupError+='; stderr dispose: '+$_.Exception.Message};try{$child.Dispose()}catch{$status='failed';$cleanupError+='; target dispose: '+$_.Exception.Message}
  $cpu|Export-Csv (Join-Path $output cpu.csv) -NoTypeInformation;$capture|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output capture.json)
  if($Native){$sampler|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output sampler.json)}
  $process=@{schema=1;run_id=$id;pid=$childPid;status=$status;exit_code=$completion.exit_code;exit_available=$completion.exit_available;stderr_complete=$completion.stderr_complete;cleanup_error=$cleanupError;done=$done;error=$failure;process_creation_100ns=[string]$creation;process_exit_100ns=$completion.exit_100ns;elapsed_ms=$watch.Elapsed.TotalMilliseconds;observed_peak_working_set_bytes=$peak;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;stopwatch_frequency=[Diagnostics.Stopwatch]::Frequency;logical_processors=[Environment]::ProcessorCount}
  $process|ConvertTo-Json|Set-Content (Join-Path $output process.json)
 }
 if($status-cne 'completed'){throw "Assembly native failed attempt retained: $failure"}
 try{
  $validation=Read-Phase8BuilderAssemblyValidation $output $capture $process -ExtractNativeParts:$Native;$result=$validation.result
  if($Native){
   $samples=$validation.native
   $samples.rows|Export-Csv (Join-Path $output stacks.csv) -NoTypeInformation;$samples|Select-Object * -ExcludeProperty rows,result|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output samples.json)
  }
  @{schema=1;valid=$true;run_id=$id}|ConvertTo-Json|Set-Content (Join-Path $output verification.json)
 }catch{@{schema=1;valid=$false;run_id=$id;error=$_.Exception.Message;failure_identity=(Get-Phase8BuilderAssemblyFailureIdentity $_.Exception.Message $output)}|ConvertTo-Json|Set-Content (Join-Path $output verification.json);throw}
 $result|ConvertTo-Json -Depth 6|Set-Content (Join-Path $output result.json)
 "Captured assembly $($build.variant)/$kind/$Fixture/$Route/$id"
}finally{if($lease.owned){$lease.stream.Dispose()}}
