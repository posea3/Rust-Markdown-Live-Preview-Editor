#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildDirectory,[Parameter(Mandatory)][string]$Directory,[string]$CandidateCommit='')
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-stack-cpu.ps1)
$buildRoot=(Resolve-Path -LiteralPath $BuildDirectory).ProviderPath;$root=[IO.Path]::GetFullPath($Directory)
if(Test-Path $root){throw 'ABBA capture needs fresh output'};New-Item -ItemType Directory $root|Out-Null
$schedule=if($CandidateCommit){$null=Get-Phase8StackRuntime candidate $CandidateCommit;@(Get-Phase8StackCpuSchedule -Baseline pr42 -Candidate candidate)}else{@(Get-Phase8StackCpuSchedule)}
$schedule|Export-Csv (Join-Path $root schedule.csv) -NoTypeInformation
$catalog=[Collections.Generic.List[object]]::new()
foreach($entry in $schedule){
 $dir=Join-Path $root $entry.directory;$build=Join-Path $buildRoot ($entry.variant+'/parse-cpu-build.json');$binary=Join-Path $buildRoot ($entry.variant+'/parse-cpu.exe')
 $status='failed';$failure='';$started=[DateTimeOffset]::UtcNow.ToString('o')
 try{& (Join-Path $PSScriptRoot profile-phase8-stack-cpu.ps1) -Binary $binary -BuildManifest $build -Directory $dir -Fixture $entry.fixture -Route parse -Policy $(if($entry.variant-ceq 'pre42'){'baseline'}else{'optimized'}) -Iterations $entry.iterations -CandidateCommit $CandidateCommit;$status='completed'}catch{$failure=$_.Exception.Message}
 $catalog.Add([pscustomobject][ordered]@{sequence=$entry.sequence;cycle=$entry.cycle;fixture=$entry.fixture;variant=$entry.variant;directory=$entry.directory;started_utc=$started;finished_utc=[DateTimeOffset]::UtcNow.ToString('o');status=$status;error=$failure})
 $catalog|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation
 if($status-cne 'completed'){throw "ABBA attempt retained: $failure"}
}
'Completed 24-process ABBA schedule'
