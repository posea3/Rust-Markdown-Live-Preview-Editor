#Requires -Version 7.3
param([string]$Directory='')
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-builder-assembly-evidence.ps1)
if(-not $Directory){$Directory=Join-Path $repo docs/performance/2026-12-09-builder-assembly/captures/diagnosis-native/diagnosis-native-01-baseline-mixed-1mb-native-control}
$capture=Get-Content (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
$process=Get-Content (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable
$result=Read-Phase8BuilderAssemblyWorkload $Directory
$n=Read-Phase8BuilderAssemblyNative $Directory $capture $process $result
if($n.tagged_seconds-lt 0.2D-or $n.samples-lt 100-or $n.unresolved_seconds){throw 'Valid diagnosis native proof differs'};$cases=1
foreach($fault in 'coverage','unresolved-limit','module','guid','pid','attach','lifetime','tag'){
 $c=$capture.Clone();$p=$process.Clone()
 switch($fault){coverage{$c.minimum_tagged_seconds=0.1}unresolved-limit{$c.maximum_unresolved_fraction=0.06}module{$c.module_base='1'}guid{$c.pdb_identity='invalid'}pid{$c.pid++}attach{$c.attach_delay_ms=0}lifetime{$p.process_exit_100ns=$p.process_creation_100ns}tag{$c.route='parse'}}
 $failed=$false;try{$null=Read-Phase8BuilderAssemblyNative $Directory $c $p $result}catch{$failed=$true};if(-not $failed){throw "Accepted native $fault"};$cases++
}
"PASS: $cases native coverage/PDB/PID/module/attach/lifetime/tag regressions"
