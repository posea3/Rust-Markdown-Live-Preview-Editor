#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-noalloc-evidence.ps1)
function Row($Sequence,$Cohort,$Status,$Run,$When,$Start,$End,$Target) {
 [pscustomobject]@{group='diagnosis-requests';cohort=$Cohort;sequence=$Sequence;status=$Status;included=($Status-ceq 'completed');started_utc=$When;run_id=$Run;pid=$Target;start=$Start;end=$End}
}
$t=[DateTimeOffset]::Parse('2026-12-13T00:00:00.0000000+00:00');$ft=$t.UtcDateTime.ToFileTimeUtc()
$rows=@((Row 1 a rejected ('a'*32) ($t.ToString('o')) 0 0 0),(Row 1 b rejected ('b'*32) ($t.AddSeconds(1).ToString('o')) 0 0 0),(Row 1 c completed ('c'*32) ($t.AddSeconds(2).ToString('o')) ($ft+20000001) ($ft+20001000) 42))
Assert-Phase8NoallocHistory $rows;$cases=1
foreach($fault in 'blank-run','duplicate-run','started-rejection','gap','unfinished','overlap','time','status-type','resumed-cohort'){
 $r=@($rows|ForEach-Object {$_.PSObject.Copy()})
 switch($fault){'blank-run'{$r[0].run_id=''}'duplicate-run'{$r[1].run_id=$r[0].run_id}'started-rejection'{$r[0].pid=1; $r[0].start=1;$r[0].end=2}gap{$r[2].sequence=2}unfinished{$r[2].end=0}overlap{$r[2].start=$ft+1}time{$r[2].started_utc=$r[1].started_utc}'status-type'{$r[2].included='true'}'resumed-cohort'{$r+=@(Row 2 a completed ('d'*32) ($t.AddSeconds(3).ToString('o')) ($ft+30000001) ($ft+30001000) 43)}}
 $bad=$false;try{Assert-Phase8NoallocHistory $r}catch{$bad=$true};if(-not $bad){throw "Accepted history $fault"};$cases++
}
"PASS:$cases all-attempt chronology/sequence/0-0 identities"
