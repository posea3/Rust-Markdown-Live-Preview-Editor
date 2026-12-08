#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildDirectory,[Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$CandidateCommit,
 [ValidateSet('cpu','controls','diagnostics','native')][string]$Group='cpu',[string]$Profiler='',[int]$StartSequence=1)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-growth-copy.ps1)
$schedule=@(Get-Phase8GrowthCopyAdmittedSchedule $Group $StartSequence)
$null=Get-Phase8GrowthCopyRuntime candidate $CandidateCommit;$root=Assert-Phase8GrowthCopyOutput $repo $Directory
if($Group-ceq 'native'){$null=Assert-Phase8StackProfiler $Profiler}
$lease=Enter-Phase8GrowthCopyCapture $repo
try{
New-Item -ItemType Directory $root|Out-Null;$schedule|Export-Csv (Join-Path $root schedule.csv) -NoTypeInformation;$rows=@()
foreach($s in $schedule){if($s.sequence-lt $StartSequence){continue};$row=[pscustomobject]@{sequence=$s.sequence;fixture=$s.fixture;route=$s.route;cycle=$s.cycle;variant=$s.variant;kind=$s.kind;directory=$s.directory;started_utc=[DateTimeOffset]::UtcNow.ToString('o');status='started';error=''};$rows+=@($row);$rows|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation
 try{
  $manifest=Join-Path $BuildDirectory ($s.variant+'/'+$s.kind+'-build.json')
  if($Group-ceq 'native'){& (Join-Path $PSScriptRoot profile-phase8-growth-native.ps1) -BuildManifest $manifest -Profiler $Profiler -Directory (Join-Path $root $s.directory) -Fixture $s.fixture -Route $s.route -CandidateCommit $CandidateCommit -CaptureLease $lease}
  else{& (Join-Path $PSScriptRoot profile-phase8-growth-copy.ps1) -Binary (Join-Path $BuildDirectory ($s.variant+'/'+$s.kind+'.exe')) -BuildManifest $manifest -Directory (Join-Path $root $s.directory) -Fixture $s.fixture -Route $s.route -Policy optimized -Iterations $s.iterations -CandidateCommit $CandidateCommit -CaptureLease $lease}
  $row.status='completed'
 }catch{$row.status='failed';$row.error=$_.Exception.Message;throw}finally{$rows|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation}
}
"Completed $($rows.Count) growth/copy $Group workloads"
}finally{$lease.Dispose()}
