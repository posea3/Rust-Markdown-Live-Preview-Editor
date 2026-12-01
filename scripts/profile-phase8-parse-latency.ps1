#Requires -Version 7.0
param(
 [Parameter(Mandatory)][string]$BinaryPath,[Parameter(Mandatory)][string]$OutputDirectory,
 [ValidateSet('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense')][string]$Fixture='mixed-1mb',
 [ValidateSet('normal','stage')][string]$Role='normal',
 [ValidateRange(1,50)][int]$Samples=20,[ValidateRange(0,10)][int]$Warmups=2,
 [ValidateRange(1,3600)][int]$TimeoutSeconds=90,[long]$MaxWorkingSetBytes=1500000000,[switch]$AllowIncomplete
)
$ErrorActionPreference='Stop'
$binary=(Resolve-Path -LiteralPath $BinaryPath).ProviderPath
if(Test-Path -LiteralPath $OutputDirectory){if(Get-ChildItem -LiteralPath $OutputDirectory -Force|Select-Object -First 1){throw 'Latency output must be fresh'}}
New-Item -ItemType Directory -Force $OutputDirectory|Out-Null;$out=(Resolve-Path -LiteralPath $OutputDirectory).ProviderPath
$claim=[IO.File]::Open((Join-Path $out '.parse-latency-run'),[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None);$claim.Dispose()
$start=@{FilePath=$binary;ArgumentList=@($Fixture,'--samples',[string]$Samples,'--warmups',[string]$Warmups);RedirectStandardOutput=(Join-Path $out 'kernel.csv');RedirectStandardError=(Join-Path $out 'kernel.log');PassThru=$true}
if($IsWindows){$start.WindowStyle='Hidden'}
$watch=[Diagnostics.Stopwatch]::StartNew();$child=$null;$status='completed';$peak=0L;$cpu='';$cpuComplete=$false
try{
 $child=Start-Process @start
 while(-not $child.HasExited){
  $child.Refresh();if($child.HasExited){break};$peak=[Math]::Max($peak,$child.PeakWorkingSet64)
  if($watch.Elapsed.TotalSeconds-ge $TimeoutSeconds){$status='timeout'}elseif($child.WorkingSet64-gt $MaxWorkingSetBytes){$status='memory_limit'}
  if($status-cne 'completed'){$child.Kill($true);break};Start-Sleep -Milliseconds 20
 }
 $child.WaitForExit();$watch.Stop();$exit=$child.ExitCode
 try{$cpu=$child.TotalProcessorTime.TotalMilliseconds.ToString('R',[Globalization.CultureInfo]::InvariantCulture);$cpuComplete=$true}catch{$cpu=''}
 if($status-ceq 'completed'-and $exit-ne 0){$status='failed'}
 [pscustomobject]@{fixture=$Fixture;role=$Role;samples=$Samples;warmups=$Warmups;status=$status;exit_code=$exit;elapsed_ms=$watch.Elapsed.TotalMilliseconds.ToString('R',[Globalization.CultureInfo]::InvariantCulture);cpu_ms=$cpu;cpu_complete=[string]$cpuComplete;observed_peak_working_set_bytes=$peak;timeout_seconds=$TimeoutSeconds;max_working_set_bytes=$MaxWorkingSetBytes;binary_sha256=(Get-FileHash -LiteralPath $binary).Hash}|Export-Csv (Join-Path $out 'process.csv') -NoTypeInformation
 if($status-ceq 'completed'){& (Join-Path $PSScriptRoot 'extract-phase8-parse-latency.ps1') -Directory $out|Out-Null}elseif(-not $AllowIncomplete){throw "Latency process $status; raw output retained"}
 Write-Output "$Fixture $Role $status"
}finally{if($null-ne $child){if(-not $child.HasExited){$child.Kill($true);$child.WaitForExit()};$child.Dispose()};$watch.Stop()}
