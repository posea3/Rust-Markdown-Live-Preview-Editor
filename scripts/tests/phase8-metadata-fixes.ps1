#Requires -Version 7.3
param([ValidateSet('stdout','build','deadline','admission','all')][string]$Case='all',[string]$LiveBuildDirectory='')
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-metadata-run.ps1)
Initialize-Phase8MetadataIo
$root=Join-Path $repo ('target/phase-08-metadata-cpu/tests/fixes-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($root)|Out-Null;$passed=0
if($Case-cin@('stdout','all')){
 Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
public sealed class MetadataDelayedBytes : MemoryStream {
    private int reads;
    public MetadataDelayedBytes(byte[] bytes) : base(bytes, false) { }
    public override async ValueTask<int> ReadAsync(Memory<byte> bytes, CancellationToken token = default(CancellationToken)) {
        if (++reads > 1) await Task.Delay(150, token).ConfigureAwait(false);
        return await base.ReadAsync(bytes.Slice(0, Math.Min(bytes.Length, 4096)), token).ConfigureAwait(false);
    }
    public override async Task<int> ReadAsync(byte[] bytes, int offset, int length, CancellationToken token) {
        if (++reads > 1) await Task.Delay(150, token).ConfigureAwait(false);
        return base.Read(bytes, offset, Math.Min(length, 4096));
    }
}
'@
 $bytes=[byte[]]::new(8192);[Array]::Fill[byte]($bytes,65);$bytes[0]=255
 $stream=[MetadataDelayedBytes]::new($bytes);$path=Join-Path $root invalid-utf8.log
 $drainClock=[Diagnostics.Stopwatch]::StartNew();$pump=[Phase8Metadata.OutputPump]::new($stream,$path,1048576,2)
 if(-not$pump.Wait(4000)){throw 'Malformed stdout fixture did not finish'}
 $errorText=$pump.Error;$valid=$pump.Drained;$rawComplete=$pump.RawComplete;$pump.Dispose();$stream.Dispose()
 $actual=[IO.File]::ReadAllBytes($path)
 if($actual.Length-ne$bytes.Length){throw "Malformed stdout lost delayed raw bytes:$($actual.Length)/$($bytes.Length)"}
 if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($actual))-cne[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))){throw 'Malformed stdout original bytes changed'}
 if($valid-or -not$rawComplete-or $errorText-cnotmatch'DecoderFallbackException'){throw 'Malformed stdout lost invalid status/original decoder error/raw EOF'}
 if($drainClock.ElapsedMilliseconds-lt150){throw 'Delayed raw-tail fixture did not delay its reads'}
 $passed++
}
if($Case-cin@('build','all')){
 . (Join-Path $repo scripts/phase8-metadata-evidence.ps1)
 $archive=Join-Path $repo docs/performance/2026-12-14-metadata-cpu
 $policy=Get-Content -LiteralPath (Join-Path $repo scripts/phase8-metadata-inventory.json) -Raw|ConvertFrom-Json -AsHashtable
 $sources=@{};$gitBytes=@{};$records=@{}
 foreach($id in 'comparison/baseline/cpu','comparison/candidate/cpu','diagnosis/baseline/cpu','comparison/candidate/metadata-cpu'){
  $e=@($policy.builds|Where-Object id -CEQ $id)[0]
  $b=Get-Content -LiteralPath (Join-Path $archive $e.manifest) -Raw|ConvertFrom-Json -AsHashtable
  Assert-Phase8MetadataBuildCertificate $b $e ([IO.File]::ReadAllLines((Join-Path $archive $e.artifact))) $repo $policy $sources $gitBytes
  $records[$id]=$b
 }
 $schedule=@(Get-Phase8MetadataSchedule cpu)
 $entries=@([pscustomobject]@{variant='baseline';kind='cpu';build=$records['comparison/baseline/cpu']},[pscustomobject]@{variant='candidate';kind='cpu';build=$records['comparison/candidate/cpu']})
 foreach($fault in 'valid','swapped-triplet','different-kind-triplet','independent-build','source-path','cache-path','missing','duplicate'){
  $copy=@($entries|ConvertTo-Json -Depth 20|ConvertFrom-Json -AsHashtable)
  switch($fault){
   'swapped-triplet'{$copy[0].build=$records['comparison/candidate/cpu']}
   'different-kind-triplet'{$copy[0].build=$records['comparison/candidate/metadata-cpu']}
   'independent-build'{$copy[0].build=$records['diagnosis/baseline/cpu']}
   'source-path'{$a=@($copy[1].build.cargo_arguments);$at=[Array]::IndexOf($a,'--manifest-path');$a[$at+1]='C:\independent-source\Cargo.toml';$copy[1].build.cargo_arguments=$a}
   'cache-path'{$a=@($copy[1].build.cargo_arguments);$at=[Array]::IndexOf($a,'--target-dir');$a[$at+1]='C:\independent-cache';$copy[1].build.cargo_arguments=$a}
   missing{$copy=@($copy[0])}
   duplicate{$copy=@($copy[0],$copy[0])}
  }
  $sentinel=Join-Path $root ($fault+'.launched');$errorText=''
  try{Assert-Phase8MetadataCaptureSet $copy $schedule $policy.runtimes.baseline $policy.runtimes.candidate;[IO.File]::WriteAllText($sentinel,'launch sentinel')}catch{$errorText=$_.Exception.Message}
  if($fault-ceq'valid'){if(-not(Test-Path -LiteralPath $sentinel)){throw ('Valid original pair rejected:'+ $errorText)}}
  elseif((Test-Path -LiteralPath $sentinel)-or -not$errorText){throw ('Invalid live build set reached launch sentinel:'+ $fault)}
  $passed++
 }
 if($LiveBuildDirectory){
  $lease=Enter-Phase8GrowthCopyCapture $repo
  try{
   $live=Get-Phase8MetadataCaptureBuilds $repo $LiveBuildDirectory $schedule $policy.runtimes.baseline $policy.runtimes.candidate $lease
   if($live.Count-ne2){throw 'Real live binary triplets did not validate'};$passed++
   foreach($fault in 'swapped-live-triplet','independent-live-build'){
    $folder=Join-Path $root $fault
    foreach($variant in 'baseline','candidate'){
     $to=Join-Path $folder $variant;[IO.Directory]::CreateDirectory($to)|Out-Null
     $from=if($variant-ceq'candidate'-or$fault-ceq'swapped-live-triplet'){Join-Path $LiveBuildDirectory candidate}else{Join-Path (Split-Path ([IO.Path]::GetFullPath($LiveBuildDirectory)) -Parent) diagnosis/baseline}
     foreach($suffix in '-build.json','-cargo.jsonl','-build.log','.exe'){Copy-Item -LiteralPath (Join-Path $from ('cpu'+$suffix)) -Destination (Join-Path $to ('cpu'+$suffix))}
    }
    $sentinel=Join-Path $root ($fault+'.launched');$caught=$false
    try{$null=Get-Phase8MetadataCaptureBuilds $repo $folder $schedule $policy.runtimes.baseline $policy.runtimes.candidate $lease;[IO.File]::WriteAllText($sentinel,'launch')}catch{$caught=$true}
    if(-not$caught-or(Test-Path -LiteralPath $sentinel)){throw 'Invalid actual triplet set reached launch sentinel'};$passed++
   }
  }finally{$lease.Dispose()}
 }
}
if($Case-cin@('deadline','all')){
 $fixture=Join-Path $root held-output.ps1;$holderPath=Join-Path $root holder.json;$donePath=Join-Path $root done.tick
 @'
param([string]$Run,[string]$HolderPath,[string]$DonePath)
$ErrorActionPreference='Stop'
[Console]::WriteLine("READY,1,$Run");[Console]::Out.Flush()
if([Console]::ReadLine()-cne"GO,1,$Run"){throw 'GO differs'}
[Console]::WriteLine("END,1,$Run,1,1000");[Console]::Out.Flush()
if([Console]::ReadLine()-cne"PROOF,1,$Run"){throw 'PROOF ACK differs'}
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=Join-Path $PSHOME $(if($IsWindows){'pwsh.exe'}else{'pwsh'})
$info.UseShellExecute=$false;$info.CreateNoWindow=$true
foreach($a in @('-NoProfile','-NonInteractive','-Command','Start-Sleep -Seconds 12')){$info.ArgumentList.Add($a)}
$holder=[Diagnostics.Process]::Start($info)
@{pid=$holder.Id;creation=$holder.StartTime.ToUniversalTime().ToFileTimeUtc()}|ConvertTo-Json|Set-Content -LiteralPath $HolderPath
[IO.File]::WriteAllText($DonePath,[string][Diagnostics.Stopwatch]::GetTimestamp())
[Console]::WriteLine("PROOF,1,$Run,1");[Console]::WriteLine("DONE,1,$Run");[Console]::Out.Flush()
'@|Set-Content -LiteralPath $fixture
 $dir=Join-Path $root held-output;[IO.Directory]::CreateDirectory($dir)|Out-Null
 $run=[guid]::NewGuid().ToString('N');$info=[Diagnostics.ProcessStartInfo]::new()
 $info.FileName=Join-Path $PSHOME $(if($IsWindows){'pwsh.exe'}else{'pwsh'})
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 foreach($a in @('-NoProfile','-NonInteractive','-File',$fixture,$run,$holderPath,$donePath)){$info.ArgumentList.Add($a)}
 try{
  $record=Invoke-Phase8MetadataProcess $info $dir $run 20
  $afterDone=1000D*([Diagnostics.Stopwatch]::GetTimestamp()-[long][IO.File]::ReadAllText($donePath))/[Diagnostics.Stopwatch]::Frequency
  if($afterDone-ge6500){throw "DONE-to-cleanup exceeded one5s budget:$afterDone ms"}
  if(-not$record.done-or $record.status-cne'failed'-or ($record.stdout_complete-and$record.stderr_complete)){throw 'Held inherited pipe did not exercise incomplete bounded cleanup'}
  "Held-output post-DONE cleanup:$afterDone ms (single5000ms budget;6500ms test allowance)"
  $passed++
 }finally{
  if(Test-Path -LiteralPath $holderPath){
   $held=Get-Content -LiteralPath $holderPath -Raw|ConvertFrom-Json -AsHashtable;$child=$null
   try{$child=[Diagnostics.Process]::GetProcessById([int]$held.pid);if($child.StartTime.ToUniversalTime().ToFileTimeUtc()-eq[long]$held.creation){$child.Kill($true);if(-not$child.WaitForExit(3000)){throw 'Owned held-stream fixture did not exit'}}}catch [ArgumentException]{}finally{if($null-ne$child){$child.Dispose()}}
  }
 }
}
if($Case-cin@('admission','all')){
 foreach($model in @(@(100L,100L,$false,$true,''),@(100L,100L,$true,$true,'observed-exit'),@(100L,101L,$false,$true,'pid-reused'),@(100L,101L,$false,$false,''),@(100L,101L,$true,$false,''),@(100L,100L,$true,$false,''))){
  $actual=Get-Phase8MetadataAdmissionObservation $model[0] $model[1] $model[2] $model[3]
  if([string]$actual-cne[string]$model[4]){throw 'Present-PID platform observation admitted an uncertain identity'};$passed++
 }
 $guard=Join-Path $root admission;$lease=$null;$child=$null;$recordPath='';$run=[guid]::NewGuid().ToString('N')
 try{
  $lease=Enter-Phase8GrowthCopyCapture $repo
  $recordPath=New-Phase8MetadataAdmission $repo $guard $run $lease
  $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=Join-Path $PSHOME $(if($IsWindows){'pwsh.exe'}else{'pwsh'})
  $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
  foreach($a in @('-NoProfile','-NonInteractive','-Command','Start-Sleep -Seconds 30')){$info.ArgumentList.Add($a)}
  $child=[Diagnostics.Process]::Start($info);$creation=$child.StartTime.ToUniversalTime().ToFileTimeUtc()
  $lost=[pscustomobject]@{run_id=$run;pid=$child.Id;process_started=$true;process_creation_100ns=[string]$creation;process_exit_100ns='0';exit_available=$false}
  Save-Phase8MetadataAdmission $repo $recordPath $lost $false $lease
  $original=(Get-FileHash -LiteralPath $recordPath).Hash
  $lease.Dispose();$lease=$null
  # A new invocation must use disk identity, not process-local memory or lease life.
  $probe=Join-Path $root probe.ps1;$sentinel=Join-Path $root fresh-suffix.launched
  @'
param([string]$Repo,[string]$Guard,[string]$Sentinel)
$ErrorActionPreference='Stop';. (Join-Path $Repo scripts/phase8-metadata-cpu.ps1)
$lease=Enter-Phase8GrowthCopyCapture $Repo
try{Assert-Phase8MetadataAdmission $Repo $Guard $lease;[IO.File]::WriteAllText($Sentinel,'admitted')}catch{[Console]::Error.WriteLine($_.Exception.Message);exit 37}finally{$lease.Dispose()}
'@|Set-Content -LiteralPath $probe
  $shell=Join-Path $PSHOME $(if($IsWindows){'pwsh.exe'}else{'pwsh'})
  & $shell -NoProfile -File $probe $repo $guard $sentinel 2>(Join-Path $root blocked.log)
  if($LASTEXITCODE-ne37-or(Test-Path -LiteralPath $sentinel)){
   $probeCode=$LASTEXITCODE;$proofDetail=if(Test-Path -LiteralPath ($recordPath+'.resolved.json')){[IO.File]::ReadAllText($recordPath+'.resolved.json')}else{'no resolution'}
   throw ('Fresh invocation overlapped unresolved launched identity;exit='+$probeCode+';sentinel='+(Test-Path -LiteralPath $sentinel)+';stored='+[IO.File]::ReadAllText($recordPath)+';resolution='+$proofDetail+';probe='+[IO.File]::ReadAllText((Join-Path $root blocked.log)))
  };$passed++
  $child.Kill($true);if(-not$child.WaitForExit(3000)){throw 'Owned admission fixture did not exit'};$child.Dispose();$child=$null
  & $shell -NoProfile -File $probe $repo $guard $sentinel 2>(Join-Path $root resolved.log)
  if($LASTEXITCODE-or -not(Test-Path -LiteralPath $sentinel)){throw 'Absent prior PID did not resolve fresh admission'}
  if((Get-FileHash -LiteralPath $recordPath).Hash-cne$original-or -not(Test-Path -LiteralPath ($recordPath+'.resolved.json'))){throw 'Resolution rewrote original unavailable exit proof'};$passed++
  $lease=Enter-Phase8GrowthCopyCapture $repo
  $proofPath=$recordPath+'.resolved.json';$proofBytes=[IO.File]::ReadAllBytes($proofPath)
  foreach($fault in 'stale-resolution','same-birth-reuse'){
   $proof=[Text.Encoding]::UTF8.GetString($proofBytes)|ConvertFrom-Json -AsHashtable
   if($fault-ceq'stale-resolution'){$proof.record_sha256='0'*64}else{$proof.observation='pid-reused';$proof.observed_creation_100ns=[string]$creation}
   $proof|ConvertTo-Json|Set-Content -LiteralPath $proofPath
   $bad=$false;try{Assert-Phase8MetadataAdmission $repo $guard $lease}catch{$bad=$true}
   [IO.File]::WriteAllBytes($proofPath,$proofBytes)
   if(-not$bad){throw ('Invalid resolution admitted fresh suffix:'+ $fault)};$passed++
  }
  foreach($attempt in 1..2){
   $id=[guid]::NewGuid().ToString('N');$dir=Join-Path $root ('failed-start-'+$attempt);[IO.Directory]::CreateDirectory($dir)|Out-Null
   $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=Join-Path $dir absent-native.exe;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
   $info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
   $p=Invoke-Phase8MetadataProcess $info $dir $id 4 $guard $lease
   if($p.process_started-or$p.pid-ne0-or$p.process_creation_100ns-cne'0'-or$p.process_exit_100ns-cne'0'-or$p.exit_available){throw 'Guarded failed start invented a lifetime'}
   Assert-Phase8MetadataAdmission $repo $guard $lease;$passed++
  }
  $fixture=Join-Path $root guarded-valid.ps1
  @'
param([string]$Run)
[Console]::WriteLine("READY,1,$Run");[Console]::Out.Flush();$null=[Console]::ReadLine()
[Console]::WriteLine("END,1,$Run,1,1000");[Console]::Out.Flush();$null=[Console]::ReadLine()
[Console]::WriteLine("PROOF,1,$Run,1");[Console]::WriteLine("DONE,1,$Run");[Console]::Out.Flush()
'@|Set-Content -LiteralPath $fixture
  $id=[guid]::NewGuid().ToString('N');$dir=Join-Path $root guarded-valid;[IO.Directory]::CreateDirectory($dir)|Out-Null
  $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$shell;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
  $info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
  foreach($arg in @('-NoProfile','-NonInteractive','-File',$fixture,$id)){$info.ArgumentList.Add($arg)}
  $p=Invoke-Phase8MetadataProcess $info $dir $id 4 $guard $lease;$saved=Read-Phase8MetadataAdmission (Join-Path $guard ($id+'.json'))
  if($p.status-cne'completed'-or -not$saved.process_started-or -not$saved.exit_available-or$saved.pending-or$saved.pid-ne$p.pid-or$saved.process_creation_100ns-cne$p.process_creation_100ns-or$saved.process_exit_100ns-cne$p.process_exit_100ns){throw 'Guarded success did not persist its exact closed lifetime'}
  Assert-Phase8MetadataAdmission $repo $guard $lease;$passed++
  $id=[guid]::NewGuid().ToString('N');$path=New-Phase8MetadataAdmission $repo $guard $id $lease
  $bad=$false;try{Assert-Phase8MetadataAdmission $repo $guard $lease}catch{$bad=$true};if(-not$bad){throw 'Unknown pre-start reservation admitted retry'};$passed++
 }finally{
  if($null-ne$child){if(-not$child.HasExited){$child.Kill($true)};$null=$child.WaitForExit(3000);$child.Dispose()}
  if($null-ne$lease){$lease.Dispose()}
 }
}
"Metadata review fixes ($Case): $passed passed"
