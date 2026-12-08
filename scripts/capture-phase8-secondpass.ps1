#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildDirectory,[Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$DiagnosticBaseline,
 [string]$CandidateCommit='',[ValidateSet('diagnosis-access','diagnosis-native','cpu','events','controls','diagnostics','access','native')][string]$Group='cpu',
 [string]$Profiler='',[int]$StartSequence=1)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-secondpass.ps1)
$schedule=@(Get-Phase8SecondpassAdmittedSchedule $Group $StartSequence);$root=Assert-Phase8SecondpassOutput $repo $Directory
foreach($s in $schedule){$null=Get-Phase8SecondpassRuntime $s.variant $s.kind $DiagnosticBaseline $CandidateCommit}
$native=$Group-cin @('native','diagnosis-native');if($native){$null=Assert-Phase8StackProfiler $Profiler}
$lease=Enter-Phase8GrowthCopyCapture $repo
try{
 New-Item -ItemType Directory $root|Out-Null;$schedule|Export-Csv (Join-Path $root schedule.csv) -NoTypeInformation;$rows=@()
 foreach($s in $schedule){
  if($s.sequence-lt $StartSequence){continue}
  $row=[pscustomobject]@{sequence=$s.sequence;fixture=$s.fixture;route=$s.route;cycle=$s.cycle;variant=$s.variant;kind=$s.kind;directory=$s.directory;started_utc=[DateTimeOffset]::UtcNow.ToString('o');status='started';error=''};$rows+=@($row);$rows|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation
  try{& (Join-Path $PSScriptRoot profile-phase8-secondpass.ps1) -BuildManifest (Join-Path $BuildDirectory ($s.variant+'/'+$s.kind+'-build.json')) -Directory (Join-Path $root $s.directory) -Fixture $s.fixture -Route $s.route -Iterations $s.iterations -Native:$native -Profiler $Profiler -DiagnosticBaseline $DiagnosticBaseline -CandidateCommit $CandidateCommit -CaptureLease $lease;$row.status='completed'}
  catch{$row.status='failed';$row.error=$_.Exception.Message;throw}
  finally{$rows|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation}
 }
 "Completed $($rows.Count) second-pass $Group workloads"
}finally{$lease.Dispose()}
