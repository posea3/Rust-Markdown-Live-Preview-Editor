#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-secondpass.ps1)
$id='0123456789abcdef0123456789abcdef'
$capture=@{run_id=$id;route='events';iterations=16;kind='cpu'}
$line="EVENTS,1,$id,36254,100,30,12345,1600"
$r=Read-Phase8SecondpassDiagnostics @($line) $capture
if($r.events-ne 100-or $r.ends-ne 30-or $r.digest-cne '12345'-or $r.access){throw 'Event proof identity differs'};$cases=1
foreach($fault in 'duplicate','unexpected','id','options','empty','ends','digest','worked','negative','version'){
 $lines=@($line)
 switch($fault){duplicate{$lines+=@($line)}unexpected{$lines+=@('unframed text')}id{$lines[0]=$line.Replace($id,'f'*32)}options{$lines[0]=$line.Replace('36254','0')}empty{$lines[0]=$line.Replace(',100,30,',',0,0,')}ends{$lines[0]=$line.Replace(',100,30,',',100,51,')}digest{$lines[0]=$line.Replace('12345','18446744073709551616')}worked{$lines[0]=$line.Replace('1600','100')}negative{$lines[0]=$line.Replace('1600','-1')}version{$lines[0]=$line.Replace('EVENTS,1,','EVENTS,2,')}}
 $failed=$false;try{Read-Phase8SecondpassDiagnostics $lines $capture|Out-Null}catch{$failed=$true};if(-not $failed){throw "Malformed proof accepted: $fault"};$cases++
}
foreach($route in 'parse','constructor'){$c=$capture.Clone();$c.route=$route;$null=Read-Phase8SecondpassDiagnostics @($line.Replace('1600','16')) $c;$cases++}
$c=$capture.Clone();$c.kind='access';$c.iterations=1
$access="ACCESS,1,$id,100,50,500,60,100,0"
$null=Read-Phase8SecondpassDiagnostics @($access,$line.Replace('1600','100')) $c;$cases++
foreach($fault in 'missing','backwards','overflow','count','duplicate'){
 $lines=@($access,$line.Replace('1600','100'))
 switch($fault){missing{$lines=@($lines[1])}backwards{$lines[0]=$access.Replace(',500,60,',',99,60,')}overflow{$lines[0]=$access.Substring(0,$access.Length-1)+'1'}count{$lines[0]=$access.Replace(',100,0',',101,0')}duplicate{$lines+=@($access)}}
 $failed=$false;try{Read-Phase8SecondpassDiagnostics $lines $c|Out-Null}catch{$failed=$true};if(-not $failed){throw "Malformed access accepted: $fault"};$cases++
}
$counts=@{'diagnosis-access'=9;'diagnosis-native'=6;cpu=48;events=24;controls=14;diagnostics=36;access=18;native=12}
foreach($group in $counts.Keys){$s=@(Get-Phase8SecondpassSchedule $group);if($s.Count-ne $counts[$group]-or @($s.directory|Sort-Object -Unique).Count-ne $s.Count){throw 'Fixed schedule membership differs'};foreach($invalid in 0,-1,($s.Count+1)){$failed=$false;try{Get-Phase8SecondpassAdmittedSchedule $group $invalid|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Sequence bound accepted'}};if(@(Get-Phase8SecondpassAdmittedSchedule $group $s.Count).Count-ne $s.Count){throw 'Valid last sequence lost full schedule'};$cases++}
if(@(Get-Phase8SecondpassSchedule events).variant -join ',' -cne ((@('baseline','candidate','candidate','baseline')*6)-join ',')){throw 'Events ABBA differs'};$cases++
"PASS: $cases second-pass strict proof/access/schedule cases"
