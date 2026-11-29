#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$root=Join-Path $repo ('target/init-extraction-tests-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $root | Out-Null
$script=Join-Path $repo 'scripts/extract-phase8-init-allocations.ps1'
$cases=0
function Fixture($name,$log,$status='completed',$complete='True') {
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 "fixture,status`nf,$status`n"|Set-Content (Join-Path $dir 'processes.csv') -NoNewline
 "kind,stage,items`nmeta-setup,allocation_detail,1`n"|Set-Content (Join-Path $dir 'f.csv') -NoNewline
 "fixture,kind,sample,phase,call,stage,complete,allocations,deallocations,reallocations,bytes_allocated,bytes_deallocated,bytes_reallocated`nf,sample,1,edit,1,parser_init,$complete,4,1,2,100,20,-8`n"|Set-Content (Join-Path $dir 'allocation-parse.csv') -NoNewline
 [IO.File]::WriteAllText((Join-Path $dir 'f.stages.log'),$log)
 return $dir
}
function Run($dir,$fails=$false) {
 $failed=$false;try{& $script -Directory $dir|Out-Null}catch{$failed=$true}
 if($failed-ne $fails){throw "Unexpected outcome: $dir failed=$failed expected=$fails"}
 $script:cases++
}
$valid=@'
alloc-begin,1,streaming
init-metric,1,tree_nodes,1,0,2,80,0,-8
init-metric,1,tree_spine,1,0,0,8,0,0
init-metric,1,storage_vectors,1,0,0,8,0,0
init-metric,1,other,1,1,0,4,20,0
init-metric,1,total,4,1,2,100,20,-8
init-shape,1,20,48,2,4,4,0,0,0,0
init-end,1,complete
alloc-end,1,complete
'@+"`n"
$dir=Fixture 'complete' $valid;Run $dir
$rows=@(Import-Csv (Join-Path $dir 'init-allocations.csv'))
if($rows.Count-ne 5-or @($rows|Where-Object complete -ne 'True').Count-or $rows[0].bytes_reallocated-ne '-8'){throw 'Completed/signed values lost'}
if(@(Import-Csv (Join-Path $dir 'init-summary.csv')).Count-ne 30){throw 'Summary membership changed'}
Run (Fixture 'counter-sum' ($valid.Replace('tree_spine,1,0,0,8','tree_spine,2,0,0,8'))) $true
Run (Fixture 'parent-total' ($valid.Replace('other,1,1,0,4','other,1,1,0,5').Replace('total,4,1,2,100','total,4,1,2,101'))) $true
Run (Fixture 'orphan' ($valid.Replace(',1,',',2,'))) $true
Run (Fixture 'duplicate' ($valid+$valid)) $true
Run (Fixture 'reorder' ($valid.Replace('tree_nodes','TEMP').Replace('tree_spine','tree_nodes').Replace('TEMP','tree_spine'))) $true
Run (Fixture 'missing' ($valid.Replace("init-end,1,complete`n",''))) $true
Run (Fixture 'bad-negative' ($valid.Replace('tree_nodes,1,0,2','tree_nodes,-1,0,2'))) $true
Run (Fixture 'unknown-stage' ($valid.Replace('tree_nodes','surprise'))) $true
Run (Fixture 'shape-capacity' ($valid.Replace('20,48,2,4,4','20,48,5,4,4'))) $true
Run (Fixture 'bad-shape' ($valid.Replace('init-shape,1,20','init-shape,1,twenty'))) $true
Run (Fixture 'complete-tail' $valid.TrimEnd()) $true
foreach($suffix in @('init-metric,1,tree_nodes,1,','init-shape,1,20,48,','init-end,1,comp','init-')){
 $prefix=if($suffix.StartsWith('init-metric')){"alloc-begin,1,streaming`n"}elseif($suffix.StartsWith('init-shape')){($valid-split 'init-shape')[0]}elseif($suffix.StartsWith('init-end')){($valid-split 'init-end')[0]}else{"alloc-begin,1,streaming`n"}
 $dir=Fixture ('torn-'+$cases) ($prefix+$suffix) 'timeout' 'False';Run $dir
 if(@(Import-Csv (Join-Path $dir 'init-summary.csv')).Count){throw 'Torn frame contributed completed summary'}
}
$dir=Fixture 'unconfirmed-parent' $valid 'timeout' 'False';Run $dir
if(@(Import-Csv (Join-Path $dir 'init-summary.csv')).Count){throw 'Unconfirmed parent contributed summary'}
$dir=Fixture 'no-records' "alloc-begin,1,streaming`n" 'timeout' 'False';Run $dir
Run (Fixture 'interior-garbage' ($valid.Replace('init-shape,1,20','init-wrong,1,20')) 'timeout' 'False') $true
Run (Fixture 'outside-parent-frame' ($valid.Replace("alloc-begin,1,streaming`n",''))) $true
Run (Fixture 'malformed-torn-number' "alloc-begin,1,streaming`ninit-metric,1,tree_nodes,no" 'timeout' 'False') $true
Write-Output "PASS: $cases constructor allocation extraction cases ($root)"
