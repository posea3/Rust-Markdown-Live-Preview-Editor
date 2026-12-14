#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-metadata-run.ps1)
Initialize-Phase8MetadataIo
$root=Join-Path $repo ('target/phase-08-metadata-cpu/tests/runner-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($root)|Out-Null
$passed=0
# Reader must retain exact bytes, including CRLF and a final unterminated line.
$bytes=[Text.Encoding]::UTF8.GetBytes("first"+[char]10+"한🙂"+[char]13+[char]10+"last")
$path=Join-Path $root raw.log;$source=[IO.MemoryStream]::new($bytes,$false)
$pump=[Phase8Metadata.OutputPump]::new($source,$path,1048576,2)
$lines=@();$clock=[Diagnostics.Stopwatch]::StartNew()
while($true){$line=$null;if($pump.TryLine(20,[ref]$line)){$lines+=@($line)}elseif($pump.Completed){break};if($clock.Elapsed.TotalSeconds-ge3){throw 'Raw pump did not finish'}}
if(-not$pump.Wait(1000)-or $pump.Error-or ($lines-join'|')-cne'first|한🙂|last'){throw 'Raw pump decoded lines differ'}
$pump.Dispose();$source.Dispose()
if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($path)))-cne[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))){throw 'Raw stdout bytes changed'}
$passed++
# A full bounded queue must still drain original bytes after control parsing stops.
$bytes=[Text.Encoding]::UTF8.GetBytes((("line"+[char]10)*1000))
$source=[IO.MemoryStream]::new($bytes,$false);$path=Join-Path $root queue.log
$pump=[Phase8Metadata.OutputPump]::new($source,$path,1048576,2)
$pump.StopQueuing()
if(-not$pump.Wait(3000)-or $pump.Error){throw 'Stopped parser blocked raw drain'}
$pump.Dispose();$source.Dispose()
if((Get-Item -LiteralPath $path).Length-ne$bytes.Length){throw 'Stopped parser lost raw bytes'};$passed++
# Output bound failures are explicit; never claim an original complete stream.
$source=[IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes(('x'*100)),$false)
$pump=[Phase8Metadata.OutputPump]::new($source,(Join-Path $root bounded.log),16,2)
$pump.StopQueuing();if(-not$pump.Wait(3000)-or -not$pump.Error-or -not$pump.Truncated-or $pump.CapturedBytes-ne16){throw 'Raw output limit was not explicit'}
$pump.Dispose();$source.Dispose();$passed++
$fixture=Join-Path $root child.ps1
@'
param([string]$Mode,[string]$Run)
$ErrorActionPreference='Stop'
if($Mode-eq'early-exit'){[Console]::Error.WriteLine('early fixture error');exit 3}
[Console]::WriteLine("MODEL,1,$Run,$PID");[Console]::Out.Flush()
if($Mode-eq'bad-ready'){[Console]::WriteLine('READY,1,wrong');[Console]::Out.Flush();Start-Sleep -Seconds 10;exit 0}
[Console]::WriteLine("READY,1,$Run");[Console]::Out.Flush()
if([Console]::ReadLine()-cne"GO,1,$Run"){throw 'fixture GO differs'}
if($Mode-eq'stall'){Start-Sleep -Seconds 10;exit 0}
[Console]::WriteLine("END,1,$Run,1,1000");[Console]::Out.Flush()
if([Console]::ReadLine()-cne"PROOF,1,$Run"){throw 'fixture PROOF differs'}
[Console]::WriteLine("PROOF,1,$Run,1");[Console]::WriteLine("DONE,1,$Run");[Console]::Out.Flush()
if($Mode-eq'late-stderr'){
 Start-Sleep -Milliseconds 150
 $bytes=[Text.Encoding]::UTF8.GetBytes('late 한🙂 stderr'+[Environment]::NewLine)
 $stream=[Console]::OpenStandardError();$stream.Write($bytes,0,$bytes.Length);$stream.Flush()
}
if($Mode-eq'nonzero'){exit 7}
'@|Set-Content -LiteralPath $fixture
foreach($mode in 'valid','early-exit','bad-ready','stall','late-stderr','nonzero'){
 $dir=Join-Path $root $mode;[IO.Directory]::CreateDirectory($dir)|Out-Null
 $run=[guid]::NewGuid().ToString('N');$info=[Diagnostics.ProcessStartInfo]::new()
 $info.FileName=Join-Path $PSHOME $(if($IsWindows){'pwsh.exe'}else{'pwsh'})
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 foreach($a in @('-NoProfile','-NonInteractive','-File',$fixture,$mode,$run)){$info.ArgumentList.Add($a)}
 $p=Invoke-Phase8MetadataProcess $info $dir $run 4
 if($p.run_id-cne$run-or $p.pid-le0-or -not$p.exit_available-or -not$p.stderr_complete-or -not$p.stdout_complete-or [long]$p.process_creation_100ns-le0-or [long]$p.process_exit_100ns-le[long]$p.process_creation_100ns){throw 'Fixture process/stream lifetime differs: '+$mode}
 if($mode-cin@('valid','late-stderr')){if($p.status-cne'completed'-or $p.exit_code-ne0){throw 'Valid fixture failed: '+$mode+' '+$p.error}}
 else{if($p.status-cne'failed'-or -not$p.error){throw 'Failed fixture admitted: '+$mode}}
 if($mode-ceq'early-exit'-and $p.exit_code-ne3){throw 'Early exit code lost'}
 if($mode-ceq'nonzero'-and $p.exit_code-ne7){throw 'Late nonzero exit code lost'}
 if($mode-ceq'late-stderr'-and -not([IO.File]::ReadAllText((Join-Path $dir stderr.log)).Contains('late 한🙂 stderr'))){throw 'Late stderr was lost'}
 if($mode-ceq'stall'-and $p.elapsed_ms-ge9500){throw 'Timeout fixture exceeded bounded cleanup'}
 $passed++
}
foreach($attempt in 1..2){
 $dir=Join-Path $root ('start-failure-'+$attempt);[IO.Directory]::CreateDirectory($dir)|Out-Null
 $run=[guid]::NewGuid().ToString('N');$info=[Diagnostics.ProcessStartInfo]::new()
 $info.FileName=Join-Path $dir absent-native.exe;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
 $info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $p=Invoke-Phase8MetadataProcess $info $dir $run 4
 if($p.run_id-cne$run-or $p.process_started-or $p.pid-ne0-or $p.process_creation_100ns-cne'0'-or $p.process_exit_100ns-cne'0'-or $p.exit_available-or $p.status-cne'failed'-or -not$p.error){throw 'Failed start invented a process identity or success'}
 $passed++
}
"Metadata real runner/pump cases: $passed passed"
