#Requires -Version 7.3
$ErrorActionPreference='Stop';$scripts=Split-Path $PSScriptRoot -Parent
if($null-eq ('Phase8EditorMemoryObserver'-as [type])){Add-Type -Path @((Join-Path $scripts phase8-editor-memory-fixture.cs),(Join-Path $scripts phase8-editor-memory-observer.cs))}
foreach($case in 'closed','pending','kill-error','wait-error','exit-error','pending-no-original'){
 $script:killed=0;$script:waited=0;$script:queried=0;$script:limit=0
 $kill=[Action]{$script:killed++;if($case-ceq 'kill-error'){throw 'kill failed'}}
 $wait=[Func[int,bool]]{param($milliseconds) $script:waited++;$script:limit=$milliseconds;if($case-ceq 'wait-error'){throw 'wait failed'};return $case-cnotin @('pending','pending-no-original')}
 $exitCode=[Func[int]]{$script:queried++;if($case-ceq 'exit-error'){throw 'exit unavailable'};return 0}
 $original=if($case-ceq 'pending-no-original'){''}else{'original protocol failure'}
 $r=[Phase8EditorMemoryObserver]::CompleteForcedExit($kill,$wait,$exitCode,$original)
 if($script:killed-ne 1-or ($script:waited-and $script:limit-ne 5000)){throw 'Forced termination did not use its bounded wait'}
 if($case-ceq 'closed'){
  if(-not $r.exit_available-or $r.exit_code-ne 0-or $r.cleanup_error-or $r.error-cne $original-or $script:queried-ne 1){throw 'Confirmed exit outcome differs'}
 }else{
  if($r.exit_available-or $r.exit_code-ne -1-or -not $r.cleanup_error-or ($original-and -not $r.error.StartsWith($original+'; ',[StringComparison]::Ordinal))){throw "Unknown exit/failure preservation differs:$case"}
  if($case-cin @('pending','pending-no-original')-and ($script:waited-ne 1-or $script:queried-ne 0-or $r.cleanup_error-cne 'Native forced shutdown deadline (5 seconds)')){throw 'Noncompleting wait invented an exit'}
  if($case-ceq 'kill-error'-and ($script:waited-ne 0-or $script:queried-ne 0)){throw 'Failed kill continued waiting'}
 }
}
'PASS:6 bounded forced-exit/unknown lifetime/original-error preservation cases'
