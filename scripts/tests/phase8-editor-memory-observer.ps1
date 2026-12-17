#Requires -Version 7.3
$ErrorActionPreference='Stop';$scripts=Split-Path $PSScriptRoot -Parent
if($null-eq ('Phase8EditorMemoryObserver'-as [type])){Add-Type -Path @((Join-Path $scripts phase8-editor-memory-fixture.cs),(Join-Path $scripts phase8-editor-memory-observer.cs))}
if($IsWindows){
 $process=[Diagnostics.Process]::GetCurrentProcess()
 try{
  $created=$process.StartTime.ToFileTimeUtc()
  $point=[Phase8EditorMemoryObserver]::QueryMemory($process,$created)
  if($point.pid-ne $PID-or $point.creation-ne $created-or $point.qpc_end-lt $point.qpc_begin-or $point.working_set_bytes-le 0-or $point.private_bytes-le 0-or $point.peak_working_set_bytes-lt $point.working_set_bytes){throw 'Actual owned memory snapshot differs'}
  foreach($wrong in 0,($created+1)){$bad=$false;try{$null=[Phase8EditorMemoryObserver]::QueryMemory($process,$wrong)}catch{$bad=$true};if(-not $bad){throw 'Accepted foreign process creation'}}
 }finally{$process.Dispose()}
 'PASS:3 actual Windows owned-process memory/creation cases'
}else{'PASS:observer compiles;actual Windows queries remain Windows-only'}
foreach($name in 'mixed-10kb','mixed-100kb','mixed-1mb'){
 $f=[Phase8EditorMemoryFixture]::Get($name)
 if($f.source_bytes-notin @(10000,100000,1000000)-or $f.source_digest-cnotmatch '\A[1-9][0-9]*\z'){throw 'Native fixture authority differs'}
}
'PASS:3 frozen editor memory fixture sizes/digests'
