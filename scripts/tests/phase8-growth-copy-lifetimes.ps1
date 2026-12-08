#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-growth-copy-evidence.ps1)
$rows=@([pscustomobject]@{start='100';end='200'},[pscustomobject]@{start='200';end='300'})
Assert-Phase8GrowthCopySerialLifetimes $rows;$cases=1
foreach($bad in @(@([pscustomobject]@{start='100';end='200'},[pscustomobject]@{start='199';end='300'}),@([pscustomobject]@{start='200';end='100'}),@([pscustomobject]@{start='100';end='100'}),@([pscustomobject]@{start='200';end='300'},[pscustomobject]@{start='100';end='200'}))){
 $failed=$false;try{Assert-Phase8GrowthCopySerialLifetimes $bad}catch{$failed=$true};if(-not $failed){throw 'Overlapping/invalid lifetime accepted'};$cases++
}
"PASS: $cases serial target lifetime cases"
