#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildDirectory,[Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$DiagnosticBaseline,[string]$CandidateCommit='',
 [ValidateSet('diagnosis-requests','diagnosis-cpu','diagnosis-editor','cpu','controls','diagnostics','requests','editor-total','editor-controls','editor-stages')][string]$Group='diagnosis-requests',[int]$StartSequence=1)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-noalloc.ps1)
$schedule=@(Get-Phase8NoallocSchedule $Group)
if($StartSequence-lt 1-or $StartSequence-gt $schedule.Count){throw "StartSequence must be between 1 and $($schedule.Count)"}
$root=Assert-Phase8NoallocOutput $repo $Directory
foreach($s in $schedule){$null=Get-Phase8NoallocRuntime $s.variant $s.kind $DiagnosticBaseline $CandidateCommit}
$lease=Enter-Phase8GrowthCopyCapture $repo
try{
 New-Item -ItemType Directory $root|Out-Null;$schedule|Export-Csv (Join-Path $root schedule.csv) -NoTypeInformation;$rows=@()
 foreach($s in $schedule){if($s.sequence-lt $StartSequence){continue}
  $row=[pscustomobject]@{sequence=$s.sequence;fixture=$s.fixture;route=$s.route;role=$s.role;cycle=$s.cycle;variant=$s.variant;kind=$s.kind;directory=$s.directory;started_utc=[DateTimeOffset]::UtcNow.ToString('o');status='started';error='';rejection_directory=''}
  $rows+=@($row);$rows|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation
  $manifest=Join-Path $BuildDirectory ($s.variant+'/'+$s.kind+'-build.json');$attemptPath=Join-Path $root $s.directory
  try{
   $parameters=@{BuildManifest=$manifest;Directory=$attemptPath;Fixture=$s.fixture;DiagnosticBaseline=$DiagnosticBaseline;CandidateCommit=$CandidateCommit;CaptureLease=$lease}
   if($s.kind-ceq 'native-editor'){
    & (Join-Path $PSScriptRoot profile-phase8-editor-memory.ps1) @parameters -Action $s.route -Role $s.role -Samples $s.iterations -Warmups $s.warmups
   }else{& (Join-Path $PSScriptRoot profile-phase8-noalloc.ps1) @parameters -Route $s.route -Iterations $s.iterations}
   $row.status='completed'
  }catch{
   $row.status='failed';$row.error=$_.Exception.Message
   if(-not(Test-Path -LiteralPath (Join-Path $attemptPath capture.json))){
    $runtime=Get-Phase8NoallocRuntime $s.variant $s.kind $DiagnosticBaseline $CandidateCommit
    $row.rejection_directory='prelaunch-'+$s.sequence+'-'+[guid]::NewGuid().ToString('N')
    $null=Save-Phase8NoallocRejection $repo (Join-Path $root $row.rejection_directory) $manifest $s ((git -C $repo rev-parse HEAD).Trim()) $runtime $row.error
    $row.status='rejected'
   }
   throw
  }finally{$rows|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation}
 }
 "Completed $($rows.Count) noalloc $Group workloads"
}finally{$lease.Dispose()}
