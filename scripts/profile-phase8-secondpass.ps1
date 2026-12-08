#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildManifest,[Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][string]$DiagnosticBaseline,[string]$CandidateCommit='',
 [ValidateSet('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense','metadata-scalars','deep-single','deep-wide')][string]$Fixture='mixed-1mb',
 [ValidateSet('parse','constructor','events','growth')][string]$Route='parse',[ValidateRange(1,64)][int]$Iterations=16,
 [switch]$Native,[string]$Profiler='',[IO.FileStream]$CaptureLease)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-secondpass.ps1)
$lease=Use-Phase8GrowthCopyCapture $repo $CaptureLease
try{
 if(-not $IsWindows-or [IntPtr]::Size-ne 8-or @(git -C $repo status --porcelain -uno).Count){throw 'Second-pass capture requires clean Windows64'}
 $head=(git -C $repo rev-parse HEAD).Trim();$build=Assert-Phase8SecondpassBuild $repo $BuildManifest $DiagnosticBaseline $CandidateCommit
 $kind=$build.kind;$base=Split-Path $BuildManifest -Parent;$binary=Join-Path $base ($kind+'.exe')
 if(($Native-and ($kind-cne 'symbol'-or $Iterations-ne 64))-or (-not $Native-and $kind-ceq 'symbol')-or ($kind-cin @('cpu','symbol')-and $Route-cnotin @('parse','constructor','events'))-or ($kind-ceq 'access'-and ($Route-cne 'events'-or $Iterations-ne 1))-or ($kind-ceq 'parse-allocation'-and ($Route-cne 'parse'-or $Iterations-ne 1))-or ($kind-ceq 'constructor-growth'-and ($Route-cne 'growth'-or $Iterations-ne 1))){throw 'Second-pass producer/route/work differs'}
 $profilerIdentity=if($Native){Assert-Phase8StackProfiler $Profiler}else{$null}
 $output=Assert-Phase8SecondpassOutput $repo $Directory;New-Item -ItemType Directory $output|Out-Null
 $profTemp=Join-Path $output profiler-temp;New-Item -ItemType Directory $profTemp|Out-Null
 $pdbIdentity=''
 if($Native){
  $producer=Join-Path $output producer;New-Item -ItemType Directory $producer|Out-Null
  Copy-Item -LiteralPath $binary -Destination (Join-Path $producer secondpass_cpu.exe)
  Copy-Item -LiteralPath (Join-Path $base symbol.pdb) -Destination (Join-Path $producer secondpass_cpu.pdb)
  $binary=Join-Path $producer secondpass_cpu.exe;$pdbIdentity=Get-Phase8StackPdbIdentity ([IO.File]::ReadAllBytes($binary)) ([IO.File]::ReadAllBytes((Join-Path $producer secondpass_cpu.pdb)))
 }
 $id=[guid]::NewGuid().ToString('N');$mode=if($kind-ceq 'parse-allocation'){'allocation'}elseif($kind-ceq 'constructor-growth'){'growth'}else{'cpu'}
 $tools=@{};foreach($file in 'scripts/profile-phase8-secondpass.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-growth-copy.ps1'){$tools[$file]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $file))))[0]}
 $capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=0;fixture=$Fixture;route=$Route;policy='optimized';iterations=$Iterations;mode=$mode;kind=$kind;variant=$build.variant;source_commit=$build.runtime_commit;controller_commit=$head;build_controller_commit=$build.controller_commit;binary_sha256=$build.binary_sha256;tool_sha256=$tools;started_utc=[DateTimeOffset]::UtcNow.ToString('o')}
 if($Native){foreach($entry in @(@('pdb_identity',$pdbIdentity),@('pdb_sha256',$build.pdb_sha256),@('profiler_sha256',$profilerIdentity.binary_sha256),@('sample_seconds',3),@('weights','QPC stack residence; not exclusive CPU'),@('minimum_samples',100),@('minimum_tagged_seconds',0.2),@('maximum_unresolved_fraction',0.05))){$capture[$entry[0]]=$entry[1]}}
 $capture|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output capture.json)
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$binary;$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $info.Environment.Clear();$info.Environment['SystemRoot']=$env:SystemRoot;$info.Environment['PATH']=Join-Path $env:SystemRoot System32;$info.Environment['TEMP']=$profTemp;$info.Environment['TMP']=$profTemp;$info.Environment['MDEDIT_COPY_RUN_ID']=$id
 foreach($arg in @($Fixture,$Route,'optimized',[string]$Iterations)){$info.ArgumentList.Add($arg)}
 $child=[Diagnostics.Process]::new();$child.StartInfo=$info;$prof=$null;$profStarted=$false;$cpu=[Collections.Generic.List[object]]::new();$lines=[Collections.Generic.List[string]]::new()
 $watch=[Diagnostics.Stopwatch]::StartNew();$status='failed';$failure='';$peak=0L;$creation=0L;$childPid=0;$done=$false;$doneAt=0.0;$errors=$null;$sampler=@{started=$false}
 $errorStream=[IO.File]::Open((Join-Path $output stderr.log),[IO.FileMode]::CreateNew)
 try{
  if(-not $child.Start()){throw 'Second-pass target start failed'};$childPid=$child.Id;$capture.pid=$childPid;$creation=$child.StartTime.ToUniversalTime().ToFileTimeUtc();$errors=$child.StandardError.BaseStream.CopyToAsync($errorStream)
  while($true){
   $read=$child.StandardOutput.ReadLineAsync()
   while(-not $read.Wait(50)){$child.Refresh();$peak=[Math]::Max($peak,$child.PeakWorkingSet64);if($watch.Elapsed.TotalSeconds-ge 90-or $peak-gt 1500000000-or ($done-and $watch.Elapsed.TotalSeconds-$doneAt-ge 5)){throw 'Second-pass target deadline/memory/shutdown guard'}}
   $line=$read.Result;if($null-eq $line){break};$lines.Add($line);$line|Add-Content (Join-Path $output stdout.log)
   if($line-ceq "READY,1,$id"){
    if($Native){
     $child.Refresh();$capture.module_base=[string]$child.MainModule.BaseAddress.ToInt64();$capture.module_size=$child.MainModule.ModuleMemorySize
     $pi=[Diagnostics.ProcessStartInfo]::new();$pi.FileName=$profilerIdentity.path;$pi.UseShellExecute=$false;$pi.CreateNoWindow=$true;$pi.WindowStyle='Hidden'
     $pi.Environment['TEMP']=$profTemp;$pi.Environment['TMP']=$profTemp;$pi.Environment['_NT_SYMBOL_PATH']=$producer
     foreach($a in @(('/a:'+$childPid),('/o:'+(Join-Path $output profile.sleepy)),'/t:3','/q','/mt')){$pi.ArgumentList.Add($a)}
     $prof=[Diagnostics.Process]::new();$prof.StartInfo=$pi;if(-not $prof.Start()){throw 'Second-pass sampler start failed'};$profStarted=$true
     $sampler=@{started=$true;tool_files=$profilerIdentity.files;pid=$prof.Id;creation_100ns=[string]$prof.StartTime.ToUniversalTime().ToFileTimeUtc();arguments=@($pi.ArgumentList);start_observer_tick=[Diagnostics.Stopwatch]::GetTimestamp()}
    }
    $child.Refresh();$cpu.Add([pscustomobject]@{point='READY';run_id=$id;user_100ns=$child.UserProcessorTime.Ticks;kernel_100ns=$child.PrivilegedProcessorTime.Ticks;observer_tick=[Diagnostics.Stopwatch]::GetTimestamp()})
    $child.StandardInput.WriteLine("GO,1,$id");$child.StandardInput.Flush()
   }elseif($line.StartsWith("END,1,$id,",[StringComparison]::Ordinal)){
    $child.Refresh();$cpu.Add([pscustomobject]@{point='END';run_id=$id;user_100ns=$child.UserProcessorTime.Ticks;kernel_100ns=$child.PrivilegedProcessorTime.Ticks;observer_tick=[Diagnostics.Stopwatch]::GetTimestamp()})
    if($Native){$remaining=[Math]::Max(0,[Math]::Min(30000,[int]((90-$watch.Elapsed.TotalSeconds)*1000)));if(-not $profStarted-or -not $prof.WaitForExit($remaining)-or $prof.ExitCode-ne 0){throw 'Second-pass sampler completion failed'};$sampler.exit_code=$prof.ExitCode;$sampler.exit_100ns=[string]$prof.ExitTime.ToUniversalTime().ToFileTimeUtc()}
    $child.StandardInput.WriteLine("PROOF,1,$id");$child.StandardInput.Flush()
   }elseif($line-ceq "DONE,1,$id"){$done=$true;$doneAt=$watch.Elapsed.TotalSeconds}
  }
  if(-not $done){throw 'Second-pass target incomplete'}
  if((git -C $repo rev-parse HEAD).Trim()-cne $head-or @(git -C $repo status --porcelain -uno).Count){throw 'Second-pass sources changed during capture'};$status='completed'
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
 if($status-cne 'completed'){throw "Second-pass failed attempt retained: $failure"}
 try{
  $result=Read-Phase8SecondpassWorkload $output
  if($Native){
   $zip=[IO.Compression.ZipFile]::OpenRead((Join-Path $output profile.sleepy))
   try{if((Compare-Object -CaseSensitive @($zip.Entries.FullName|Sort-Object) @('Callstacks.txt','IPCounts.txt','Stats.txt','Symbols.txt','Version 0.90 required'))){throw 'Second-pass native parts/minidump differ'};foreach($e in $zip.Entries){$reader=[IO.StreamReader]::new($e.Open());try{[IO.File]::WriteAllText((Join-Path $output $e.FullName),$reader.ReadToEnd())}finally{$reader.Dispose()}}}finally{$zip.Dispose()}
   $samples=Read-Phase8StackNative $output $capture $process $result $profilerIdentity.binary_sha256 secondpass_cpu
   $samples.rows|Export-Csv (Join-Path $output stacks.csv) -NoTypeInformation;$samples|Select-Object * -ExcludeProperty rows,result|ConvertTo-Json -Depth 5|Set-Content (Join-Path $output samples.json)
  }
  @{schema=1;valid=$true;run_id=$id}|ConvertTo-Json|Set-Content (Join-Path $output verification.json)
 }catch{@{schema=1;valid=$false;run_id=$id;error=$_.Exception.Message}|ConvertTo-Json|Set-Content (Join-Path $output verification.json);throw}
 $result|ConvertTo-Json -Depth 6|Set-Content (Join-Path $output result.json)
 "Captured second-pass $($build.variant)/$kind/$Fixture/$Route/$id"
}finally{if($lease.owned){$lease.stream.Dispose()}}
