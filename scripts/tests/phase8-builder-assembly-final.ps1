#Requires -Version 7.3
param([ValidateSet('command','sampler','windows','operations','exclusions','relocation')][string]$Case)
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-builder-assembly-evidence.ps1)
$archive=Join-Path $repo docs/performance/2026-12-09-builder-assembly
function Reject([scriptblock]$Work,[string]$Name){$bad=$false;try{& $Work|Out-Null}catch{$bad=$true};if(-not $bad){throw "Accepted final regression $Name"}}
switch($Case){
 command {
  $count=0
  foreach($file in Get-ChildItem (Join-Path $archive builds) -Recurse -Filter '*-build.json'){
   $b=Get-Content $file.FullName -Raw|ConvertFrom-Json -AsHashtable;$lines=[IO.File]::ReadAllLines((Join-Path $file.DirectoryName ($b.kind+'-cargo.jsonl')))
   $null=Get-Phase8BuilderAssemblyArtifact $lines $b.kind $b;$count++
   foreach($fault in 'setting','override','duplicate','release','compiler','package'){
    $bb=Get-Content $file.FullName -Raw|ConvertFrom-Json -AsHashtable;$args=@($bb.cargo_arguments)
    switch($fault){setting{$args=@($args|ForEach-Object {if($_-ceq 'profile.release.codegen-units=16'){'profile.release.codegen-units=32'}else{$_}})}override{$args+=@('--config','profile.release.codegen-units=32')}duplicate{$args+=@('--target',$bb.recipe.target)}release{$args=@($args|Where-Object {$_-cne '--release'})}compiler{$args=@($args|ForEach-Object {if($_.StartsWith('build.rustc=')){'build.rustc="C:/foreign/rustc.exe"'}else{$_}})}package{$args[[Array]::IndexOf($args,'-p')+1]='foreign'}}
    $bb.cargo_arguments=$args;Reject {$null=Get-Phase8BuilderAssemblyArtifact $lines $bb.kind $bb} ($b.kind+'/'+$fault);$count++
   }
  }
  "PASS: $count exact command/recipe/artifact cases"
 }
 sampler {
  foreach($pidValue in 0,12){
   $p=@{pid=$pidValue;process_creation_100ns=$(if($pidValue){'100'}else{'0'})}
   $raw=@{started=$false;exit_available=$false;exit_code=$null;exit_100ns=$null;cleanup_error=''}
   $h=Get-Phase8BuilderAssemblySamplerLifetime $raw $p
   if($h.sampler_pid-ne 0-or $h.sampler_start-ne 0-or $h.sampler_end-ne 0-or $h.sampler_exit_available){throw 'Unstarted sampler invented lifetime'}
   $stamp=[DateTimeOffset]::FromUnixTimeSeconds(1);$tick=$stamp.UtcDateTime.ToFileTimeUtc()
   $history=[pscustomobject]@{group='diagnosis-native';cohort='start-failure';sequence=1;status='failed';included=$false;started_utc=$stamp.ToString('o');pid=$pidValue;start=$(if($pidValue){$tick+10}else{0});end=$(if($pidValue){$tick+20}else{0})}
   foreach($field in $h.PSObject.Properties.Name){$history|Add-Member $field $h.$field}
   Assert-Phase8BuilderAssemblyAttemptHistory @($history)
  }
  $p=@{pid=12;process_creation_100ns='100'}
  $raw=@{started=$true;pid=13;creation_100ns='110';exit_available=$true;exit_code=1;exit_100ns='130';cleanup_error=''}
  $h=Get-Phase8BuilderAssemblySamplerLifetime $raw $p
  if($h.sampler_pid-ne 13-or $h.sampler_end-ne 130){throw 'Closed failed sampler lost identity'}
  foreach($fault in 'started-type','pid','creation','exit','code','prelaunch','invented'){
   $r=$raw.Clone();$pp=$p.Clone()
   switch($fault){started-type{$r.started='true'}pid{$r.pid=0}creation{$r.creation_100ns=$null}exit{$r.exit_available=$false;$r.exit_100ns=$null}code{$r.exit_code=$null}prelaunch{$pp.pid=0;$pp.process_creation_100ns='0'}invented{$r.started=$false}}
   Reject {$null=Get-Phase8BuilderAssemblySamplerLifetime $r $pp} $fault
  }
  'PASS: 12 raw sampler target/start-failure/reconstructed-history/closed-lifetime cases'
 }
 windows {
  $id='a'*32;$ready="READY,1,$id";$end="END,1,$id,1,1,2";$done="DONE,1,$id"
  foreach($lines in @(@($ready,$ready),@($end),@($done),@($ready,$end,$end),@($ready,$end,$done,$ready),@($ready,$end,$done,$done))){
   $state='before-ready';$launches=0;$bad=$false
   try{foreach($line in $lines){$state=Move-Phase8BuilderAssemblyWindow $state $line $id;if($line-ceq $ready){$launches++}}}catch{$bad=$true}
   if(-not $bad-or $launches-gt 1){throw 'Malformed window escaped before sampler launch/ACK'}
  }
  $state='before-ready';foreach($line in $ready,$end,$done){$state=Move-Phase8BuilderAssemblyWindow $state $line $id};if($state-cne 'done'){throw 'Valid window rejected'}
  foreach($guardArguments in @(@(90,0,$false,0),@(1,1500000001,$false,0),@(6,0,$true,1))){Reject {Assert-Phase8BuilderAssemblyGuard @guardArguments} 'guard'}
  Assert-Phase8BuilderAssemblyGuard 89.9 1500000000 $false 0
  'PASS: 11 one-window/instant-output deadline/memory/shutdown cases'
 }
 operations {
  $d=Join-Path $archive captures/diagnosis-requests/diagnosis-requests-03-baseline-mixed-1mb
  $c=Get-Content (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$p=Get-Content (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable
  $cpu=@(Import-Csv (Join-Path $d cpu.csv));$lines=[IO.File]::ReadAllLines((Join-Path $d stdout.log))
  $null=Read-Phase8BuilderAssemblyProtocol $lines $c $cpu $p
  foreach($fault in 'finish','shallow-deep','events'){
   $ll=@($lines)
   switch($fault){finish{$r=$ll[8]-split ',';$r[4]=([long]$r[4]-1).ToString();$ll[8]=$r-join ',';$r=$ll[10]-split ',';$r[4]=([long]$r[4]-1).ToString();$ll[10]=$r-join ','}shallow-deep{$r=$ll[6]-split ',';$r[4]=([long]$r[4]-1).ToString();$ll[6]=$r-join ',';$r=$ll[7]-split ',';$r[4]='1';$ll[7]=$r-join ','}events{$r=$ll[0]-split ',';$r[14]=([ulong]$r[14]-1).ToString();$ll[0]=$r-join ','}}
   Reject {$null=Read-Phase8BuilderAssemblyProtocol $ll $c $cpu $p} $fault
  }
  'PASS: 4 independent fixture event/depth/finish operation cases'
 }
 exclusions {
  $catalog=@(Import-Csv (Join-Path $archive captures/cpu/catalog.csv));$old=$catalog[0]
  $decisions=@(@{cohort='first';scheduled_directory=$old.directory;reason='operator excluded noisy process'})
  $a=Get-Phase8BuilderAssemblyArchiveDecision 'first' $old $decisions
  $b=Get-Phase8BuilderAssemblyArchiveDecision 'retry' $old $decisions
  if($a.interpreted-or $a.exclusion_reason-cne $decisions[0].reason-or -not $b.interpreted){throw 'Archive lost exclusion/replacement'}
  $selected=@{};$resources=[Collections.Generic.List[object]]::new()
  Add-Phase8BuilderAssemblyGateResult cpu $old $a @{value='excluded'} $selected $resources
  Add-Phase8BuilderAssemblyGateResult cpu $old $b @{value='replacement'} $selected $resources
  Add-Phase8BuilderAssemblyGateResult diagnostics $old $a @{value='excluded'} $selected $resources
  Add-Phase8BuilderAssemblyGateResult diagnostics $old $b @{value='replacement'} $selected $resources
  if($selected.Count-ne 1-or $selected[$old.directory].value-cne 'replacement'-or $resources.Count-ne 1){throw 'Excluded completion entered preliminary CPU/resource verdict'}
  foreach($fault in 'empty','duplicate','failed'){$dd=@($decisions|ForEach-Object {$_.Clone()});$cc=$old.PSObject.Copy();switch($fault){empty{$dd[0].reason=' '}duplicate{$dd+=@($dd[0])}failed{$cc.status='failed'}};Reject {$null=Get-Phase8BuilderAssemblyArchiveDecision 'first' $cc $dd} $fault}
  'PASS: 5 archive decision/replacement/preliminary-gate cases'
 }
 relocation {
  $d=Join-Path $archive captures/diagnosis-native/diagnosis-native-01-baseline-mixed-1mb-native-control
  Invoke-Phase8DiagnosticScratch $repo (Join-Path $repo target/phase-08-builder-assembly/relocated-failure) {param($scratch)
   $source=Join-Path $scratch collection;$moved=Join-Path $scratch archive
   try{
   foreach($dir in $source,$moved){New-Item -ItemType Directory $dir|Out-Null;foreach($f in Get-ChildItem -LiteralPath $d -File|Where-Object Name -CNE profile.sleepy){Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $dir $f.Name)}}
   $c=Get-Content (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable;$p=Get-Content (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable;$c.validation_directory=$source
   $original='';try{$null=Read-Phase8BuilderAssemblyValidation $source $c $p}catch{$original=$_.Exception.Message};if(-not $original.Contains($source)){throw 'Expected path-dependent collection IO error'}
   $v=@{valid=$false;run_id=$c.run_id;error=$original}
   Assert-Phase8BuilderAssemblyFailedVerification $moved $c $p $v $original
   $v.failure_identity=Get-Phase8BuilderAssemblyFailureIdentity $original $source
   Assert-Phase8BuilderAssemblyFailedVerification $moved $c $p $v $original
   $v.failure_identity+='different';Reject {Assert-Phase8BuilderAssemblyFailedVerification $moved $c $p $v $original} 'failure identity'
   $v.Remove('failure_identity');Reject {Assert-Phase8BuilderAssemblyFailedVerification $moved $c $p $v ($original+' changed')} 'original error'
   }finally{
    foreach($dir in $source,$moved){if(Test-Path -LiteralPath $dir){if((Split-Path ([IO.Path]::GetFullPath($dir)) -Parent)-cne $scratch){throw 'Relocation cleanup escaped owned child'};foreach($file in Get-ChildItem -LiteralPath $dir -Force){if($file.PSIsContainer-or ($file.Attributes-band [IO.FileAttributes]::ReparsePoint)){throw 'Relocation cleanup unexpected child'};Remove-Item -LiteralPath $file.FullName -Force};Remove-Item -LiteralPath $dir}}
   }
  }
  'PASS: 4 relocated IO/stable member/original error cases'
 }
}
