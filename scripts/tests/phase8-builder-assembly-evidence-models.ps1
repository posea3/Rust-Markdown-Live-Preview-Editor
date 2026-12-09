#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-builder-assembly-evidence.ps1)
function Cohort([string]$Group,[int]$First,[int]$Last,[bool]$Failed){
 $s=@(Get-Phase8BuilderAssemblySchedule $Group);$cat=@();$attempts=@()
 foreach($i in $First..$Last){$x=$s[$i-1];$status=if($Failed-and $i-eq $Last){'failed'}else{'completed'};$errorText=if($status-ceq 'failed'){'start failure'}else{''}
  $cat+=@([pscustomobject]@{sequence=$i;fixture=$x.fixture;route=$x.route;cycle=$x.cycle;variant=$x.variant;kind=$x.kind;directory=$x.directory;status=$status;error=$errorText})
  $attempts+=@(@{scheduled_directory=$x.directory;status=$status;error=$errorText})
 };@{catalog=$cat;attempts=$attempts}
}
$cases=0
foreach($g in 'diagnosis-native','diagnosis-requests','cpu','controls','diagnostics','requests','native'){
 $n=@(Get-Phase8BuilderAssemblySchedule $g).Count;$m=Cohort $g 1 $n $false;$r=@(Resolve-Phase8BuilderAssemblyCohort $g complete $m.catalog $m.attempts);if($r.Count-ne $n-or @($r|Where-Object {-not $_.interpreted}).Count){throw 'Complete cohort lost work'};$cases++
 $m=Cohort $g 1 3 $true;$r=@(Resolve-Phase8BuilderAssemblyCohort $g failed $m.catalog $m.attempts);if($r.Count-ne 3-or $r[-1].interpreted){throw 'Failure prefix invented work'};$cases++
 $m=Cohort $g 3 $n $false;$r=@(Resolve-Phase8BuilderAssemblyCohort $g complete $m.catalog $m.attempts);if($r[0].schedule.sequence-ne 3-or $r[-1].schedule.sequence-ne $n){throw 'Recovery suffix lost work'};$cases++
}
foreach($fault in 'empty','sequence','reorder','unfinished','outcome','orphan','excluded','nonboolean'){
 $m=Cohort cpu 1 48 $false
 switch($fault){empty{$m.catalog=@()}sequence{$m.catalog[0].sequence=0}reorder{$m.catalog[1].sequence=3}unfinished{$m.catalog=$m.catalog[0..46];$m.attempts=$m.attempts[0..46]}outcome{$m.catalog[-1].status='failed'}orphan{$m.attempts=$m.attempts[0..46]}excluded{$m.attempts[0].interpreted=$false}nonboolean{$m.attempts[0].interpreted='false'}}
 $failed=$false;try{$null=Resolve-Phase8BuilderAssemblyCohort cpu complete $m.catalog $m.attempts}catch{$failed=$true};if(-not $failed){throw "Accepted cohort $fault"};$cases++
}
# Shared raw parser rejects duplicate names before ConvertFrom-Json can erase them.
foreach($json in '{"schema":1,"files":{},"files":{}}','{"schema":1,"files":{"../x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}}','{"schema":"1","files":{}}'){$failed=$false;try{$null=ConvertFrom-Phase8SecondpassRawManifest $json}catch{$failed=$true};if(-not $failed){throw 'Malformed raw manifest accepted'};$cases++}
"PASS: $cases build/drop recovery/exclusion/raw framing cases"
