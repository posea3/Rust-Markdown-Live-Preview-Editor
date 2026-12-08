#Requires -Version 7.3
$ErrorActionPreference='Stop';$root=Join-Path (Get-Location).ProviderPath target/phase-08-stack-cpu-costs
& rustc --edition 2024 -C opt-level=3 -C debuginfo=1 (Join-Path $root probe.rs) -o (Join-Path $root probe.exe)
if($LASTEXITCODE){throw 'Probe compile failed'}
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=Join-Path $root probe.exe;$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.Environment.Clear();$info.Environment['SystemRoot']=$env:SystemRoot;$info.Environment['PATH']=Join-Path $env:SystemRoot System32
$child=[Diagnostics.Process]::new();$child.StartInfo=$info
$profiler=$null
try{
 if(-not $child.Start()){throw 'Probe start failed'};$line=$child.StandardOutput.ReadLine();$line|Set-Content (Join-Path $root probe-start.log)
 $profInfo=[Diagnostics.ProcessStartInfo]::new();$profInfo.FileName=Join-Path $root tools/sleepy/app/sleepy.exe;$profInfo.UseShellExecute=$false;$profInfo.CreateNoWindow=$true;$profInfo.WindowStyle='Hidden'
 foreach($arg in @(('/a:'+$child.Id),('/o:'+(Join-Path $root probe.sleepy)),'/t:3','/q','/mt')){$profInfo.ArgumentList.Add($arg)}
 $profiler=[Diagnostics.Process]::new();$profiler.StartInfo=$profInfo
 if(-not $profiler.Start()){throw 'Profiler start failed'}
 if(-not $profiler.WaitForExit(55000)){$profiler.Kill($true);throw 'Profiler feasibility deadline'}
 if(-not $child.WaitForExit(15000)){$child.Kill($true);throw 'Probe deadline'}
 [pscustomobject]@{probe_pid=$child.Id;probe_exit=$child.ExitCode;profiler_exit=$profiler.ExitCode;profile_exists=(Test-Path (Join-Path $root probe.sleepy))}|ConvertTo-Json|Set-Content (Join-Path $root probe-outcome.json)
 Get-Content (Join-Path $root probe-outcome.json)
 if(Test-Path (Join-Path $root probe.sleepy)){
  $zip=[IO.Compression.ZipFile]::OpenRead((Join-Path $root probe.sleepy))
  try{foreach($entry in $zip.Entries){[pscustomobject]@{name=$entry.FullName;length=$entry.Length};if($entry.Name-cin @('Stats.txt','Symbols.txt')){$reader=[IO.StreamReader]::new($entry.Open());try{$text=$reader.ReadToEnd();[IO.File]::WriteAllText((Join-Path $root ('probe-'+$entry.Name)),$text)}finally{$reader.Dispose()}}}}finally{$zip.Dispose()}
 }
}finally{if($profiler){if(-not $profiler.HasExited){$profiler.Kill($true);$null=$profiler.WaitForExit(1000)};$profiler.Dispose()};if(-not $child.HasExited){$child.Kill($true);$null=$child.WaitForExit(1000)};$child.Dispose()}
