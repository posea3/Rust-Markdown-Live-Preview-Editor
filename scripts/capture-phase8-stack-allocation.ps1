#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildDirectory,[Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$CandidateCommit)
$ErrorActionPreference='Stop';. (Join-Path $PSScriptRoot phase8-stack-cpu.ps1)
$null=Get-Phase8StackRuntime candidate $CandidateCommit
if(Test-Path -LiteralPath $Directory){throw 'Allocation comparison needs fresh directory'}
New-Item -ItemType Directory $Directory|Out-Null;$rows=@();$schedule=@(Get-Phase8StackAllocationSchedule)
$schedule|Export-Csv (Join-Path $Directory schedule.csv) -NoTypeInformation
foreach($s in $schedule){
 $row=[pscustomobject]@{sequence=$s.sequence;fixture=$s.fixture;variant=$s.variant;directory=$s.directory;status='started';error=''};$rows+=@($row);$rows|Export-Csv (Join-Path $Directory catalog.csv) -NoTypeInformation
 try{& (Join-Path $PSScriptRoot profile-phase8-stack-cpu.ps1) -Binary (Join-Path $BuildDirectory ($s.variant+'/parse-allocation.exe')) -BuildManifest (Join-Path $BuildDirectory ($s.variant+'/parse-allocation-build.json')) -Directory (Join-Path $Directory $s.directory) -Fixture $s.fixture -Route parse -Policy optimized -Iterations 1 -CandidateCommit $CandidateCommit;$row.status='completed'}catch{$row.status='failed';$row.error=$_.Exception.Message;throw}finally{$rows|Export-Csv (Join-Path $Directory catalog.csv) -NoTypeInformation}
}
'Completed 18-process allocation comparison'
