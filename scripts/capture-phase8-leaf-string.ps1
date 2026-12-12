#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildDirectory,[Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$DiagnosticBaseline,[string]$CandidateCommit='',
 [ValidateSet('diagnosis-native','diagnosis-requests','diagnosis-leaf-cpu','leaf-cpu','native','cpu','controls','diagnostics','requests')][string]$Group='diagnosis-native',[int]$StartSequence=1,[string]$Profiler='')
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;. (Join-Path $PSScriptRoot phase8-leaf-string.ps1)
$schedule=@(Get-Phase8LeafStringSchedule $Group)
if($StartSequence-lt 1-or $StartSequence-gt $schedule.Count){throw "StartSequence must be between 1 and $($schedule.Count)"}
$root=Assert-Phase8LeafStringOutput $repo $Directory
foreach($s in $schedule){$null=Get-Phase8LeafStringRuntime $s.variant $s.kind $DiagnosticBaseline $CandidateCommit}
$lease=Enter-Phase8GrowthCopyCapture $repo
try{
 New-Item -ItemType Directory $root|Out-Null;$schedule|Export-Csv (Join-Path $root schedule.csv) -NoTypeInformation;$rows=@()
 foreach($s in $schedule){if($s.sequence-lt $StartSequence){continue}
  $row=[pscustomobject]@{sequence=$s.sequence;fixture=$s.fixture;route=$s.route;cycle=$s.cycle;variant=$s.variant;kind=$s.kind;directory=$s.directory;started_utc=[DateTimeOffset]::UtcNow.ToString('o');status='started';error='';rejection_directory=''};$rows+=@($row);$rows|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation
  try{$script=if($s.kind-cin @('native','native-control')){'profile-phase8-leaf-string-native.ps1'}else{'profile-phase8-leaf-string.ps1'};$extra=if($s.kind-cin @('native','native-control')){@{Profiler=$Profiler}}else{@{}};& (Join-Path $PSScriptRoot $script) @extra -BuildManifest (Join-Path $BuildDirectory ($s.variant+'/'+$s.kind+'-build.json')) -Directory (Join-Path $root $s.directory) -Fixture $s.fixture -Route $s.route -Iterations $s.iterations -DiagnosticBaseline $DiagnosticBaseline -CandidateCommit $CandidateCommit -CaptureLease $lease;$row.status='completed'}catch{$row.status='failed';$row.error=$_.Exception.Message;$attemptPath=Join-Path $root $s.directory;if(-not (Test-Path (Join-Path $attemptPath capture.json))){$runtime=Get-Phase8LeafStringRuntime $s.variant $s.kind $DiagnosticBaseline $CandidateCommit;$row.rejection_directory=('prelaunch-'+$s.sequence+'-'+[guid]::NewGuid().ToString('N'));$rejectionPath=Join-Path $root $row.rejection_directory;$null=Save-Phase8LeafStringRejection $repo $rejectionPath (Join-Path $BuildDirectory ($s.variant+'/'+$s.kind+'-build.json')) $s ((git -C $repo rev-parse HEAD).Trim()) $runtime $row.error;$row.status='rejected'};throw}finally{$rows|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation}
 }
 "Completed $($rows.Count) assembly $Group workloads"
}finally{$lease.Dispose()}
