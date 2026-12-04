# Synthetic protocol5 records only. Never native performance evidence.
function New-Phase8RefreshReuseFixture {
 param([string]$Directory,[string]$Repository)
 . (Join-Path $Repository 'scripts/phase8-native-models.ps1')
 . (Join-Path $Repository 'scripts/phase8-parse-latency-identities.ps1')
 . (Join-Path $Repository 'scripts/phase8-native-refresh-reuse-evidence.ps1')
 New-Item -ItemType Directory $Directory -Force|Out-Null
 [IO.File]::WriteAllText((Join-Path $Directory '.native-refresh-reuse-archive'),'mdedit-native-refresh-reuse-v1')
 $producer='bceafa16e7ef0b4100195fa9ee3b1590fe1c723f';$tree=Get-Phase8LatencyGitTree $Repository $producer
 $names=@($tree.Keys|Where-Object {$_-in @('Cargo.toml','rust-toolchain.toml','scripts/build-phase8-native.ps1','scripts/profile-phase8-native.ps1','scripts/extract-phase8-native.ps1')-or $_-match '^(examples/ime-lab|crates|vendor/pulldown-cmark|vendor/winit)/'-or $_-like 'scripts/phase8-native-*'-or $_-like 'scripts/tests/phase8-native*'})
 $hashes=@{};foreach($name in $names){$hashes[$name]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($tree[$name]))}
 $lock=$tree['docs/performance/2026-12-01-parse-latency/Cargo.lock.snapshot'];[IO.File]::WriteAllBytes((Join-Path $Directory 'Cargo.lock.snapshot'),$lock)
 $envPath=Join-Path $Directory environment.json
 @{schema=2;source_commit=$producer;source_path='SYNTHETIC-TEST-FIXTURE';source_sha256=$hashes;binary_sha256=('A'*64);features='native-host-profiling';logical_processors=4;recipe_sha256=$hashes['scripts/build-phase8-native.ps1'];lock_sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($lock));created_utc='2026-12-03T00:00:00.0000000Z'}|ConvertTo-Json -Depth 12|Set-Content $envPath
 $manifestHash=(Get-FileHash $envPath).Hash;$cohorts=[Collections.Generic.List[object]]::new();$ordinal=0
 function Row($record,$span,$wall){[pscustomobject]@{record=$record;run_id=$run;seq=$span.id;parent=$span.parent;kind=$span.kind;sample=$span.sample;stage=$span.stage;wall_ns=$wall;thread_user_100ns=$state.cpu;thread_kernel_100ns=0;process_user_100ns=$state.cpu;process_kernel_100ns=0;observer_tick=$state.clock;thread_id=123}}
 function Begin($kind,$sample,$stage,$parent){$state.seq++;$state.clock+=1000;$span=[pscustomobject]@{id=$state.seq;parent=$parent;kind=$kind;sample=$sample;stage=$stage;clock=$state.clock;cpu=$state.cpu};$state.rows.Add((Row begin $span 0));return $span}
 function End($span,$wall,$cpu){$state.clock=[Math]::Max($state.clock+1000,$span.clock+$wall+1000);if($state.cpu-gt $span.cpu+$cpu){throw 'Synthetic anchor child CPU exceeds root'};$state.cpu=$span.cpu+$cpu;$state.rows.Add((Row end $span $wall))}
 function Context($kind,$sample,$point,$caret){[pscustomobject]@{run_id=$run;kind=$kind;sample=$sample;point=$point;caret=$caret;anchor=$caret;selections=1;width=960;height=680;scale_bits='4607182418800017408';scroll_line=0;scroll_vertical_bits=0;scroll_horizontal_bits=0;reservations_digest=1}}
 foreach($s in (Get-Phase8RefreshReuseSchedule)){
  $ordinal++;$run=$ordinal.ToString('x32');$dir=Join-Path $Directory $s.cohort;New-Item -ItemType Directory $dir|Out-Null;$fixture=Get-Phase8NativeFixture $s.fixture
  $state=@{seq=0;clock=($ordinal*10000000000L);cpu=0L;rows=[Collections.Generic.List[object]]::new()};$frames=[Collections.Generic.List[object]]::new();$contexts=[Collections.Generic.List[object]]::new();$details=[Collections.Generic.List[object]]::new()
  $roots=@(@('startup',0,'startup'),@('control',0,'control_empty'),@('control',1,'control_busy'),@('control',2,'control_sleep'))
  foreach($kind in @('warmup','sample')){$count=if($kind-ceq 'warmup'){$s.warmups}else{$s.samples};for($i=0;$i-lt $count;$i++){$roots+=,@($kind,$i,'edit_total')}}
  $edit=0
  foreach($key in $roots){
   $kind=$key[0];$sample=$key[1];$stage=$key[2];$root=Begin $kind $sample $stage 0
   $cpuMs=if($kind-ceq 'startup'){100}elseif($kind-ceq 'control'){if($stage-ceq 'control_busy'){80}else{0}}elseif($s.fixture-ceq 'mixed-1mb'){if($s.refresh_reuse-ceq 'baseline'){1000}else{500}}else{if($s.refresh_reuse-ceq 'baseline'){120}else{100}}
   $wallMs=if($kind-ceq 'control'){if($stage-ceq 'control_empty'){1}else{80}}else{$cpuMs+100}
   if($s.role-ceq 'stages'-and $kind-cne 'control'){
    $layoutIndex=0
    foreach($phase in @('asset_ready','layout_refresh','widget_sync','widget_reservations','layout_refresh','accessibility','display_index','table_specs','table_buffers','card_specs','card_buffers','text_areas','text_prepare','selection_geometry','widget_geometry','image_draws','math_draws','image_batches','caret_geometry','rect_batches','surface_acquire','queue_submit','present')){
     $child=Begin $kind $sample $phase $root.id
     if($phase-ceq 'layout_refresh'){
      $layoutIndex++
      $live=Begin $kind $sample live_refresh $child.id
      if($layoutIndex-eq 1-or $s.refresh_reuse-ceq 'baseline'){foreach($parse in @('parse','scan','blocks','delimiters','projection','caret_stops')){$leaf=Begin $kind $sample $parse $live.id;End $leaf 1000000 10000}}
      $overlay=Begin $kind $sample overlay_build $live.id;foreach($name in @('overlay_match','overlay_splice')){$leaf=Begin $kind $sample $name $overlay.id;End $leaf 2000000 10000};End $overlay 5000000 30000;End $live 14000000 100000
      foreach($name in @('display_copy','buffer_update','caret_map','layout_shape','caret_geometry_refresh','ime_area')){$leaf=Begin $kind $sample $name $child.id;End $leaf 1000000 10000};End $child 22000000 170000
     }elseif($phase-ceq 'widget_reservations'){
      $leaf=Begin $kind $sample reservation_collect $child.id;End $leaf 2000000 10000;$leaf=Begin $kind $sample reservation_commit $child.id;End $leaf 1000000 10000;End $child 4000000 30000
     }else{End $child 1000000 10000}
    }
   }
   End $root ($wallMs*1000000) ($cpuMs*10000)
   if($kind-ceq 'control'){continue};$startup=$kind-ceq 'startup'
   if(-not $startup){$contexts.Add((Context $kind $sample before 0))};$contexts.Add((Context $kind $sample frame ([int](-not $startup))))
   foreach($work in @('anchor_map','anchor_cursor','anchor_runs','map_check','map_endpoint','map_reservation','map_composition','reservation_source','overlay_lookup','refresh_build','reservation_rebuild','reservation_reuse','composition_reuse','refresh_unchanged')){
    $calls=if($s.role-ceq 'total'){0}elseif($work-ceq 'refresh_build'){1}elseif($work-ceq 'reservation_rebuild'){[int]($s.refresh_reuse-ceq 'baseline')}elseif($work-ceq 'reservation_reuse'){[int]($s.refresh_reuse-ceq 'optimized')}elseif($work-cin @('composition_reuse','refresh_unchanged')){0}elseif($work-ceq 'reservation_source'){1}elseif($work-ceq 'overlay_lookup'){2}else{8}
    $units=if($s.role-ceq 'total'){0}elseif($work-ceq 'anchor_cursor'){128}elseif($work-cin @('map_check','map_reservation')){56}elseif($work-ceq 'reservation_source'){$fixture.source_bytes+[int](-not $startup)}elseif($work-ceq 'overlay_lookup'){49}else{0}
    $ns=if($calls-eq 0){0}elseif($work-cin @('refresh_build','reservation_rebuild')){12000000}elseif($work-ceq 'reservation_reuse'){6000000}elseif($work-like 'map_*'){100}else{1000}
    $details.Add([pscustomobject]@{record='work';run_id=$run;kind=$kind;sample=$sample;point='frame';stage=$work;calls=$calls;units=$units;wall_ns=$ns;digest=0;reference_digest=0})
   }
   foreach($point in $(if($startup){@('frame')}else{@('frame','reset')})){
    $edited=-not $startup-and $point-ceq 'frame';$hash=if($edited){'200'}else{'100'}
    $frames.Add([pscustomobject]@{run_id=$run;record=$point;kind=$kind;sample=$sample;source_bytes=($fixture.source_bytes+[int]$edited);source_digest=$(if($edited){$fixture.edit_digest}else{$fixture.source_digest});display_digest=$hash;revision=$(if($startup){0}else{$edit*2+2-[int]$edited});presents=1;projection_current=1;reference_digest=$hash;after_end_ack=1})
    $details.Add([pscustomobject]@{record='mapping';run_id=$run;kind=$kind;sample=$sample;point=$point;stage='anchors';calls=7;units=0;wall_ns=0;digest='123456';reference_digest='123456'})
    if($point-ceq 'reset'){$contexts.Add((Context $kind $sample reset 0))}
   };if(-not $startup){$edit++}
  }
  $pidValue=100+$ordinal;$start=([DateTimeOffset]'2026-12-03T00:00:00Z').AddSeconds($ordinal*10);$creation=$start.AddMilliseconds(10).ToFileTime()
  @{schema=5;preparation='indexed';anchor_layout='optimized';refresh_reuse=$s.refresh_reuse;run_id=$run;fixture=$s.fixture;role=$s.role;samples=$s.samples;warmups=$s.warmups;source_bytes=$fixture.source_bytes;source_digest=$fixture.source_digest;pid=$pidValue;client_pid=$pidValue;window_pid=$pidValue;thread_id=123;process_creation_100ns=[string]$creation;thread_creation_100ns=[string]($creation+1);stopwatch_frequency=1000000000;logical_processors=4;binary_sha256=('A'*64);source_commit=$producer}|ConvertTo-Json|Set-Content (Join-Path $dir metadata.json)
  @{schema=5;preparation='indexed';anchor_layout='optimized';refresh_reuse=$s.refresh_reuse;formal=$true;source_dirty=$false;build_manifest_sha256=$manifestHash;run_id=$run;source_commit=$producer;binary_sha256=('A'*64);features='native-host-profiling';fixture=$s.fixture;role=$s.role;samples=$s.samples;warmups=$s.warmups;started_utc=$start.ToString('o')}|ConvertTo-Json|Set-Content (Join-Path $dir capture.json)
  @{run_id=$run;pid=$pidValue;status='completed';exit_code=0;done=$true;elapsed_ms=4000;process_exit_100ns=[string]($creation+40000000);observed_peak_working_set_bytes=1000000;timeout_seconds=90;shutdown_grace_seconds=5;max_working_set_bytes=1500000000;ui_cpu_100ns=($state.cpu+10000);process_cpu_100ns=($state.cpu+10000);error=''}|ConvertTo-Json|Set-Content (Join-Path $dir process.json)
  $state.rows|Export-Csv (Join-Path $dir native.csv) -NoTypeInformation;$frames|Export-Csv (Join-Path $dir frames.csv) -NoTypeInformation;$contexts|Export-Csv (Join-Path $dir contexts.csv) -NoTypeInformation;$details|Export-Csv (Join-Path $dir preparation.csv) -NoTypeInformation
  $run|Set-Content (Join-Path $dir '.native-profile-run');Copy-Item -LiteralPath $envPath -Destination (Join-Path $dir 'build-manifest.json')
  "[mdedit-ime-lab] wgpu: adapter=SYNTHETIC backend=Dx12 device_type=DiscreteGpu`nselected=Fifo`n[mdedit-native] event loop returned"|Set-Content (Join-Path $dir stderr.log);[IO.File]::WriteAllText((Join-Path $dir stdout.log),'')
  $cohorts.Add([pscustomobject]@{cohort=$s.cohort;fixture=$s.fixture;role=$s.role;preparation='indexed';anchor_layout='optimized';refresh_reuse=$s.refresh_reuse;samples=$s.samples;warmups=$s.warmups;block=$s.block;position=$s.position;run_id=$run;status='completed';accepted=$true;reason=''})
 }
 $cohorts|Export-Csv (Join-Path $Directory cohorts.csv) -NoTypeInformation
 $raw=@(foreach($s in $cohorts){foreach($file in (Get-Phase8RefreshReuseRawFiles)){[pscustomobject]@{cohort=$s.cohort;file=$file;sha256=(Get-FileHash (Join-Path $Directory ($s.cohort+'/'+$file))).Hash}}});$raw|Export-Csv (Join-Path $Directory raw-captures.csv) -NoTypeInformation
 $tools=@{};foreach($file in (Get-Phase8RefreshReuseToolFiles)){$path=Join-Path $Repository $file;$tools[$file]=if(Test-Path $path){(Get-FileHash $path).Hash}else{'0'*64}}
 @{protocol=5;scope='SYNTHETIC ONLY';tool_sha256=$tools;raw_manifest_sha256=(Get-FileHash (Join-Path $Directory raw-captures.csv)).Hash;environment_sha256=$manifestHash}|ConvertTo-Json -Depth 12|Set-Content (Join-Path $Directory validation.json)
}
