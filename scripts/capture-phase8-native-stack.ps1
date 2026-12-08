#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildDirectory,[Parameter(Mandatory)][string]$Profiler,[Parameter(Mandatory)][string]$Directory,[ValidateRange(1,8)][int]$StartSequence=1)
$ErrorActionPreference='Stop';$rows=@();$sequence=0;$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-stack-cpu.ps1)
$Directory=Assert-Phase8StackOutput $repo $Directory
$null=Assert-Phase8StackProfiler $Profiler
New-Item -ItemType Directory $Directory|Out-Null
$schedule=@(foreach($fixture in 'mixed-1mb','mixed-10mb'){foreach($route in 'parse','constructor'){foreach($variant in 'pre42','pr42'){
 $sequence++;[pscustomobject]@{sequence=$sequence;fixture=$fixture;route=$route;variant=$variant;directory="$sequence-$variant-$fixture-$route";iterations=64;warmups=1;sample_seconds=3;minimum_samples=100;minimum_tagged_seconds=0.2;maximum_unresolved_fraction=0.05}
}}})
$schedule|Export-Csv (Join-Path $Directory schedule.csv) -NoTypeInformation
foreach($s in $schedule){
 if($s.sequence-lt $StartSequence){continue}
 $row=[ordered]@{sequence=$s.sequence;fixture=$s.fixture;route=$s.route;variant=$s.variant;directory=$s.directory;started_utc=[DateTimeOffset]::UtcNow.ToString('o');status='started';error=''};$rows+=@([pscustomobject]$row);$rows|Export-Csv (Join-Path $Directory catalog.csv) -NoTypeInformation
 try{& (Join-Path $PSScriptRoot profile-phase8-native-stack.ps1) -BuildManifest (Join-Path $BuildDirectory ($s.variant+'/symbol-'+$s.route+'-build.json')) -Profiler $Profiler -Directory (Join-Path $Directory $s.directory) -Fixture $s.fixture -Route $s.route;$rows[-1].status='completed'}catch{$rows[-1].status='failed';$rows[-1].error=$_.Exception.Message;throw}finally{$rows|Export-Csv (Join-Path $Directory catalog.csv) -NoTypeInformation}
}
"Completed $($rows.Count) native stack profiles (schedule $StartSequence..8)"
