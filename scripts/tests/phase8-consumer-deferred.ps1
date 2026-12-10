#Requires -Version 7.3
param([ValidateSet('guard','events')][string]$Case)
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-consumer.ps1)
if($Case-ceq 'guard'){
 $d='5633f097317d0b7155ffd88d0ad8a96b1c49f1d6';$e='a0410a31c4a66db6b51a0c90c640239965c6a5ed'
 if((Get-Phase8ConsumerGuardSeconds $d $repo)-ne 180-or (Get-Phase8ConsumerGuardSeconds $e $repo)-ne 90){throw 'Original guard generation differs'}
 foreach($bad in '',('0'*40),('A'*40)){$failed=$false;try{$null=Get-Phase8ConsumerGuardSeconds $bad $repo}catch{$failed=$true};if(-not $failed){throw 'Unversioned guard accepted'}}
 $test=Join-Path $repo scripts/tests/phase8-consumer-protocol.ps1
 # Exercise the real protocol reader through its existing complete fixture.
 . $test
 $capture=$c.Clone();$capture.controller_commit=$d;$proc=$p.Clone();$proc.timeout_seconds=180
 $null=Read-Phase8ConsumerProtocol $lines $capture $cpu $proc
 foreach($pair in @(@($d,90),@($e,180))){$capture=$c.Clone();$capture.controller_commit=$pair[0];$proc=$p.Clone();$proc.timeout_seconds=$pair[1];$failed=$false;try{$null=Read-Phase8ConsumerProtocol $lines $capture $cpu $proc}catch{$failed=$true};if(-not $failed){throw 'Swapped guard/controller accepted'}}
 'PASS: guard generation source identity and swapped90/180 rejection'
}else{
 $stage=[pscustomobject]@{fixture='mixed-1mb';event_proof='36254,100,30,123'}
 $ordinary=[pscustomobject]@{fixture='mixed-1mb';event_proof=[pscustomobject]@{options='36254';events=100;ends=30;digest='123';access=$null}}
 Assert-Phase8ConsumerEventProofs @($stage,$ordinary)
 foreach($fault in 'count','ends','digest','options','missing'){
  $changed=[pscustomobject]@{fixture='mixed-1mb';event_proof='36254,100,30,123'}
  switch($fault){count{$changed.event_proof='36254,101,30,123'}ends{$changed.event_proof='36254,100,29,123'}digest{$changed.event_proof='36254,100,30,124'}options{$changed.event_proof='0,100,30,123'}missing{$changed.event_proof=$null}}
  $failed=$false;try{Assert-Phase8ConsumerEventProofs @($ordinary,$changed)}catch{$failed=$true};if(-not $failed){throw "Cross-group event $fault accepted"}
 }
 'PASS: normalized cross-group event proof/count/digest/options cases'
}
