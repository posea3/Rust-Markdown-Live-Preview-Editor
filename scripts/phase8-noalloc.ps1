#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-leaf-string.ps1)
. (Join-Path $PSScriptRoot phase8-noalloc-allocation.ps1)
function Assert-Phase8NoallocOutput {param([string]$Repository,[string]$Directory)
 $repo=[IO.Path]::GetFullPath($Repository);$p=Assert-Phase8DiagnosticScratchRoot $repo $Directory;$own=Join-Path $repo target/phase-08-noalloc-editor
 if(-not $p.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))-or (Test-Path -LiteralPath $p)){throw 'Noalloc output requires fresh owned scratch'};$p
}
function Get-Phase8NoallocFeatures {param([string]$Kind)
 if($Kind-cnotin @('cpu','parse-allocation','constructor-growth','child-requests')){throw 'Noalloc headless kind differs'}
 Get-Phase8LeafStringFeatures $Kind
}
function Get-Phase8NoallocExample {param([string]$Kind) $null=Get-Phase8NoallocFeatures $Kind;Get-Phase8LeafStringExample $Kind}
function Get-Phase8NoallocOverlays {param([string]$Kind) $null=Get-Phase8NoallocFeatures $Kind;@()}
function Get-Phase8NoallocRuntime {param([string]$Variant,[string]$Kind,[string]$DiagnosticBaseline,[string]$Candidate)
 if($Kind-ceq 'native-editor'){Get-Phase8ConsumerRuntime $Variant cpu $DiagnosticBaseline $Candidate}else{$null=Get-Phase8NoallocFeatures $Kind;Get-Phase8LeafStringRuntime $Variant $Kind $DiagnosticBaseline $Candidate}
}
function Get-Phase8NoallocCargoArguments {param($Recipe,[string]$Kind,[string]$ManifestPath,[string]$TargetDirectory)
 $null=Get-Phase8NoallocFeatures $Kind;Get-Phase8LeafStringCargoArguments $Recipe $Kind $ManifestPath $TargetDirectory
}
function Get-Phase8NoallocArtifact {param([string[]]$Lines,[string]$Kind,$Build)
 $null=Get-Phase8NoallocFeatures $Kind;Get-Phase8LeafStringArtifact $Lines $Kind $Build
}
function Assert-Phase8NoallocBuild {param([string]$Repository,[string]$Manifest,[string]$DiagnosticBaseline,[string]$Candidate)
 $b=Get-Content -LiteralPath $Manifest -Raw|ConvertFrom-Json -AsHashtable;$null=Get-Phase8NoallocFeatures $b.kind
 Assert-Phase8LeafStringBuild $Repository $Manifest $DiagnosticBaseline $Candidate
}
function Move-Phase8NoallocWindow {param([string]$State,[string]$Line,[string]$RunId) Move-Phase8LeafStringWindow $State $Line $RunId}
function Assert-Phase8NoallocGuard {param([double]$Elapsed,[long]$Peak,[bool]$Done,[double]$DoneAt) Assert-Phase8LeafStringGuard $Elapsed $Peak $Done $DoneAt}
function Get-Phase8NoallocFailureIdentity {param([string]$Message,[string]$Directory) Get-Phase8LeafStringFailureIdentity $Message $Directory}
function Read-Phase8NoallocWorkload {param([string]$Directory)
 $c=Get-Content -LiteralPath (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
 if($c.kind-cne 'parse-allocation'){return Read-Phase8LeafStringWorkload $Directory}
 $p=Get-Content -LiteralPath (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable
 if($p.exit_available-isnot [bool]-or -not $p.exit_available-or $p.stderr_complete-isnot [bool]-or -not $p.stderr_complete-or [string]$p.cleanup_error-or [IO.File]::ReadAllText((Join-Path $Directory stderr.log)).Length){throw 'Noalloc allocation cleanup/stderr differs'}
 $r=Read-Phase8NoallocPayload ([IO.File]::ReadAllLines((Join-Path $Directory stdout.log))) $c @(Import-Csv (Join-Path $Directory cpu.csv)) $p
 $r|Add-Member event_proof $null;$r|Add-Member variant $c.variant;$r
}
function Save-Phase8NoallocRejection {param([string]$Repository,[string]$Directory,[string]$BuildManifest,$Schedule,[string]$Controller,[string]$Runtime,[string]$ErrorText)
 $out=Assert-Phase8NoallocOutput $Repository $Directory;New-Item -ItemType Directory $out|Out-Null
 $exists=Test-Path -LiteralPath $BuildManifest -PathType Leaf;$hash=''
 if($exists){$bytes=[IO.File]::ReadAllBytes($BuildManifest);[IO.File]::WriteAllBytes((Join-Path $out rejected-build.json),$bytes);$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))}
 $r=[ordered]@{schema=1;status='rejected';run_id=[guid]::NewGuid().ToString('N');controller_commit=$Controller;source_commit=$Runtime;sequence=$Schedule.sequence;fixture=$Schedule.fixture;route=$Schedule.route;role=$Schedule.role;variant=$Schedule.variant;kind=$Schedule.kind;iterations=$Schedule.iterations;build_manifest=$BuildManifest;manifest_available=[bool]$exists;manifest_sha256=$hash;error=$ErrorText}
 $r|ConvertTo-Json -Depth 5|Set-Content (Join-Path $out prelaunch.json);$r
}
function Get-Phase8NoallocSchedule {param([ValidateSet('diagnosis-requests','diagnosis-cpu','diagnosis-editor','cpu','controls','diagnostics','requests','editor-total','editor-controls','editor-stages')][string]$Group)
 if($Group-cnotin @('diagnosis-requests','diagnosis-cpu','diagnosis-editor','cpu','controls','diagnostics','requests','editor-total','editor-controls','editor-stages')){throw 'Noalloc schedule group differs'}
 if($Group-cin @('cpu','controls','diagnostics','requests','diagnosis-requests')){
  foreach($row in Get-Phase8LeafStringSchedule $Group){$row|Add-Member role headless -PassThru};return
 }
 $seq=0
 if($Group-ceq 'diagnosis-cpu'){
  foreach($f in 'mixed-1mb','mixed-10mb'){foreach($route in 'parse','constructor'){$seq++;[pscustomobject][ordered]@{sequence=$seq;fixture=$f;route=$route;role='headless';cycle=0;variant='baseline';kind='cpu';iterations=$(if($route-ceq 'parse'){16}else{32});warmups=1;directory=('diagnosis-cpu-{0:d2}-baseline-{1}-{2}'-f $seq,$f,$route)}}};return
 }
 $fixtures=if($Group-ceq 'editor-controls'){@('mixed-10kb','mixed-100kb')}else{@('mixed-1mb')}
 foreach($f in $fixtures){foreach($action in 'edit','selection'){
  $roles=if($Group-ceq 'diagnosis-editor'){@('total','stages')}elseif($Group-ceq 'editor-stages'){@('stages')}else{@('total')}
  $cycles=if($Group-ceq 'editor-total'){@(1,2,3)}else{@(0)}
  $variants=if($Group-ceq 'diagnosis-editor'){@('baseline')}elseif($Group-ceq 'editor-total'){@('baseline','candidate','candidate','baseline')}else{@('baseline','candidate')}
  foreach($role in $roles){foreach($cycle in $cycles){foreach($v in $variants){
   $seq++;$small=$Group-ceq 'editor-controls'
   [pscustomobject][ordered]@{sequence=$seq;fixture=$f;route=$action;role=$role;cycle=$cycle;variant=$v;kind='native-editor';iterations=$(if($small){3}else{1});warmups=$(if($small){1}else{0});directory=('{0}-{1:d2}-{2}-{3}-{4}-{5}'-f $Group,$seq,$v,$f,$action,$role)}
  }}}
 }}
}
