#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if($null-eq ('Phase8NativeObserver'-as [type])){Add-Type -Path @((Join-Path $repo 'scripts/phase8-native-models.cs'),(Join-Path $repo 'scripts/phase8-native-observer.cs'))}
$models=Join-Path $repo 'scripts/phase8-native-models.ps1'
if(Test-Path -LiteralPath $models){. $models}
$root=Join-Path $repo ('target/phase-08-native-cpu-wait/protocol-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $root|Out-Null
function Row($record,$id,$parent,$kind,$sample,$stage,$wall){
 [pscustomobject]@{record=$record;run_id=$script:run;seq=$id;parent=$parent;kind=$kind;sample=$sample;stage=$stage;wall_ns=$wall;thread_user_100ns=$script:cpu;thread_kernel_100ns=0;process_user_100ns=($script:cpu*2);process_kernel_100ns=0;observer_tick=$script:clock;thread_id=123}
}
function New-Good($name,$role='total'){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 $fixture=Get-Phase8NativeFixture mixed-10kb
 $script:run='0123456789abcdef0123456789abcdef';$script:clock=1000000000L;$script:cpu=0L;$seq=0
 $rows=[Collections.Generic.List[object]]::new();$frames=[Collections.Generic.List[object]]::new()
 $roots=@(@('startup',0,'startup'),@('control',0,'control_empty'),@('control',1,'control_busy'),@('control',2,'control_sleep'),@('warmup',0,'edit_total'),@('sample',0,'edit_total'),@('sample',1,'edit_total'))
 $ordinal=0
 foreach($key in $roots){
  $seq++;$id=$seq;$kind=$key[0];$sample=$key[1];$stage=$key[2];$script:clock+=1000;$rows.Add((Row begin $id 0 $kind $sample $stage 0))
  if($role-ceq 'stages'-and $kind-cne 'control'){
   foreach($child in @('parse','scan','blocks','delimiters','projection','caret_stops','present')){
    $seq++;$script:clock+=1000;$rows.Add((Row begin $seq $id $kind $sample $child 0));$script:clock+=1000000;$script:cpu+=5000;$rows.Add((Row end $seq $id $kind $sample $child 1000000))
   }
  }
  $script:clock+=100000000;$script:cpu+=if($stage-ceq 'control_sleep'-or $stage-ceq 'control_empty'){0}else{300000}
  $rows.Add((Row end $id 0 $kind $sample $stage 100000000))
  if($kind-cne 'control'){
   $startup=$kind-ceq 'startup';$frames.Add([pscustomobject]@{run_id=$run;kind=$kind;sample=$sample;source_bytes=($fixture.source_bytes+[int](-not $startup));source_digest=$(if($startup){$fixture.source_digest}else{$fixture.edit_digest});display_digest=$(if($startup){'100'}else{'200'});revision=$(if($startup){0}else{$ordinal*2+1});presents=1;projection_current=1});if(-not $startup){$ordinal++}
  }
 }
 $meta=@{schema=1;run_id=$run;fixture='mixed-10kb';role=$role;samples=2;warmups=1;source_bytes=$fixture.source_bytes;source_digest=$fixture.source_digest;pid=10;client_pid=10;window_pid=10;thread_id=123;process_creation_100ns='100';thread_creation_100ns='200';stopwatch_frequency=1000000000;logical_processors=4;binary_sha256=('A'*64);source_commit=('a'*40)}
 $meta|ConvertTo-Json|Set-Content (Join-Path $dir 'metadata.json')
 @{run_id=$run;pid=10;status='completed';exit_code=0;done=$true;elapsed_ms=2000;observed_peak_working_set_bytes=1000000;timeout_seconds=90;max_working_set_bytes=1500000000}|ConvertTo-Json|Set-Content (Join-Path $dir 'process.json')
 $rows|Export-Csv (Join-Path $dir 'native.csv') -NoTypeInformation
 $frames|Export-Csv (Join-Path $dir 'frames.csv') -NoTypeInformation
 return $dir
}
function Extract($dir){& (Join-Path $repo 'scripts/extract-phase8-native.ps1') -Directory $dir|Out-Null}
$cases=0
foreach($pair in @(@('mixed-100kb','control-normal-mixed-100kb-current'),@('mixed-1mb','factor-normal-0-current'))){
 $fixture=Get-Phase8NativeFixture $pair[0]
 $identity=Get-Content -LiteralPath (Join-Path $repo ('docs/performance/2026-12-01-parse-latency/'+$pair[1]+'/latency-identity.json')) -Raw|ConvertFrom-Json
 if($fixture.edit_digest-cne $identity.source_digest){throw 'Native corpus differs from independently captured parser kernel'};$cases++
}
foreach($role in @('total','stages')){$dir=New-Good "good-$role" $role;Extract $dir;$v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json;if($v.samples-ne 2-or $v.warmups-ne 1-or $v.controls-ne 3){throw 'Native positive membership differs'};$cases++}
foreach($case in @('run','pid','thread','counter','wall','nesting','duplicate','missing-end','unknown-stage','present','source','display','revision','guard','tail','stale')){
 $dir=New-Good $case stages
 $csv=Join-Path $dir 'native.csv';$framePath=Join-Path $dir 'frames.csv';$metaPath=Join-Path $dir 'metadata.json'
 switch($case){
  run{$m=Get-Content $metaPath -Raw|ConvertFrom-Json;$m.run_id='f'*32;$m|ConvertTo-Json|Set-Content $metaPath}
  pid{$m=Get-Content $metaPath -Raw|ConvertFrom-Json;$m.client_pid=11;$m|ConvertTo-Json|Set-Content $metaPath}
  thread{$r=@(Import-Csv $csv);$r[1].thread_id=124;$r|Export-Csv $csv -NoTypeInformation}
  counter{$r=@(Import-Csv $csv);$r[-1].thread_user_100ns=0;$r|Export-Csv $csv -NoTypeInformation}
  wall{$r=@(Import-Csv $csv);$r[-1].wall_ns='NaN';$r|Export-Csv $csv -NoTypeInformation}
  nesting{$r=@(Import-Csv $csv);$r[1].parent=999;$r|Export-Csv $csv -NoTypeInformation}
  duplicate{$r=@(Import-Csv $csv);$r[-1]|Export-Csv $csv -NoTypeInformation -Append}
  missing-end{$r=@(Import-Csv $csv);$r[0..($r.Count-2)]|Export-Csv $csv -NoTypeInformation}
  unknown-stage{$r=@(Import-Csv $csv);$r[1].stage='unknown';$r|Export-Csv $csv -NoTypeInformation}
  present{$r=@(Import-Csv $framePath);$r[1].presents=0;$r|Export-Csv $framePath -NoTypeInformation}
  source{$r=@(Import-Csv $framePath);$r[1].source_digest='0';$r|Export-Csv $framePath -NoTypeInformation}
  display{$r=@(Import-Csv $framePath);$r[-1].display_digest='999';$r|Export-Csv $framePath -NoTypeInformation}
  revision{$r=@(Import-Csv $framePath);$r[-1].revision=1;$r|Export-Csv $framePath -NoTypeInformation}
  guard{$m=Get-Content (Join-Path $dir 'process.json') -Raw|ConvertFrom-Json;$m.observed_peak_working_set_bytes=2000000000;$m|ConvertTo-Json|Set-Content (Join-Path $dir 'process.json')}
  tail{[IO.File]::WriteAllText($csv,([IO.File]::ReadAllText($csv)).TrimEnd("`r","`n"))}
  stale{Extract $dir;[IO.File]::WriteAllText($csv,'torn')}
 }
 $failure=$null;try{Extract $dir}catch{$failure=$_.Exception.Message}
 if($null-eq $failure-or $failure-notlike '*Native*'){throw "Native corruption accepted or wrong failure: $case / $failure"}
 foreach($file in @('verification.json','intervals.csv','summary.csv')){if(Test-Path (Join-Path $dir $file)){throw "Native stale success survives: $case/$file"}}
 $cases++
}
Write-Output "PASS: $cases native protocol cases ($root)"
