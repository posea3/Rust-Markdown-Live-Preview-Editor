#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-secondpass.ps1)
# The formal collector requires Windows64. macOS ProcessInfo does not populate
# peak working set; its zero cannot validate this Windows provenance regression.
if(-not $IsWindows-or [IntPtr]::Size-ne 8){
 'SKIP: live peak-memory provenance regression requires Windows64; portable protocol/artifact/recovery models still run.'
 return
}
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=(Get-Process -Id $PID).Path;$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true
foreach($a in @('-NoProfile','-NonInteractive','-Command',"[Console]::WriteLine('READY'); [Console]::Out.Flush(); [Console]::ReadLine() | Out-Null")){$info.ArgumentList.Add($a)}
$child=[Diagnostics.Process]::new();$child.StartInfo=$info
try{
 if(-not $child.Start()){throw 'Observation test child failed to start'}
 $ready=$child.StandardOutput.ReadLineAsync();if(-not $ready.Wait(30000)-or $ready.Result-cne 'READY'){throw 'Observation test child not READY'}
 $peak=0L;$r=Get-Phase8SecondpassCpuObservation $child ('a'*32) READY ([ref]$peak)
 if($peak-le 0-or $r.point-cne 'READY'-or $r.run_id-cne ('a'*32)-or $r.user_100ns-lt 0-or $r.kernel_100ns-lt 0-or $r.observer_tick-le 0){throw 'READY observation lost live memory/CPU identity'}
 $child.StandardInput.WriteLine('GO');$child.StandardInput.Flush();if(-not $child.WaitForExit(5000)){throw 'Observation test child did not exit'}
 if($peak-le 0){throw 'Live peak lost after short process exit'}
 'PASS: live READY observation preserves peak memory before short target exit'
}finally{if(-not $child.HasExited){$child.Kill($true);$null=$child.WaitForExit(5000)};$child.Dispose()}
