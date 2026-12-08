#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-secondpass-evidence.ps1)
$cases=0
foreach($id in @(('a'*32),('b'*32))){
 $c=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=0}
 $p=@{schema=1;run_id=$id;pid=0;status='failed';error='launch denied';done=$false;exit_available=$false;exit_code=$null;process_creation_100ns='0';process_exit_100ns=$null;stderr_complete=$false}
 Assert-Phase8SecondpassFailure $c $p $null 'Second-pass failed attempt retained: launch denied' {throw 'must not reparse uncreated child'};$cases++
}
foreach($fault in 'run','pid','negative','done','exit','message'){
 $bad=$p.Clone();$message='Second-pass failed attempt retained: launch denied'
 switch($fault){run{$bad.run_id='c'*32}pid{$bad.pid=1}negative{$bad.process_creation_100ns='-1'}done{$bad.done=$true}exit{$bad.exit_available=$true}message{$message='other'}}
 $failed=$false;try{Assert-Phase8SecondpassFailure $c $bad $null $message {throw 'unexpected'} }catch{$failed=$true};if(-not $failed){throw "Collector failure accepted $fault"};$cases++
}
$c.pid=42;$p.pid=42;$p.status='completed';$p.error='';$p.done=$true;$p.exit_available=$true;$p.exit_code=0;$p.process_creation_100ns='100';$p.process_exit_100ns='200';$p.stderr_complete=$true
$v=@{valid=$false;run_id=$c.run_id;error='post-check failed'}
Assert-Phase8SecondpassFailure $c $p $v 'post-check failed' {throw 'post-check failed'};$cases++
$failed=$false;try{Assert-Phase8SecondpassFailure $c $p $v 'post-check failed' {}}catch{$failed=$true};if(-not $failed){throw 'Non-reproducible post-check accepted'};$cases++
function Cohort([int[]]$Sequences,[string[]]$Statuses){
 $s=@(Get-Phase8SecondpassSchedule events);$catalog=@();$attempts=@()
 for($i=0;$i-lt $Sequences.Count;$i++){$row=$s[$Sequences[$i]-1];$cat=[pscustomobject]@{sequence=$row.sequence;fixture=$row.fixture;route=$row.route;cycle=$row.cycle;variant=$row.variant;kind=$row.kind;directory=$row.directory;status=$Statuses[$i];error=$(if($Statuses[$i]-ceq 'failed'){'failure'}else{''})};$catalog+=@($cat);$attempts+=@(@{scheduled_directory=$row.directory;status=$cat.status;error=$cat.error})};@($catalog,$attempts)
}
$cat,$a=Cohort @(1,2) @('completed','failed');$r=@(Resolve-Phase8SecondpassCohort events failed $cat $a)
if($r.Count-ne 2-or -not $r[0].interpreted-or $r[1].interpreted-or $r[1].schedule.sequence-ne 2){throw 'Successful failed-cohort prefix lost'};$cases++
$cat,$a=Cohort @(2..24) (@('completed')*23);$r=@(Resolve-Phase8SecondpassCohort events complete $cat $a)
if($r.Count-ne 23-or $r[0].schedule.sequence-ne 2-or $r[-1].schedule.sequence-ne 24){throw 'Legal suffix resume not reconstructed'};$cases++
$cat,$a=Cohort @(1,2) @('completed','failed');$a[0].interpreted=$false;$a[0].exclusion_reason='Complete CPU cohort restarted without pooling';$r=@(Resolve-Phase8SecondpassCohort events failed $cat $a)
if($r[0].interpreted-or $r[0].catalog.status-cne 'completed'){throw 'Explicit exclusion relabeled real success'};$cases++
foreach($fault in 'gap','duplicate','unfinished','failed-prefix','status','excluded-failure'){
 $cat,$a=Cohort @(2..24) (@('completed')*23);$state='complete'
 switch($fault){gap{$cat[1].sequence=4}duplicate{$cat[1]=$cat[0]}unfinished{$cat=$cat[0..21];$a=$a[0..21]}failed-prefix{$cat[0].status='failed';$a[0].status='failed';$state='failed'}status{$a[0].status='failed'}excluded-failure{$cat,$a=Cohort @(1) @('failed');$state='failed';$a[0].interpreted=$true}}
 $failed=$false;try{Resolve-Phase8SecondpassCohort events $state $cat $a|Out-Null}catch{$failed=$true};if(-not $failed){throw "Recovery accepted $fault"};$cases++
}
"PASS: $cases second-pass collector/post-check/prefix/resume/exclusion cases"
