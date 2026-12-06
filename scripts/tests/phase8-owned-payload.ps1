#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-owned-payload.ps1)
$id='0123456789abcdef0123456789abcdef';$digest='13394546266712931192'
$m=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=42;fixture='mixed-10kb';route='parse';policy='baseline';iterations=16;mode='cpu'}
$p=@{schema=1;run_id=$id;status='completed';exit_code=0;done=$true;pid=42;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;observed_peak_working_set_bytes=10000000;stopwatch_frequency=10000000;process_creation_100ns='100';process_exit_100ns='1000100';elapsed_ms=200;logical_processors=4}
$cpu=@(@{point='READY';run_id=$id;user_100ns=0;kernel_100ns=0;observer_tick=100},@{point='END';run_id=$id;user_100ns=156250;kernel_100ns=0;observer_tick=10100})
$lines=@("PAYLOAD,1,$id,42,mixed-10kb,parse,baseline,16,1,10000,$digest,0,0","READY,1,$id","END,1,$id,16,1000000,0,0,0,0,0,0,$digest","PROOF,1,$id,$digest,123456789,10000","DONE,1,$id")
$null=Read-Phase8OwnedPayload $lines $m $cpu $p;$cases=1
foreach($fault in 'header','source','protocol','process-run','elapsed','cpu','observer','extra'){
 $bad=@($lines);$a=$m.Clone();$b=$p.Clone();$c=($cpu|ConvertTo-Json)|ConvertFrom-Json -AsHashtable
 switch($fault){header{$bad[0]=$bad[0].Replace('PAYLOAD','COPY')}source{$bad[0]=$bad[0].Replace('10000,','10001,')}protocol{$a.protocol=2}process-run{$b.run_id='f'*32}elapsed{$b.elapsed_ms=200000}cpu{$c[1].user_100ns='1000000000'}observer{$c[1].observer_tick=101}extra{$bad+=@('extra')}}
 $failure=$null;try{Read-Phase8OwnedPayload $bad $a $c $b|Out-Null}catch{$failure=$_.Exception.Message};if(-not $failure){throw "Owned payload malformed wire accepted: $fault"};$cases++
}
foreach($name in 'metadata-scalars','deep-single','deep-wide'){if((Get-Phase8OwnedPayloadFixture $name)[0]-ne 1000000){throw 'Payload corpus byte model differs'};$cases++}
$a=$m.Clone();$a.mode='allocation';$a.iterations=1
$allocation=@("PAYLOAD,1,$id,42,mixed-10kb,parse,baseline,1,1,10000,$digest,1,0",$lines[1],"END,1,$id,1,1000000,10,10,0,20000,20000,0,$digest","CENSUS,1,$id,3,1,88,48,88,2,0,0,0,0,0")
foreach($i in 0..9){$allocation+="STRING,1,$id,$i,"+$(if($i-eq 3){'1,1,7,7'}else{'0,0,0,0'})}
foreach($i in 0..3){$allocation+="CHILD,1,$id,$i,"+$(if($i-eq 0){'3,2,2,2,0'}else{'0,0,0,0,0'})}
$allocation+=$lines[-2..-1];$null=Read-Phase8OwnedPayload $allocation $a $cpu $p;$cases++
foreach($fault in 'string-slots','duplicate-field','child-elements','boxes','missing'){
 $bad=@($allocation)
 switch($fault){string-slots{$bad[7]=$bad[7].Replace('1,1,7,7','1,1,7,6')}duplicate-field{$bad[5]=$bad[4]}child-elements{$bad[14]=$bad[14].Replace('3,2,2,2,0','3,3,3,2,0')}boxes{$bad[3]=$bad[3].Replace(',3,1,88,',',3,2,88,')}missing{$bad=$bad[0..18]}}
 $failure=$null;try{Read-Phase8OwnedPayload $bad $a $cpu $p|Out-Null}catch{$failure=$_.Exception.Message};if(-not $failure){throw "Owned payload malformed census accepted: $fault"};$cases++
}
foreach($kind in 'parse-cpu','parse-allocation','constructor-cpu','constructor-growth'){
 $features=@(Get-Phase8OwnedPayloadFeatures $kind);$vendor=if($kind-ceq 'constructor-growth'){@('mdedit-copy-profiling','mdedit-storage-profiling')}else{@()}
 $records=@();foreach($name in 'owned_payload_profile','mdedit_markdown','mdedit_core','pulldown_cmark'){
  $f=if($name-cin @('owned_payload_profile','mdedit_markdown')){$features}elseif($name-ceq 'pulldown_cmark'){$vendor}else{@()}
  $records+=@{reason='compiler-artifact';package_id='path+file:///repo/vendor/pulldown-cmark#0.13.6';target=@{name=$name;kind=@($(if($name-ceq 'owned_payload_profile'){'example'}else{'lib'}))};profile=@{opt_level='3';test=$false;debug_assertions=$false};features=@($f);executable='C:\frozen\payload.exe'}
 }
 $ref=($records[-1]|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable;$ref.package_id='registry+https://github.com/rust-lang/crates.io-index#pulldown-cmark@0.13.6';$ref.features=@();$records+=$ref;$records+=@{reason='build-finished';success=$true}
 $null=Get-Phase8OwnedPayloadArtifact @($records|ForEach-Object {$_|ConvertTo-Json -Depth 8 -Compress}) $kind;$cases++
 $bad=($records|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable;$bad[1].features+=@('streaming-parse-profiling');$failed=$false;try{Get-Phase8OwnedPayloadArtifact @($bad|ForEach-Object {$_|ConvertTo-Json -Depth 8 -Compress}) $kind|Out-Null}catch{$failed=$true};if(-not $failed){throw "Owned payload extra parser path accepted: $kind"};$cases++
}
"PASS: $cases owned payload wire/census/corpus/feature cases"
