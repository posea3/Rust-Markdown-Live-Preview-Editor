#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if($null-eq ('Phase8NativeObserver'-as [type])){Add-Type -Path @((Join-Path $repo 'scripts/phase8-native-models.cs'),(Join-Path $repo 'scripts/phase8-native-observer.cs'))}
$models=Join-Path $repo 'scripts/phase8-native-models.ps1'
if(Test-Path -LiteralPath $models){. $models}
$root=Join-Path $repo ('target/phase-08-native-cpu-wait/protocol-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $root|Out-Null
# Wire records below are synthetic. Their formal source handshake still names
# a real, pinned historical protocol2 producer rather than a nonexistent SHA.
$fixtureProducer=Get-Content (Join-Path $repo 'docs/performance/2026-12-02-native-cpu-wait-v2/environment.json') -Raw|ConvertFrom-Json
function Row($record,$id,$parent,$kind,$sample,$stage,$wall){
 [pscustomobject]@{record=$record;run_id=$script:run;seq=$id;parent=$parent;kind=$kind;sample=$sample;stage=$stage;wall_ns=$wall;thread_user_100ns=$script:cpu;thread_kernel_100ns=0;process_user_100ns=($script:cpu*2);process_kernel_100ns=0;observer_tick=$script:clock;thread_id=123}
}
function Context($kind,$sample,$point,$caret){
 [pscustomobject]@{run_id=$script:run;kind=$kind;sample=$sample;point=$point;caret=$caret;anchor=$caret;selections=1;width=960;height=680;scale_bits='4607182418800017408';scroll_line=0;scroll_vertical_bits=0;scroll_horizontal_bits=0;reservations_digest=1}
}
function New-Good($name,$role='total',$retry=$false){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 $fixture=Get-Phase8NativeFixture mixed-10kb
 $script:run='0123456789abcdef0123456789abcdef';$script:clock=1000000000L;$script:cpu=0L;$seq=0
 $rows=[Collections.Generic.List[object]]::new();$frames=[Collections.Generic.List[object]]::new();$contexts=[Collections.Generic.List[object]]::new()
 $roots=@(@('startup',0,'startup'),@('control',0,'control_empty'),@('control',1,'control_busy'),@('control',2,'control_sleep'),@('warmup',0,'edit_total'),@('sample',0,'edit_total'),@('sample',1,'edit_total'))
 $ordinal=0
 foreach($key in $roots){
  $seq++;$id=$seq;$kind=$key[0];$sample=$key[1];$stage=$key[2];$script:clock+=1000;$rows.Add((Row begin $id 0 $kind $sample $stage 0))
  if($role-ceq 'stages'-and $kind-cne 'control'){
   $attempts=if($retry){2}else{1}
   for($attempt=0;$attempt-lt $attempts;$attempt++){
   foreach($child in @('asset_ready','layout_refresh','widget_sync','widget_reservations','accessibility','text_prepare','surface_acquire')+$(if($attempt-eq $attempts-1){@('queue_submit','present')}else{@()})){
    $seq++;$childId=$seq;$script:clock+=1000;$rows.Add((Row begin $childId $id $kind $sample $child 0))
    if($child-ceq 'layout_refresh'){
     foreach($parse in @('parse','scan','blocks','delimiters','projection','caret_stops')){
      $seq++;$script:clock+=1000;$rows.Add((Row begin $seq $childId $kind $sample $parse 0));$script:clock+=1000000;$script:cpu+=5000;$rows.Add((Row end $seq $childId $kind $sample $parse 1000000))
     }
    }
    $script:clock+=if($child-ceq 'layout_refresh'){5000000}else{1000000};$script:cpu+=5000;$rows.Add((Row end $childId $id $kind $sample $child $(if($child-ceq 'layout_refresh'){10000000}else{1000000})))
    if($child-ceq 'layout_refresh'){$script:clock+=4000000}
   }
   }
  }
  $script:clock+=100000000;$script:cpu+=if($stage-ceq 'control_sleep'-or $stage-ceq 'control_empty'){0}else{300000}
  $rows.Add((Row end $id 0 $kind $sample $stage 100000000))
  if($kind-cne 'control'){
   $startup=$kind-ceq 'startup'
   if(-not $startup){$contexts.Add((Context $kind $sample before 0))}
   $contexts.Add((Context $kind $sample frame ([int](-not $startup))))
   $hash=if($startup){'100'}else{'200'}
   $frames.Add([pscustomobject]@{run_id=$run;record='frame';kind=$kind;sample=$sample;source_bytes=($fixture.source_bytes+[int](-not $startup));source_digest=$(if($startup){$fixture.source_digest}else{$fixture.edit_digest});display_digest=$hash;revision=$(if($startup){0}else{$ordinal*2+1});presents=1;projection_current=1;reference_digest=$hash;after_end_ack=1})
   if(-not $startup){
    $contexts.Add((Context $kind $sample reset 0));$frames.Add([pscustomobject]@{run_id=$run;record='reset';kind=$kind;sample=$sample;source_bytes=$fixture.source_bytes;source_digest=$fixture.source_digest;display_digest='100';revision=($ordinal*2+2);presents=1;projection_current=1;reference_digest='100';after_end_ack=1});$ordinal++
   }
  }
 }
 $meta=@{schema=2;run_id=$run;fixture='mixed-10kb';role=$role;samples=2;warmups=1;source_bytes=$fixture.source_bytes;source_digest=$fixture.source_digest;pid=10;client_pid=10;window_pid=10;thread_id=123;process_creation_100ns='100';thread_creation_100ns='200';stopwatch_frequency=1000000000;logical_processors=4;binary_sha256=('A'*64);source_commit=$fixtureProducer.source_commit}
 $meta|ConvertTo-Json|Set-Content (Join-Path $dir 'metadata.json')
 $manifest=Join-Path $dir 'build-manifest.json';@{schema=2;source_commit=$meta.source_commit;source_sha256=$fixtureProducer.source_sha256;binary_sha256=$meta.binary_sha256;features='native-host-profiling'}|ConvertTo-Json -Depth 8|Set-Content $manifest
 @{schema=2;run_id=$run;source_commit=$meta.source_commit;binary_sha256=$meta.binary_sha256;features='native-host-profiling';fixture='mixed-10kb';role=$role;samples=2;warmups=1;formal=$true;source_dirty=$false;build_manifest_sha256=(Get-FileHash $manifest).Hash}|ConvertTo-Json|Set-Content (Join-Path $dir 'capture.json')
 $run|Set-Content (Join-Path $dir '.native-profile-run')
 @{run_id=$run;pid=10;status='completed';exit_code=0;done=$true;elapsed_ms=2000;observed_peak_working_set_bytes=1000000;timeout_seconds=90;max_working_set_bytes=1500000000;ui_cpu_100ns=($script:cpu+100000);process_cpu_100ns=($script:cpu*2+200000)}|ConvertTo-Json|Set-Content (Join-Path $dir 'process.json')
 $rows|Export-Csv (Join-Path $dir 'native.csv') -NoTypeInformation
 $frames|Export-Csv (Join-Path $dir 'frames.csv') -NoTypeInformation
 $contexts|Export-Csv (Join-Path $dir 'contexts.csv') -NoTypeInformation
 return $dir
}
function Extract($dir){& (Join-Path $repo 'scripts/extract-phase8-native.ps1') -Directory $dir|Out-Null}
$cases=0
$dir=New-Good good-hidden-ownership total
Extract $dir
$hiddenPaths=@($dir)+@('.native-profile-run','capture.json','verification.json','intervals.csv','summary.csv','preparation-summary.csv'|ForEach-Object {Join-Path $dir $_}|Where-Object {Test-Path -LiteralPath $_})
$originalAttributes=@{}
try{
 foreach($path in $hiddenPaths){$originalAttributes[$path]=[IO.File]::GetAttributes($path);[IO.File]::SetAttributes($path,($originalAttributes[$path]-bor [IO.FileAttributes]::Hidden))}
 Extract $dir
 if(-not(Test-Path -LiteralPath (Join-Path $dir verification.json))){throw 'Hidden owned native run lost certification'}
}finally{
 foreach($path in $hiddenPaths){if(Test-Path -LiteralPath $path){[IO.File]::SetAttributes($path,$originalAttributes[$path])}}
}
$cases++
foreach($pair in @(@('mixed-100kb','control-normal-mixed-100kb-current'),@('mixed-1mb','factor-normal-0-current'))){
 $fixture=Get-Phase8NativeFixture $pair[0]
 $identity=Get-Content -LiteralPath (Join-Path $repo ('docs/performance/2026-12-01-parse-latency/'+$pair[1]+'/latency-identity.json')) -Raw|ConvertFrom-Json
 if($fixture.edit_digest-cne $identity.source_digest){throw 'Native corpus differs from independently captured parser kernel'};$cases++
}
foreach($role in @('total','stages')){$dir=New-Good "good-$role" $role;Extract $dir;$v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json;if($v.samples-ne 2-or $v.warmups-ne 1-or $v.controls-ne 3){throw 'Native positive membership differs'};$cases++}
$dir=New-Good good-retry stages $true;Extract $dir;$cases++
# Async assets may change reservations after startup; known-source reference
# and recorded reservation context, rather than the startup display, bind resets.
$dir=New-Good good-dynamic-reservations
$path=Join-Path $dir 'frames.csv';$r=@(Import-Csv $path);foreach($f in $r){if($f.record-ceq 'reset'){$f.display_digest='300';$f.reference_digest='300'}};$r|Export-Csv $path -NoTypeInformation
$path=Join-Path $dir 'contexts.csv';$r=@(Import-Csv $path);foreach($c in $r){if($c.kind-cne 'startup'){$c.reservations_digest='2'}};$r|Export-Csv $path -NoTypeInformation
Extract $dir;$cases++
foreach($case in @('run','pid','thread','counter','wall','nesting','duplicate','missing-end','unknown-stage','present','source','display','revision','guard','tail','stale','missing-submit','moved-present','zero-process','zero-wall','capture-replay','marker-replay','stale-display','missing-reset','caret','viewport','lifetime','manifest','early-proof','producer')){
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
  missing-submit{$r=@(Import-Csv $csv);foreach($x in $r){if($x.stage-ceq 'queue_submit'){$x.stage='asset_ready'}};$r|Export-Csv $csv -NoTypeInformation}
  moved-present{$r=@(Import-Csv $csv);foreach($x in $r){if($x.stage-ceq 'asset_ready'){$x.stage='present'}elseif($x.stage-ceq 'present'){$x.stage='asset_ready'}};$r|Export-Csv $csv -NoTypeInformation}
  zero-process{$r=@(Import-Csv $csv);foreach($x in $r){$x.process_user_100ns=0;$x.process_kernel_100ns=0};$r|Export-Csv $csv -NoTypeInformation}
  zero-wall{$r=@(Import-Csv $csv);foreach($x in $r){$x.wall_ns=0};$r|Export-Csv $csv -NoTypeInformation}
  capture-replay{$path=Join-Path $dir 'capture.json';$c=Get-Content $path -Raw|ConvertFrom-Json;$c.run_id='f'*32;$c|ConvertTo-Json|Set-Content $path}
  marker-replay{('f'*32)|Set-Content (Join-Path $dir '.native-profile-run')}
  stale-display{$r=@(Import-Csv $framePath);$r[1].display_digest=$r[0].display_digest;$r|Export-Csv $framePath -NoTypeInformation}
  missing-reset{$r=@(Import-Csv $framePath);$r[0..($r.Count-2)]|Export-Csv $framePath -NoTypeInformation}
  caret{$path=Join-Path $dir 'contexts.csv';$r=@(Import-Csv $path);$r[1].caret=1;$r|Export-Csv $path -NoTypeInformation}
  viewport{$path=Join-Path $dir 'contexts.csv';$r=@(Import-Csv $path);$r[-1].width=1000;$r|Export-Csv $path -NoTypeInformation}
  lifetime{$path=Join-Path $dir 'process.json';$p=Get-Content $path -Raw|ConvertFrom-Json;$p.ui_cpu_100ns=0;$p|ConvertTo-Json|Set-Content $path}
  manifest{[IO.File]::AppendAllText((Join-Path $dir 'build-manifest.json'),' ')}
  early-proof{$r=@(Import-Csv $framePath);$r[1].after_end_ack=0;$r|Export-Csv $framePath -NoTypeInformation}
  producer{
   $path=Join-Path $dir build-manifest.json;$b=Get-Content $path -Raw|ConvertFrom-Json;$b.source_commit='a'*40;$b|ConvertTo-Json -Depth 8|Set-Content $path
   foreach($name in @('metadata.json','capture.json')){$path=Join-Path $dir $name;$c=Get-Content $path -Raw|ConvertFrom-Json;$c.source_commit='a'*40;if($name-ceq 'capture.json'){$c.build_manifest_sha256=(Get-FileHash (Join-Path $dir build-manifest.json)).Hash};$c|ConvertTo-Json -Depth 8|Set-Content $path}
  }
 }
 $failure=$null;try{Extract $dir}catch{$failure=$_.Exception.Message}
 if($null-eq $failure-or $failure-notlike '*Native*'){throw "Native corruption accepted or wrong failure: $case / $failure"}
 foreach($file in @('verification.json','intervals.csv','summary.csv')){if(Test-Path (Join-Path $dir $file)){throw "Native stale success survives: $case/$file"}}
 $cases++
}
Write-Output "PASS: $cases native protocol cases ($root)"
