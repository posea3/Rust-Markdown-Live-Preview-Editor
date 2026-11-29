#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$root=Join-Path $repo ('target/phase-08-metadata-ownership/extraction-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $root|Out-Null
$extractor=Join-Path $repo 'scripts/extract-phase8-ownership.ps1'
$cases=0
function Fixture($name,$trace,$status='completed',$complete='True'){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 "fixture,status`nf,$status`n"|Set-Content (Join-Path $dir 'processes.csv') -NoNewline
 "kind,stage,items`nmeta-setup,allocation_detail,1`n"|Set-Content (Join-Path $dir 'f.csv') -NoNewline
 "fixture,kind,sample,phase,call,stage,complete,allocations,deallocations,reallocations,bytes_allocated,bytes_deallocated,bytes_reallocated`nf,sample,0,edit,1,syntax_and_parser_drop,$complete,5,2,3,100,50,-4`n"|Set-Content (Join-Path $dir 'allocation-parse.csv') -NoNewline
 [IO.File]::WriteAllText((Join-Path $dir 'f.stages.log'),$trace)
 return $dir
}
function Run($dir,$reject=$false){
 $failed=$false;try{& $extractor -Directory $dir|Out-Null}catch{$failed=$true}
 if($failed-ne $reject){throw "Unexpected outcome $dir failed=$failed expected=$reject"};$script:cases++
}
function Mutate($text,$from,$to){$changed=$text.Replace($from,$to);if($changed-ceq $text){throw 'Mutation did not apply'};return $changed}
$valid=@('alloc-begin,1,streaming','ownership-begin,1,2',
 'ownership-metric,1,heading,borrowed,1,4,8,1,0,0,8,0,0',
 'ownership-metric,1,inline_code,boxed,1,24,24,1,1,0,24,24,0',
 'ownership-end,1,complete','alloc-end,1,complete')-join "`n"
$valid+="`n"
$dir=Fixture complete $valid;Run $dir
$rows=@(Import-Csv (Join-Path $dir 'ownership.csv'))
if($rows.Count-ne 2-or @($rows|Where-Object complete -ne True).Count-or $rows[1].representation-ne 'boxed'){throw 'Lost representation/complete rows'}
$empty=@('alloc-begin,1,streaming','ownership-begin,1,0','ownership-end,1,complete','alloc-end,1,complete')-join "`n"
$dir=Fixture empty ($empty+"`n");Run $dir
if(@(Import-Csv (Join-Path $dir 'ownership.csv')).Count){throw 'Invented empty conversions'}
Run (Fixture crlf (Mutate $valid "`n" "`r`n"))
Run (Fixture sum (Mutate $valid '1,0,0,8,0,0' '6,0,0,8,0,0')) $true
Run (Fixture orphan (Mutate $valid 'ownership-begin,1' 'ownership-begin,2')) $true
Run (Fixture duplicate ($valid+$valid)) $true
Run (Fixture missing (Mutate $valid "ownership-end,1,complete`n" '')) $true
Run (Fixture count (Mutate $valid 'ownership-begin,1,2' 'ownership-begin,1,3')) $true
Run (Fixture reordered (Mutate $valid 'inline_code,boxed' 'heading,borrowed')) $true
Run (Fixture unknown (Mutate $valid 'inline_code,boxed' 'surprise,boxed')) $true
Run (Fixture negative (Mutate $valid 'heading,borrowed,1,4' 'heading,borrowed,-1,4')) $true
Run (Fixture too-small-capacity (Mutate $valid 'boxed,1,24,24' 'boxed,1,24,23')) $true
Run (Fixture outside (Mutate $valid "alloc-begin,1,streaming`n" '')) $true
foreach($tail in @('ownership-begin,1,','ownership-metric,1,heading,bor','ownership-metric,1,heading,borrowed,1,4,8,1,','ownership-end,1,comp','ownership-')){
 $prefix=if($tail.StartsWith('ownership-begin')){"alloc-begin,1,streaming`n"}elseif($tail.StartsWith('ownership-end')){($valid-split 'ownership-end')[0]}elseif($tail.StartsWith('ownership-metric')){"alloc-begin,1,streaming`nownership-begin,1,2`n"}else{"alloc-begin,1,streaming`n"}
 $dir=Fixture ('torn-'+$cases) ($prefix+$tail) timeout False;Run $dir
 if(@(Import-Csv (Join-Path $dir 'ownership-summary.csv')).Count){throw 'Torn frame entered summary'}
}
$dir=Fixture unconfirmed $valid timeout False;Run $dir
if(@(Import-Csv (Join-Path $dir 'ownership-summary.csv')).Count){throw 'Unconfirmed parent entered summary'}
$dir=Fixture startup '' timeout False
"kind,stage,items`n"|Set-Content (Join-Path $dir 'f.csv') -NoNewline
"fixture,kind,sample,phase,call,stage,complete,allocations,deallocations,reallocations,bytes_allocated,bytes_deallocated,bytes_reallocated`n"|Set-Content (Join-Path $dir 'allocation-parse.csv') -NoNewline
Run $dir
$dir=Fixture 'started-before-mode' "begin,f,sample,0,load,document`n" timeout False
"kind,stage,items`n"|Set-Content (Join-Path $dir 'f.csv') -NoNewline;Run $dir $true
$dir=Fixture 'pending-before-residual' "alloc-begin,1,streaming`n" timeout False
"fixture,kind,sample,phase,call,stage,complete,allocations,deallocations,reallocations,bytes_allocated,bytes_deallocated,bytes_reallocated`n"|Set-Content (Join-Path $dir 'allocation-parse.csv') -NoNewline
"scope,fixture,kind,sample,phase,call,stage,reason`nparse,f,sample,0,edit,1,syntax_and_parser_drop,timeout`n"|Set-Content (Join-Path $dir 'allocation-censored.csv') -NoNewline
Run $dir
if(@(Import-Csv (Join-Path $dir 'ownership-censored.csv')).Count-ne 1){throw 'Known pending parser call lost its ownership censor'}
Write-Output "PASS: $cases ownership extraction cases ($root)"
