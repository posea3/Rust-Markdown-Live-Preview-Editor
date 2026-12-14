#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildDirectory,[Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$DiagnosticBaseline,
 [string]$CandidateCommit='',[Parameter(Mandatory)][string]$Group,[int]$StartSequence=1)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-metadata-cpu.ps1)
$lease=Enter-Phase8GrowthCopyCapture $repo
try{
 if(@(git -C $repo status --porcelain -uno).Count){throw 'Metadata cohort requires a clean head'}
 $schedule=@(Get-Phase8MetadataRemainingSchedule $Group $StartSequence)
 $out=Assert-Phase8MetadataOutput $repo $Directory;[IO.Directory]::CreateDirectory($out)|Out-Null
 @(Get-Phase8MetadataSchedule $Group)|Export-Csv -LiteralPath (Join-Path $out prospective.csv) -NoTypeInformation
 $head=(git -C $repo rev-parse HEAD).Trim();$catalog=[Collections.Generic.List[object]]::new()
 $cohort=[ordered]@{schema=1;group=$Group;start_sequence=$StartSequence;controller_commit=$head;diagnostic_baseline=$DiagnosticBaseline;candidate_commit=$CandidateCommit;state='running';attempts=@()}
 try{
  $inputs=$null
  foreach($s in $schedule){
   $dir=Join-Path $out $s.directory;$manifest=Join-Path ([IO.Path]::GetFullPath($BuildDirectory)) ($s.variant+'/'+$s.kind+'-build.json')
   try{
    try{
     Assert-Phase8MetadataAdmission $repo (Join-Path $repo target/phase-08-metadata-cpu/admission) $lease
     if($null-eq$inputs){$inputs=Get-Phase8MetadataCaptureBuilds $repo $BuildDirectory @(Get-Phase8MetadataSchedule $Group) $DiagnosticBaseline $CandidateCommit $lease}
     $b=Assert-Phase8MetadataBuild $repo $manifest $DiagnosticBaseline $CandidateCommit
     Assert-Phase8MetadataSlotBuild $b $s $DiagnosticBaseline $CandidateCommit
     if((Get-FileHash -LiteralPath $manifest).Hash-cne$inputs[($s.variant+'/'+$s.kind)].manifest_sha256){throw 'Metadata live manifest changed after paired preflight'}
    }
    catch{
     Save-Phase8MetadataRejection $repo $dir $manifest $s $head (Get-Phase8MetadataRuntime $s.variant $s.kind $DiagnosticBaseline $CandidateCommit) $_.Exception.Message|Out-Null
     throw
    }
    & (Join-Path $PSScriptRoot profile-phase8-metadata-cpu.ps1) -BuildManifest $manifest -Directory $dir -DiagnosticBaseline $DiagnosticBaseline -CandidateCommit $CandidateCommit -Fixture $s.fixture -Route $s.route -Iterations $s.iterations -CaptureLease $lease -ExpectedVariant $s.variant -ExpectedKind $s.kind -ExpectedManifestSha256 $inputs[($s.variant+'/'+$s.kind)].manifest_sha256
    $catalog.Add([ordered]@{sequence=$s.sequence;directory=$s.directory;status='valid';included=$true;error=''})
   }catch{
    $message=$_.Exception.Message
    $catalog.Add([ordered]@{sequence=$s.sequence;directory=$s.directory;status=$(if(Test-Path -LiteralPath (Join-Path $dir prelaunch.json)){'rejected'}else{'failed'});included=$false;error=$message})
    throw
   }finally{
    $cohort.attempts=$catalog.ToArray();$cohort|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $out cohort.json)
   }
  }
  $cohort.state='complete'
 }catch{$cohort.state='failed';throw}
 finally{$cohort.attempts=$catalog.ToArray();$cohort|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $out cohort.json)}
}finally{$lease.Dispose()}
