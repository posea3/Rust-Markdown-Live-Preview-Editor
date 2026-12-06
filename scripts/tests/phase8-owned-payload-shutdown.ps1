#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-owned-payload.ps1)
class Phase8StalledChild {
 [bool]$HasExited=$false
 [bool]$ThrowOnKill=$false
 [int]$KillCalls=0
 [int]$WaitMaximum=0
 [int]$ExitCode=0
 [datetime]$ExitTime=[datetime]::UtcNow
 [long]$PeakWorkingSet64=4096
 [void] Kill([bool]$Tree){$this.KillCalls++;if($this.ThrowOnKill){throw 'controlled kill failure'}}
 [bool] WaitForExit([int]$Milliseconds){$this.WaitMaximum=[Math]::Max($this.WaitMaximum,$Milliseconds);[Threading.Thread]::Sleep($Milliseconds);return $this.HasExited}
 [void] Refresh(){}
}
$cases=0
foreach($scenario in 'stalled-exit','inherited-stderr','kill-error','normal-exit-wait','copy-not-started'){
 $child=[Phase8StalledChild]::new();$pending=[Threading.Tasks.TaskCompletionSource[bool]]::new()
 if($scenario-cin @('inherited-stderr','copy-not-started')){$child.HasExited=$true}
 if($scenario-ceq 'kill-error'){$child.ThrowOnKill=$true}
 $clock=[Diagnostics.Stopwatch]::StartNew()
 $task=if($scenario-ceq 'copy-not-started'){$null}else{$pending.Task}
 $r=Complete-Phase8OwnedPayloadChild -Process $child -StderrTask $task -OriginalFailure 'original timeout' -StopRequested ($scenario-cne 'normal-exit-wait') -GraceMilliseconds 40
 $clock.Stop()
 if($clock.Elapsed.TotalSeconds-gt 2-or $child.WaitMaximum-gt 40-or $r.original_error-cne 'original timeout'-or $r.stderr_complete-or -not $r.cleanup_error){throw "Shutdown was unbounded or lost failure: $scenario"}
 if($scenario-cnotin @('inherited-stderr','copy-not-started')-and ($r.exit_available-or $null-ne $r.exit_code-or $null-ne $r.exit_100ns)){throw 'Unavailable exit data was invented'}
 if($scenario-cin @('inherited-stderr','copy-not-started')-and (-not $r.exit_available-or $r.exit_code-ne 0)){throw 'Observed exit was lost'};$cases++
}
$child=[Phase8StalledChild]::new();$child.HasExited=$true
$r=Complete-Phase8OwnedPayloadChild $child ([Threading.Tasks.Task]::CompletedTask) '' $false 40
if(-not $r.exit_available-or -not $r.stderr_complete-or $r.cleanup_error-or $child.KillCalls){throw 'Completed child cleanup differs'};$cases++
# A real child and byte-stream copy exercise the same completion path as capture.
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=(Get-Command pwsh -CommandType Application|Select-Object -First 1).Source
$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardError=$true
foreach($arg in '-NoProfile','-Command',"[Console]::Error.Write('partial stderr')"){$info.ArgumentList.Add($arg)}
$child=[Diagnostics.Process]::new();$child.StartInfo=$info;$stream=[IO.MemoryStream]::new()
try{if(-not $child.Start()){throw 'Test child failed to start'};$copy=$child.StandardError.BaseStream.CopyToAsync($stream)
 $r=Complete-Phase8OwnedPayloadChild $child $copy '' $false 5000
 if(-not $r.exit_available-or -not $r.stderr_complete-or $r.exit_code-ne 0-or $r.cleanup_error-or [Text.Encoding]::UTF8.GetString($stream.ToArray())-cne 'partial stderr'){throw 'Real stderr stream completion differs'};$cases++
}finally{if(-not $child.HasExited){$child.Kill($true);$null=$child.WaitForExit(1000)};$child.Dispose();$stream.Dispose()}
"PASS: $cases bounded exit/drain/original-failure/real-stream cases"
