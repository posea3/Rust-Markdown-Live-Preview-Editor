#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-metadata-cpu.ps1)
function Initialize-Phase8MetadataIo {
 if(-not('Phase8Metadata.OutputPump'-as[type])){Add-Type -Path (Join-Path $PSScriptRoot phase8-metadata-io.cs)}
}
function Move-Phase8MetadataWindow { param([string]$State,[string]$Line,[string]$RunId)
 if($State-cnotin@('before-ready','working','proof','proof-complete','done')-or $State-ceq'done'){throw 'Metadata output after DONE/invalid state'}
 if($Line.StartsWith('READY,',[StringComparison]::Ordinal)){
  if($State-cne'before-ready'-or $Line-cne"READY,1,$RunId"){throw 'Metadata READY state/run differs'};return 'working'
 }
 if($Line.StartsWith('END,',[StringComparison]::Ordinal)){
  if($State-cne'working'-or -not$Line.StartsWith("END,1,$RunId,",[StringComparison]::Ordinal)){throw 'Metadata END state/run differs'};return 'proof'
 }
 if($Line.StartsWith('PROOF,',[StringComparison]::Ordinal)){
  if($State-cne'proof'-or -not$Line.StartsWith("PROOF,1,$RunId,",[StringComparison]::Ordinal)){throw 'Metadata PROOF state/run differs'};return 'proof-complete'
 }
 if($Line.StartsWith('DONE,',[StringComparison]::Ordinal)){
  if($State-cne'proof-complete'-or $Line-cne"DONE,1,$RunId"){throw 'Metadata DONE state/run differs'};return 'done'
 }
 if($State-ceq'proof-complete'){throw 'Metadata output between PROOF and DONE'}
 $State
}
function Assert-Phase8MetadataGuard { param([double]$Elapsed,[long]$Peak,[bool]$Done,[double]$DoneAt,[double]$DeadlineSeconds=90)
 if($DeadlineSeconds-le0-or $DeadlineSeconds-gt90-or $Elapsed-ge$DeadlineSeconds-or $Peak-gt1500000000-or($Done-and $Elapsed-$DoneAt-ge5)){throw 'Metadata deadline/memory/shutdown guard'}
}
function Invoke-Phase8MetadataProcess { param([Diagnostics.ProcessStartInfo]$StartInfo,[string]$Directory,[string]$RunId,[double]$DeadlineSeconds=90,[string]$AdmissionDirectory='',[IO.FileStream]$CaptureLease)
 if($RunId-cnotmatch'\A[a-f0-9]{32}\z'-or $DeadlineSeconds-le0-or $DeadlineSeconds-gt90){throw 'Metadata process identity/deadline differs'}
 Initialize-Phase8MetadataIo
 $repo=Split-Path $PSScriptRoot -Parent
 $own=[IO.Path]::GetFullPath((Join-Path $repo target/phase-08-metadata-cpu))
 $out=[IO.Path]::GetFullPath($Directory)
 if(-not$out.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))-or -not(Test-Path -LiteralPath $out -PathType Container)-or (Get-Item -LiteralPath $out -Force).Attributes-band[IO.FileAttributes]::ReparsePoint){throw 'Metadata process output escaped owned directory'}
 foreach($name in 'stdout.log','stderr.log','cpu.csv','process.json'){if(Test-Path -LiteralPath (Join-Path $out $name)){throw 'Metadata process stream/result already exists'}}
 if([bool]$AdmissionDirectory-ne($null-ne$CaptureLease)){throw 'Metadata admission directory/lease pair differs'}
 $admissionPath='';$process=[Diagnostics.Process]::new();$process.StartInfo=$StartInfo
 $cpu=[Collections.Generic.List[object]]::new();$clock=[Diagnostics.Stopwatch]::StartNew()
 $peak=0L;$creation=0L;$childPid=0;$started=$false;$done=$false;$doneAt=0.0;$shutdownAt=-1.0;$status='failed';$failure='';$window='before-ready';$stderrTask=$null;$pump=$null;$stdoutComplete=$false;$stdoutBytes=0L;$truncated=$false
 $errorStream=[IO.File]::Open((Join-Path $out stderr.log),[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read)
 try{
  if($AdmissionDirectory){$admissionPath=New-Phase8MetadataAdmission $repo $AdmissionDirectory $RunId $CaptureLease}
  if(-not$process.Start()){throw 'Metadata target start failed'};$started=$true;$childPid=$process.Id
  if($admissionPath){Save-Phase8MetadataAdmission $repo $admissionPath ([pscustomobject]@{run_id=$RunId;pid=$childPid;process_started=$true;process_creation_100ns='0';process_exit_100ns='0';exit_available=$false}) $true $CaptureLease}
  $creation=$process.StartTime.ToUniversalTime().ToFileTimeUtc()
  if($admissionPath){Save-Phase8MetadataAdmission $repo $admissionPath ([pscustomobject]@{run_id=$RunId;pid=$childPid;process_started=$true;process_creation_100ns=[string]$creation;process_exit_100ns='0';exit_available=$false}) $true $CaptureLease}
  $stderrTask=$process.StandardError.BaseStream.CopyToAsync($errorStream)
  $pump=[Phase8Metadata.OutputPump]::new($process.StandardOutput.BaseStream,(Join-Path $out stdout.log),1048576,128)
  while($true){
   $process.Refresh();$peak=[Math]::Max($peak,$process.PeakWorkingSet64)
   Assert-Phase8MetadataGuard $clock.Elapsed.TotalSeconds $peak $done $doneAt $DeadlineSeconds
   $line=$null
   if(-not$pump.TryLine(50,[ref]$line)){if($pump.Completed){if($pump.Error){throw ('Metadata stdout pump: '+$pump.Error)};break};continue}
   $window=Move-Phase8MetadataWindow $window $line $RunId
   if($line-ceq"READY,1,$RunId"){
    $row=Get-Phase8SecondpassCpuObservation $process $RunId READY ([ref]$peak);$row|Add-Member iteration 1;$cpu.Add($row)
    $process.StandardInput.WriteLine("GO,1,$RunId");$process.StandardInput.Flush()
   }elseif($line.StartsWith("END,1,$RunId,",[StringComparison]::Ordinal)){
    $row=Get-Phase8SecondpassCpuObservation $process $RunId END ([ref]$peak);$row|Add-Member iteration 1;$cpu.Add($row)
    $process.StandardInput.WriteLine("PROOF,1,$RunId");$process.StandardInput.Flush()
   }elseif($line-ceq"DONE,1,$RunId"){$done=$true;$doneAt=$clock.Elapsed.TotalSeconds;$shutdownAt=$doneAt+5}
  }
  if(-not$done-or $window-cne'done'-or $cpu.Count-ne2){throw 'Metadata incomplete CPU window'}
  $status='completed'
 }catch{$failure=$_.Exception.Message}
 finally{
  if($shutdownAt-lt0){$shutdownAt=$clock.Elapsed.TotalSeconds+5}
  if($null-ne$pump){$pump.StopQueuing()}
  $remaining=[int][Math]::Max(1,[Math]::Min(5000,[Math]::Floor(1000*($shutdownAt-$clock.Elapsed.TotalSeconds))))
  $completion=Complete-Phase8OwnedPayloadChild $process $stderrTask $failure ($status-cne'completed') $remaining
  $failure=$completion.original_error;$cleanupError=[string]$completion.cleanup_error;$peak=[Math]::Max($peak,$completion.peak)
  if($null-ne$pump){
   try{
    $remaining=[int][Math]::Max(0,[Math]::Min(5000,[Math]::Floor(1000*($shutdownAt-$clock.Elapsed.TotalSeconds))))
    if(-not$pump.Wait($remaining)){$cleanupError+='; stdout drain deadline'}else{$stdoutComplete=$pump.RawComplete}
    if($pump.Error){$cleanupError+='; stdout: '+$pump.Error}
    $stdoutBytes=$pump.CapturedBytes;$truncated=$pump.Truncated
    if($pump.Completed){$pump.Dispose()}
   }catch{$cleanupError+='; stdout cleanup: '+$_.Exception.Message}
  }else{$cleanupError+='; stdout pump not started';if(-not(Test-Path -LiteralPath (Join-Path $out stdout.log))){[IO.File]::WriteAllBytes((Join-Path $out stdout.log),[byte[]]@())}}
  if($cleanupError-or -not$completion.exit_available-or -not$completion.stderr_complete-or -not$stdoutComplete-or $completion.exit_code-ne0){
   $status='failed';if(-not$failure){$failure=if($cleanupError){$cleanupError}else{'Metadata child exit code '+$completion.exit_code}}
  }
  try{$errorStream.Dispose()}catch{$status='failed';$cleanupError+='; stderr dispose: '+$_.Exception.Message}
  try{$process.Dispose()}catch{$status='failed';$cleanupError+='; process dispose: '+$_.Exception.Message}
  $clock.Stop()
  $cpu|Export-Csv -LiteralPath (Join-Path $out cpu.csv) -NoTypeInformation
  $record=[ordered]@{schema=1;collector_version='metadata-cpu-v1';run_id=$RunId;pid=$childPid;process_started=$started;status=$status;exit_code=$completion.exit_code;exit_available=$completion.exit_available;stderr_complete=$completion.stderr_complete;stdout_complete=$stdoutComplete;stdout_bytes=$stdoutBytes;stdout_limit_bytes=1048576;stdout_truncated=$truncated;cleanup_error=$cleanupError;done=$done;error=$failure;process_creation_100ns=[string]$creation;process_exit_100ns=[string]$(if($completion.exit_available){$completion.exit_100ns}else{0});elapsed_ms=$clock.Elapsed.TotalMilliseconds;observed_peak_working_set_bytes=$peak;timeout_seconds=$DeadlineSeconds;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;stopwatch_frequency=[Diagnostics.Stopwatch]::Frequency;logical_processors=[Environment]::ProcessorCount}
  if($admissionPath){try{Save-Phase8MetadataAdmission $repo $admissionPath $record $false $CaptureLease}catch{$record.status='failed';$record.cleanup_error+='; admission update: '+$_.Exception.Message;if(-not$record.error){$record.error=$record.cleanup_error}}}
  $record|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $out process.json)
 }
 [pscustomobject]$record
}
