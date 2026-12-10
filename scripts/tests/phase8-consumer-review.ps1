#Requires -Version 7.3
param([ValidateSet('chronology','rejection','artifact')][string]$Case)
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-consumer-evidence.ps1)
switch($Case){
 chronology{
  $rows=@([pscustomobject]@{group='diagnosis';start='100';end='200'},[pscustomobject]@{group='cpu';start='300';end='400'},[pscustomobject]@{group='cpu';start='500';end='600'})
  Assert-Phase8ConsumerChronology $rows
  foreach($fault in 'swapped','failed-overlap','excluded-overlap','group'){
   $r=@($rows|ForEach-Object {$_.PSObject.Copy()})
   switch($fault){swapped{$r=@($r[0],$r[2],$r[1])}'failed-overlap'{$r=@($r[0],[pscustomobject]@{group='cpu';status='failed';start='150';end='250'},$r[1],$r[2])}'excluded-overlap'{$r=@($r[0],[pscustomobject]@{group='cpu';interpreted=$false;start='150';end='250'},$r[1],$r[2])}group{$r[0].group='stages'}}
   $bad=$false;try{Assert-Phase8ConsumerChronology $r}catch{$bad=$true};if(-not $bad){throw "Accepted chronology $fault"}
  };'PASS: 5 schedule-associated/all-attempt chronology cases'
 }
 rejection{
  $root=Join-Path $repo ('target/phase-08-consumer-build-drop/rejection-test-'+[guid]::NewGuid().ToString('N'));$s=@(Get-Phase8ConsumerSchedule stages)[0];$controller=(git -C $repo rev-parse HEAD).Trim()
  $r=Save-Phase8ConsumerRejection $repo $root (Join-Path $root missing-build.json) $s $controller ('a'*40) 'manifest missing'
  Assert-Phase8ConsumerRejection $r $s $controller 'manifest missing' $root
  if(Test-Path (Join-Path $root capture.json)){throw 'Prelaunch rejection invented child capture'}
  # A rejected first occurrence can be followed by a successful suffix starting1.
  $cat=[pscustomobject]@{sequence=1;fixture=$s.fixture;route=$s.route;cycle=$s.cycle;variant=$s.variant;kind=$s.kind;directory=$s.directory;status='rejected';error='manifest missing'}
  $a=@{scheduled_directory=$s.directory;status='rejected';error='manifest missing'}
  $x=@(Resolve-Phase8ConsumerCohort stages failed @($cat) @($a));if($x.Count-ne 1-or $x[0].interpreted){throw 'Rejected row acquired measurement'}
  $cat2=@();$a2=@()
  foreach($item in Get-Phase8ConsumerSchedule stages){
   $cat2+=@([pscustomobject]@{sequence=$item.sequence;fixture=$item.fixture;route=$item.route;cycle=$item.cycle;variant=$item.variant;kind=$item.kind;directory=$item.directory;status='completed';error=''})
   $a2+=@(@{scheduled_directory=$item.directory;status='completed';error=''})
  }
  $retry=@(Resolve-Phase8ConsumerCohort stages complete $cat2 $a2)
  if($retry.Count-ne 48-or @($retry|Where-Object {-not $_.interpreted}).Count){throw 'Successful full retry suffix lost work'}
  foreach($file in Get-ChildItem $root -File){Remove-Item -LiteralPath $file.FullName};Remove-Item -LiteralPath $root
  'PASS: prelaunch rejection without capture and successful retry prefix'
 }
 artifact{
  $d=Join-Path $repo docs/performance/2026-12-09-consumer-build-drop/builds/comparison/baseline
  $b=Get-Content (Join-Path $d consumer-build.json) -Raw|ConvertFrom-Json -AsHashtable
  $lines=[IO.File]::ReadAllLines((Join-Path $d consumer-cargo.jsonl));$null=Get-Phase8ConsumerArtifact $lines consumer $b
  foreach($fault in 'foreign','executable'){
   $rows=@($lines|ForEach-Object {$_|ConvertFrom-Json -AsHashtable})
   foreach($r in $rows|Where-Object {$_.target.name-cin @('consumer_cpu','mdedit_markdown')}){
    if($fault-ceq 'foreign'){$r.package_id='path+file:///C:/foreign/crates/mdedit-markdown#0.1.0';$r.target.src_path='C:/foreign/crates/mdedit-markdown/'+$(if($r.target.name-ceq 'consumer_cpu'){'examples/consumer_cpu.rs'}else{'src/lib.rs'})}
    elseif($r.target.name-ceq 'consumer_cpu'){$r.executable='C:/foreign/consumer_cpu.exe'}
   }
   $bad=$false;try{$null=Get-Phase8ConsumerArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 20 -Compress}) consumer $b}catch{$bad=$true};if(-not $bad){throw "Accepted original artifact $fault"}
  };'PASS: original checkout/package/source and target-dir artifact binding'
 }
}
