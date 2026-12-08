#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-cpu.ps1)
class Phase8StackTestChild {
 [bool]$HasExited=$false
 [int]$KillCalls=0
 [int]$WaitMaximum=0
 [int]$ExitCode=0
 [datetime]$ExitTime=[datetime]::UtcNow
 [long]$PeakWorkingSet64=4096
 [void] Kill([bool]$Tree){$this.KillCalls++;$this.HasExited=$true}
 [bool] WaitForExit([int]$Milliseconds){$this.WaitMaximum=[Math]::Max($this.WaitMaximum,$Milliseconds);return $this.HasExited}
 [void] Refresh(){}
}
$cases=0
foreach($scenario in 'unstarted','status-error','kill-race','dispose-error'){
 $child=[Phase8StackTestChild]::new();$started=$scenario-cne 'unstarted'
 $prof=if($started){[pscustomobject]@{HasExited=$false;ExitCode=0;ExitTime=[datetime]::UtcNow}}else{[Diagnostics.Process]::new()}
 if($started){$prof|Add-Member ScriptMethod Kill {$this.HasExited=$true;if($this.race){throw 'controlled exit race'}};$prof|Add-Member ScriptMethod WaitForExit {param($ms);$this.HasExited};$prof|Add-Member ScriptMethod Dispose {if($this.badDispose){throw 'controlled dispose error'}}}
 if($scenario-ceq 'status-error'){$prof.PSObject.Properties.Remove('HasExited');$prof|Add-Member ScriptProperty HasExited {throw 'controlled status error'}}
 if($scenario-ceq 'kill-race'){$prof|Add-Member race $true};if($scenario-ceq 'dispose-error'){$prof|Add-Member badDispose $true}
 $r=Complete-Phase8StackProcesses $prof $started $child ([Threading.Tasks.Task]::CompletedTask) 'original sampler failure' $true 40
 if($child.KillCalls-ne 1-or -not $r.child.exit_available-or -not $r.child.stderr_complete-or $r.child.original_error-cne 'original sampler failure'-or $child.WaitMaximum-gt 40){throw "Sampler prevented bounded target cleanup: $scenario"}
 if($scenario-cne 'unstarted'-and -not $r.sampler.cleanup_error){throw 'Sampler cleanup error erased'};$cases++
}
"PASS: $cases unstarted/racing/throwing sampler and target-cleanup cases"
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=(Get-Command pwsh -CommandType Application|Select-Object -First 1).Source;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
foreach($a in '-NoProfile','-Command',"[Console]::Out.WriteLine('READY'); [Console]::In.ReadLine() | Out-Null"){$info.ArgumentList.Add($a)}
$child=[Diagnostics.Process]::new();$child.StartInfo=$info;$stream=[IO.MemoryStream]::new();$started=$false
try{
 $started=$child.Start();if(-not $started){throw 'Lifecycle test child did not start'};$copy=$child.StandardError.BaseStream.CopyToAsync($stream)
 $read=$child.StandardOutput.ReadLineAsync();if(-not $read.Wait(5000)-or $read.Result-cne 'READY'){throw 'Lifecycle test READY missing'}
 $r=Complete-Phase8StackProcesses ([Diagnostics.Process]::new()) $false $child $copy 'sampler launch failed' $true 5000
 if(-not $child.HasExited-or -not $r.child.exit_available-or -not $r.child.stderr_complete-or $r.child.original_error-cne 'sampler launch failed'){throw 'Real target survived sampler launch failure'}
 'PASS: 1 real READY-blocked target terminated after sampler launch failure'
}finally{if($started-and -not $child.HasExited){$child.Kill($true);$null=$child.WaitForExit(1000)};$child.Dispose();$stream.Dispose()}
