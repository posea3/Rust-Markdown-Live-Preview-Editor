#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-evidence.ps1)
$rows=@(foreach($f in 'mixed-1mb','mixed-10mb'){foreach($r in 'parse','constructor'){foreach($v in 'pre42','pr42'){[pscustomobject]@{fixture=$f;route=$r;variant=$v}}}})
Assert-Phase8StackNativeCoverage $rows;$cases=1
foreach($fault in 'missing','duplicate','foreign'){$bad=($rows|ConvertTo-Json)|ConvertFrom-Json;switch($fault){missing{$bad=$bad[0..6]}duplicate{$bad[7]=$bad[0]}foreign{$bad[7].variant='other'}};$failed=$false;try{Assert-Phase8StackNativeCoverage $bad}catch{$failed=$true};if(-not $failed){throw "Accepted $fault"};$cases++}
"PASS: $cases native matrix coverage cases"
