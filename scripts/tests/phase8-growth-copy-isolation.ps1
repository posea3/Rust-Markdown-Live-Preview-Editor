#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-growth-copy.ps1)
$lease=Enter-Phase8GrowthCopyCapture $repo;$cases=0;$problems=@();$own=Join-Path $repo target/phase-08-growth-copy-hotpath
$shell=Join-Path $PSHOME $(if($IsWindows){'pwsh.exe'}else{'pwsh'})
try{
 foreach($entry in @(@('build-phase8-growth-copy.ps1','-Directory',(Join-Path $own ('blocked-build-'+[guid]::NewGuid().ToString('N')))),@('profile-phase8-growth-copy.ps1','-Binary','missing.exe','-BuildManifest','missing.json','-Directory',(Join-Path $own blocked-worker)),@('profile-phase8-growth-native.ps1','-BuildManifest','missing.json','-Profiler','missing.exe','-Directory',(Join-Path $own blocked-native)))){
  $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$shell;$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
  foreach($arg in @('-NoProfile','-File',(Join-Path $repo ('scripts/'+$entry[0])))+@($entry[1..($entry.Count-1)])){$info.ArgumentList.Add($arg)}
  $child=[Diagnostics.Process]::new();$child.StartInfo=$info;$started=$false
  try{
   if(-not $child.Start()){throw 'Isolation child did not start'};$started=$true;$stdout=$child.StandardOutput.ReadToEndAsync();$stderr=$child.StandardError.ReadToEndAsync()
   if(-not $child.WaitForExit(30000)){throw 'Isolation child deadline'};$result=$stdout.GetAwaiter().GetResult()+$stderr.GetAwaiter().GetResult()
   if($child.ExitCode-eq 0-or -not $result.Contains('Another growth/copy capture holds the exclusive lease')){$problems+=@($entry[0]+': did not reject held capture lease')};$cases++
  }finally{try{if($started-and -not $child.HasExited){$child.Kill($true);$null=$child.WaitForExit(5000)}}finally{$child.Dispose()}}
 }
 if($problems.Count){throw ($problems-join '; ')}
 $borrow=Use-Phase8GrowthCopyCapture $repo $lease;if($borrow.owned-or -not [object]::ReferenceEquals($borrow.stream,$lease)){throw 'Wrapper lease ownership changed'};$cases++
 $path=Assert-Phase8GrowthCopyOutput $repo (Join-Path $own ('wrong-lease-'+[guid]::NewGuid().ToString('N')));$wrong=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
 try{$failed=$false;try{Use-Phase8GrowthCopyCapture $repo $wrong|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Foreign lease accepted'};$cases++}finally{$wrong.Dispose()}
}finally{$lease.Dispose()}
$failed=$false;try{Use-Phase8GrowthCopyCapture $repo $lease|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Disposed lease accepted'};$cases++
$again=Enter-Phase8GrowthCopyCapture $repo;$again.Dispose();$cases++
"PASS: $cases independent compiler/worker isolation and borrowed lease cases"
