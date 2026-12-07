#Requires -Version 7.3
param(
 [Parameter(Mandatory)][string]$Binary,[Parameter(Mandatory)][string]$Directory,
 [ValidateSet('mixed-10kb','mixed-100kb','mixed-1mb')][string]$Fixture='mixed-10kb',
 [ValidateSet('total','stages')][string]$Role='total',
 [ValidateSet('baseline','optimized')][string]$Policy='baseline',
 [ValidateSet('cpu','allocation')][string]$Measurement='cpu',
 [ValidateRange(1,10)][int]$Samples=1,[ValidateRange(0,3)][int]$Warmups=0,[switch]$AllowDirty,[string]$BuildManifest,[ValidateSet(1,2,3,4,5)][int]$Protocol=1
)
$ErrorActionPreference='Stop'
$Fixture=$Fixture.ToLowerInvariant();$Role=$Role.ToLowerInvariant();$Policy=$Policy.ToLowerInvariant();$Measurement=$Measurement.ToLowerInvariant()
if(-not $IsWindows){throw 'Edit-cost process CPU capture requires Windows'}
$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo scripts/phase8-edit-costs.ps1)
. (Join-Path $repo scripts/phase8-native-models.ps1)
. (Join-Path $repo scripts/phase8-edit-costs-provenance.ps1)
$binaryPath=(Resolve-Path -LiteralPath $Binary).ProviderPath
if(-not(Test-Path -LiteralPath $binaryPath -PathType Leaf)){throw 'Edit-cost binary missing'}
$build=$null
if(-not $AllowDirty){
 if(-not $BuildManifest){throw 'Edit-cost formal capture needs a frozen build manifest'}
 $build=Read-Phase8EditCostBuild -Manifest $BuildManifest -Binary $binaryPath -Repository $repo -Measurement $Measurement -Protocol $Protocol
 if(@(git -C $repo status --porcelain -uno).Count-or (git -C $repo rev-parse HEAD).Trim()-cne $build.source_commit-or (Get-FileHash (Join-Path $repo Cargo.lock)).Hash-cne $build.lock_sha256-or $build.recipe_sha256-cne $build.source_sha256['scripts/build-phase8-edit-costs.ps1']){throw 'Edit-cost formal source/lock/recipe changed'}
}
$output=[IO.Path]::GetFullPath($Directory)
if(Test-Path -LiteralPath $output){throw 'Edit-cost capture requires a fresh owned directory'}
$fixtureData=Get-Phase8NativeFixture $Fixture
$runId=[guid]::NewGuid().ToString('N')
New-Item -ItemType Directory -Path $output|Out-Null
[IO.File]::WriteAllText((Join-Path $output '.edit-cost-run'),$runId,[Text.UTF8Encoding]::new($false))
$started=[DateTimeOffset]::UtcNow
$features=if($Measurement-ceq 'allocation'){'edit-cost-allocation-profiling'}else{'edit-cost-profiling'}
@{schema=1;protocol=$Protocol;run_id=$runId;formal=(-not $AllowDirty);source_commit=$(if($build){$build.source_commit}else{'unbound-development'});binary_sha256=(Get-FileHash -LiteralPath $binaryPath).Hash;measurement=$Measurement;allocation_counter=($Measurement-ceq 'allocation');role=$Role;policy=$Policy;fixture=$Fixture;samples=$Samples;warmups=$Warmups;started_utc=$started.ToString('o');features=$features}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $output capture.json)
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$binaryPath;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.StandardOutputEncoding=[Text.UTF8Encoding]::new($false,$true);$info.StandardErrorEncoding=[Text.UTF8Encoding]::new($false,$true)
foreach($key in @($info.Environment.Keys)){if($key-like 'MDEDIT_*'){$null=$info.Environment.Remove($key)}}
foreach($argument in @('--profile-edit-costs','--run-id',$runId,'--fixture',$Fixture,'--role',$Role,'--policy',$Policy,'--samples',[string]$Samples,'--warmups',[string]$Warmups)){$info.ArgumentList.Add($argument)}
$child=[Diagnostics.Process]::new();$child.StartInfo=$info
$watch=[Diagnostics.Stopwatch]::StartNew();$raw=[IO.FileStream]::new((Join-Path $output stdout.log),[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::Read)
$receive=[byte[]]::new(4096);$pendingLine=[Text.StringBuilder]::new()
$startedTick=[Diagnostics.Stopwatch]::GetTimestamp();$doneTick=0L;$exitTick=0L
$cpu=[Collections.Generic.List[object]]::new();$state=New-Phase8EditCostScopeState
$hello=$false;$done=$false;$doneAt=0.0;$peak=0L;$status='failed';$failure='';$creation=0L;$childPid=0;$exitCode=-1;$processExit=0L;$user=0L;$kernel=0L
try{
 if(-not $child.Start()){throw 'Edit-cost process failed to start'}
 $childPid=$child.Id;$creation=$child.StartTime.ToUniversalTime().ToFileTimeUtc();$errors=$child.StandardError.ReadToEndAsync()
 $lineTask=$child.StandardOutput.BaseStream.ReadAsync($receive,0,$receive.Length)
 while($true){
  $child.Refresh()
  $peak=[Math]::Max($peak,$child.PeakWorkingSet64)
  if($watch.Elapsed.TotalSeconds-ge 90){throw 'Edit-cost deadline'}
  if($peak-gt 1500000000){throw 'Edit-cost working-set guard'}
  if($done-and -not $child.HasExited-and $watch.Elapsed.TotalSeconds-$doneAt-ge 5){throw 'Edit-cost shutdown deadline (5 seconds)'}
  if(-not $lineTask.Wait(100)){continue}
  $count=$lineTask.Result
  if($count-eq 0){if($pendingLine.Length){throw 'Edit-cost unterminated final wire record'};break}
  $raw.Write($receive,0,$count)
  $receivedLines=[Collections.Generic.List[string]]::new()
  for($i=0;$i-lt $count;$i++){
   $b=$receive[$i];if($b-gt 127){throw 'Edit-cost wire encoding differs'}
   if($b-eq 10){$line=$pendingLine.ToString();$null=$pendingLine.Clear();if($line.EndsWith("`r")){$line=$line.Substring(0,$line.Length-1)};$receivedLines.Add($line)}else{$null=$pendingLine.Append([char]$b)}
  }
  foreach($line in $receivedLines){
  $parts=$line-split ','
  if(-not $hello){
   Assert-Phase8EditCostHello -Line $line -RunId $runId -ProcessId $childPid -Fixture $Fixture -Role $Role -Policy $Policy -Measurement $Measurement -Samples $Samples -Warmups $Warmups -SourceBytes $fixtureData.source_bytes -SourceDigest $fixtureData.source_digest -Protocol $Protocol
   $hello=$true
  }elseif($parts[0]-cin @('BEGIN','END')){
   if($done-or $parts.Count-ne 8-or $parts[1]-cne [string]$Protocol-or $parts[2]-cne $runId-or $parts[6]-cnotin @('control','warmup','sample')){throw 'Edit-cost boundary identity differs'}
   $seq=ConvertTo-Phase8EditCostNumber $parts[3];$parent=ConvertTo-Phase8EditCostNumber $parts[4];$sample=ConvertTo-Phase8EditCostNumber $parts[7]
   Assert-Phase8EditCostBoundary -State $state -Kind $parts[0].ToLowerInvariant() -Seq $seq -Parent $parent -Stage $parts[5] -Protocol $Protocol
   $child.Refresh()
   $cpu.Add([pscustomobject]@{point=$parts[0];run_id=$runId;seq=$seq;parent=$parent;stage=$parts[5];kind=$parts[6];sample=$sample;user_100ns=$child.UserProcessorTime.Ticks;kernel_100ns=$child.PrivilegedProcessorTime.Ticks;observer_tick=[Diagnostics.Stopwatch]::GetTimestamp();working_set_bytes=$child.WorkingSet64})
   $child.StandardInput.WriteLine(('ACK,'+$runId+','+$seq+','+$parts[0]));$child.StandardInput.Flush()
  }elseif($parts[0]-ceq 'DONE'){
   if($done-or $line-cne ('DONE,'+$Protocol+','+$runId+','+$Samples+','+$Warmups)-or $state.stack.Count-ne 0){throw 'Edit-cost completion identity/scopes differ'}
   $done=$true;$doneAt=$watch.Elapsed.TotalSeconds;$doneTick=[Diagnostics.Stopwatch]::GetTimestamp()
  }elseif($parts[0]-cnotin @('ROW','CONTROL','PROOF')-or $done){throw 'Edit-cost unexpected wire record'}
  }
  $lineTask=$child.StandardOutput.BaseStream.ReadAsync($receive,0,$receive.Length)
 }
 if(-not $child.WaitForExit(5000)){throw 'Edit-cost shutdown deadline (5 seconds)'}
 $exitTick=[Diagnostics.Stopwatch]::GetTimestamp()
 $exitCode=$child.ExitCode
 if(-not $hello-or -not $done-or $exitCode-ne 0-or $state.stack.Count-ne 0){throw 'Edit-cost incomplete or unsuccessful process'}
 $status='completed'
}catch{
 $failure=$_.Exception.Message
 if($failure-like '*working-set*'){$status='memory'}elseif($failure-like '*deadline*'){$status='timeout'}
}finally{
 if($childPid){
  if(-not $child.HasExited){$child.Kill($true);$child.WaitForExit()}
  if(-not $exitTick){$exitTick=[Diagnostics.Stopwatch]::GetTimestamp()}
  $child.Refresh();$peak=[Math]::Max($peak,$child.PeakWorkingSet64)
  $exitCode=$child.ExitCode;$processExit=$child.ExitTime.ToUniversalTime().ToFileTimeUtc();$user=$child.UserProcessorTime.Ticks;$kernel=$child.PrivilegedProcessorTime.Ticks
  [IO.File]::WriteAllText((Join-Path $output stderr.log),$errors.GetAwaiter().GetResult(),[Text.UTF8Encoding]::new($false))
 }
 $watch.Stop()
 $raw.Dispose();$cpu|Export-Csv -LiteralPath (Join-Path $output cpu.csv) -NoTypeInformation
 @{schema=1;run_id=$runId;pid=$childPid;process_creation_100ns=[string]$creation;process_exit_100ns=[string]$processExit;status=$status;exit_code=$exitCode;done=$done;error=$failure;elapsed_ms=$watch.Elapsed.TotalMilliseconds;observed_peak_working_set_bytes=$peak;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;user_100ns=[string]$user;kernel_100ns=[string]$kernel;stopwatch_frequency=[Diagnostics.Stopwatch]::Frequency;logical_processors=[Environment]::ProcessorCount;started_tick=[string]$startedTick;done_tick=[string]$doneTick;exit_tick=[string]$exitTick}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $output process.json)
 $child.Dispose()
}
if($status-cne 'completed'){throw ('Edit-cost capture failed: '+$failure)}
$records=Read-Phase8EditCostRecords -Lines ([IO.File]::ReadAllLines((Join-Path $output stdout.log))) -Cpu @(Import-Csv -LiteralPath (Join-Path $output cpu.csv)) -Capture (Get-Content (Join-Path $output capture.json) -Raw|ConvertFrom-Json -AsHashtable) -Process (Get-Content (Join-Path $output process.json) -Raw|ConvertFrom-Json -AsHashtable) -Protocol $Protocol
Write-Output "Completed edit-cost process: $runId / $($records.rows.Count) scopes (formal=$(-not $AllowDirty))"
