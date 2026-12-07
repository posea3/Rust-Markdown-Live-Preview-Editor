#Requires -Version 7.3
param([string]$ScratchRoot='target/phase-08-edit-source-costs')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo scripts/phase8-edit-costs-provenance.ps1
if(Test-Path -LiteralPath $helper){. $helper}
. (Join-Path $repo scripts/phase8-evidence-identities.ps1)
$cases=0
foreach($kind in @('cpu','allocation')){
 $features=if($kind-ceq 'cpu'){@('edit-cost-profiling')}else{@('allocation-profiling','edit-cost-allocation-profiling','edit-cost-profiling')}
 $path=[IO.Path]::GetFullPath((Join-Path $repo ('target/model-'+$kind+'.exe')))
 $row=@{reason='compiler-artifact';target=@{name='mdedit-ime-lab';kind=@('bin')};executable=$path;profile=@{opt_level='3';debug_assertions=$false;test=$false};features=$features}
 $finished=@{reason='build-finished';success=$true}|ConvertTo-Json -Compress
 if((Get-Phase8EditCostArtifact -Lines @(($row|ConvertTo-Json -Depth 6 -Compress),$finished) -Measurement $kind)-cne $path){throw 'Edit-cost artifact selection differs'};$cases++
 $windows=($row|ConvertTo-Json -Depth 6)|ConvertFrom-Json -AsHashtable;$windows.executable='C:\frozen\host.exe'
 if((Get-Phase8EditCostArtifact -Lines @(($windows|ConvertTo-Json -Depth 6 -Compress),$finished) -Measurement $kind)-cne 'C:\frozen\host.exe'){throw 'Portable captured Windows artifact differs'};$cases++
 foreach($fault in @('missing','duplicate','relative','debug','test','feature','extra-feature','unfinished','failed','trailing','duplicate-finish','early-finish')){
  $bad=($row|ConvertTo-Json -Depth 6)|ConvertFrom-Json -AsHashtable
  switch($fault){relative{$bad.executable='relative.exe'}debug{$bad.profile.opt_level='0'}test{$bad.profile.test=$true}feature{$bad.features=@('native-host-profiling')}extra-feature{$bad.features=@($bad.features)+@('projection-profiling')}}
  $lines=@(($bad|ConvertTo-Json -Depth 6 -Compress),$finished);if($fault-ceq 'missing'){$lines=@($finished)};if($fault-ceq 'duplicate'){$lines=@($lines[0],$lines[0],$finished)}
  switch($fault){unfinished{$lines=@($lines[0])}failed{$lines[1]='{"reason":"build-finished","success":false}'}trailing{$lines+= '{"reason":"compiler-message"}'}duplicate-finish{$lines+= $finished}early-finish{$lines=@($finished,$lines[0])}}
  $failure=$null;try{Get-Phase8EditCostArtifact -Lines $lines -Measurement $kind|Out-Null}catch{$failure=$_.Exception.Message}
  if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Artifact mutation accepted: $kind/$fault"};$cases++
 }
}
# Synthetic binary bytes exercise binding only; this is not a runnable build or
# performance evidence. The source handshake is a genuine committed producer.
$producer='86f84d0fa4539f970e0b5942975085418a63e4dc'
$paths=@(git -C $repo ls-tree -r --name-only $producer -- Cargo.toml rust-toolchain.toml .cargo crates examples/ime-lab vendor/pulldown-cmark vendor/winit scripts/build-phase8-edit-costs.ps1 scripts/profile-phase8-edit-costs.ps1 scripts/phase8-edit-costs.ps1 scripts/phase8-edit-costs-provenance.ps1 scripts/tests/phase8-edit-costs.ps1 scripts/tests/phase8-edit-costs-provenance.ps1 |Sort-Object)
# Frozen literal pins were independently obtained with git show per blob;
# production uses a tar archive. Do not regenerate from the code under test.
$hashes=Get-Content (Join-Path $PSScriptRoot fixtures/edit-costs-source-86f84.json) -Raw|ConvertFrom-Json -AsHashtable
if($hashes['Cargo.toml']-cne 'A1A58F23F710FD05E3C4DDE140F60C634E0EF55AD01F49C8698147242254ED6C'){throw 'Literal source fixture differs'}
$root=Join-Path $repo ($ScratchRoot+'/provenance-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $root|Out-Null
$binary=Join-Path $root synthetic.bin;[IO.File]::WriteAllBytes($binary,[byte[]]@(1,2,3))
$build=@{schema=1;protocol=1;source_commit=$producer;source_sha256=$hashes;measurement='cpu';features='edit-cost-profiling';binary_sha256=(Get-FileHash $binary).Hash;lock_sha256=('B'*64);recipe_sha256=('C'*64)}
$manifest=Join-Path $root build.json;$build|ConvertTo-Json -Depth 8|Set-Content $manifest
$verified=Read-Phase8EditCostBuild -Manifest $manifest -Binary $binary -Repository $repo -Measurement cpu
if($verified.source_commit-cne $producer-or $verified.source_sha256.Count-ne $paths.Count){throw 'Genuine producer identity changed'};$cases++
foreach($fault in @('binary','kind','feature','source-pin','source-missing','source-extra','legacy-producer','protocol','lock')){
 $bad=($build|ConvertTo-Json -Depth 8)|ConvertFrom-Json -AsHashtable
 switch($fault){
  binary{$bad.binary_sha256='0'*64}kind{$bad.measurement='allocation'}feature{$bad.features='native-host-profiling'}source-pin{$bad.source_sha256['Cargo.toml']='0'*64}
  source-missing{$bad.source_sha256.Remove('Cargo.toml')}source-extra{$bad.source_sha256['../Cargo.toml']='0'*64}legacy-producer{$bad.source_commit='23a3e2bcd5fe0de47c66b4eaabf87d7fe3af8fa6'}protocol{$bad.protocol=6}lock{$bad.lock_sha256='bad'}
 }
 $bad|ConvertTo-Json -Depth 8|Set-Content $manifest
 $failure=$null;try{Read-Phase8EditCostBuild -Manifest $manifest -Binary $binary -Repository $repo -Measurement cpu|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Frozen build mutation accepted: $fault"};$cases++
}
Write-Output "PASS: $cases edit-cost artifact/frozen producer provenance cases"
