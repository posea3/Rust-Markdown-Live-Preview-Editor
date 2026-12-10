#Requires -Version 7.3
param([ValidateSet('protocol','artifact')][string]$Case)
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-build-drop.ps1)
if($Case-ceq 'protocol'){
 $id='a'*32;$f=Get-Phase8OwnedPayloadFixture mixed-1mb
 $c=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=12;fixture='mixed-1mb';route='build';iterations=16;kind='native';mode='cpu';variant='baseline';policy='optimized'}
 $p=@{schema=1;run_id=$id;pid=12;status='completed';exit_code=0;exit_available=$true;stderr_complete=$true;cleanup_error='';done=$true;error='';process_creation_100ns='100';process_exit_100ns='200';elapsed_ms=100;timeout_seconds=90;max_working_set_bytes=1500000000;shutdown_grace_seconds=5;observed_peak_working_set_bytes=1000;stopwatch_frequency=10000000;logical_processors=1}
 $cpu=@([pscustomobject]@{point='READY';run_id=$id;user_100ns=10;kernel_100ns=0;observer_tick=10},[pscustomobject]@{point='END';run_id=$id;user_100ns=20;kernel_100ns=0;observer_tick=20})
 $lines=@("NATIVE,1,$id,12,mixed-1mb,build,16,$($f[0]),$($f[1]),36254,100,30,123,456","READY,1,$id","END,1,$id,16,100,456","PROOF,1,$id,$($f[1]),456,$($f[0]),16","DONE,1,$id")
 $r=Read-Phase8BuildDropProtocol $lines $c $cpu $p;if($r.process_ns-ne 1000-or $r.batch_size-ne 16){throw 'Native phase result differs'};$cases=1
 foreach($fault in 'batch','route','source','proof','end-count','mode','counter','lifetime','peak','guard','identity','extra','missing'){
  $cc=$c.Clone();$pp=$p.Clone();$ll=@($lines);$rr=@($cpu|ForEach-Object {$_.PSObject.Copy()})
  switch($fault){batch{$cc.iterations=64}route{$cc.route='drop'}source{$ll[0]=$ll[0].Replace($f[1],'0')}proof{$ll[3]=$ll[3].Replace('456','457')}'end-count'{$ll[2]=$ll[2].Replace(',16,',',15,')}mode{$cc.mode='allocation'}counter{$rr[1].user_100ns=0}lifetime{$pp.elapsed_ms=200000}peak{$pp.observed_peak_working_set_bytes=1500000001}guard{$pp.timeout_seconds=180}identity{$pp.run_id='b'*32}extra{$ll+=@('unexpected')}missing{$ll=$ll[0..3]}}
  $bad=$false;try{$null=Read-Phase8BuildDropProtocol $ll $cc $rr $pp}catch{$bad=$true};if(-not $bad){throw "Accepted native phase $fault"};$cases++
 };"PASS: $cases native phase protocol/guard/ownership-work cases"
}else{
 $b=@{cargo_arguments=@('--manifest-path','C:/native-source/Cargo.toml','--target-dir','C:/native-cache');recipe=@{target='x86_64-pc-windows-msvc'}}
 function Records {
  $rows=@();foreach($name in 'consumer_native','mdedit_markdown','mdedit_core','pulldown_cmark'){
   $owner=$name-cin @('consumer_native','mdedit_markdown');$features=if($owner){@('consumer-kernel')}else{@()}
   $rows+=@{reason='compiler-artifact';package_id=$(if($owner){'path+file:///C:/native-source/crates/mdedit-markdown#0.1.0'}else{'path+file:///repo/vendor/pulldown-cmark#0.13.6'});target=@{name=$name;kind=@($(if($name-ceq 'consumer_native'){'example'}else{'lib'}));src_path=('C:/native-source/crates/mdedit-markdown/'+$(if($name-ceq 'consumer_native'){'examples/consumer_native.rs'}else{'src/lib.rs'}))};profile=@{opt_level='3';test=$false;debug_assertions=$false;overflow_checks=$false;debuginfo=1};features=@($features);executable='C:/native-cache/x86_64-pc-windows-msvc/release/examples/consumer_native.exe'}
  }
  $ref=$rows[-1]|ConvertTo-Json -Depth 8|ConvertFrom-Json -AsHashtable;$ref.package_id='registry+https://github.com/rust-lang/crates.io-index#pulldown-cmark@0.13.6';$rows+=$ref;$rows+=@{reason='build-finished';success=$true};$rows
 }
 $rows=@(Records);$null=Get-Phase8BuildDropArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 10 -Compress}) native $b;$cases=1
 foreach($fault in 'feature','debug','overflow','producer','foreign','target','duplicate','missing','failed'){
  $rows=@(Records)
  switch($fault){feature{$rows[1].features+=@('payload-diagnostics')}debug{$rows[0].profile.debuginfo=0}overflow{$rows[3].profile.overflow_checks=$true}producer{$rows[0].target.name='owned_payload_profile'}foreign{foreach($r in $rows[0..1]){$r.package_id='path+file:///C:/foreign/crates/mdedit-markdown#0.1.0';$r.target.src_path=$r.target.src_path.Replace('native-source','foreign')}}target{$rows[0].executable='C:/foreign/consumer_native.exe'}duplicate{$rows+=@($rows[0])}missing{$rows=@($rows[0])+$rows[2..5]}failed{$rows[-1].success=$false}}
  $bad=$false;try{$null=Get-Phase8BuildDropArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 10 -Compress}) native $b}catch{$bad=$true};if(-not $bad){throw "Accepted native artifact $fault"};$cases++
 };"PASS: $cases exact native artifact origin/recipe/feature cases"
}