#Requires -Version 7.0
param([ValidateSet('All','State')][string]$Only='All')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$root=Join-Path $repo ('target/phase-08-builder-allocations/extraction-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $root|Out-Null
$extractor=Join-Path $repo 'scripts/extract-phase8-builder.ps1';$cases=0
function Fixture($name,$trace,$status='completed',$complete='True'){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 "fixture,status`nf,$status`n"|Set-Content (Join-Path $dir 'processes.csv') -NoNewline
 "kind,stage,items`nmeta-setup,allocation_detail,1`n"|Set-Content (Join-Path $dir 'f.csv') -NoNewline
 "fixture,kind,sample,phase,call,stage,complete,allocations,deallocations,reallocations,bytes_allocated,bytes_deallocated,bytes_reallocated`nf,sample,0,edit,1,syntax_and_parser_drop,$complete,5,0,0,40,0,-10`n"|Set-Content (Join-Path $dir 'allocation-parse.csv') -NoNewline
 [IO.File]::WriteAllText((Join-Path $dir 'f.stages.log'),$trace);return $dir
}
function Run($dir,$reject=$false){$failure=$null;try{& $extractor -Directory $dir|Out-Null}catch{$failure=$_.Exception.Message};if(($null-ne $failure)-ne $reject){throw "Unexpected $dir rejection=$failure expected=$reject"};$script:cases++}
function Change($text,$from,$to){$value=$text.Replace($from,$to);if($value-ceq $text){throw 'Mutation did not apply'};return $value}
$stages=@('children','node_payload','builder_stack','metadata_strings','other')
$numeric='alloc-metric,1,syntax_and_parser_drop,5,0,0,40,0,-10'
$lines=@('alloc-begin,1,streaming',$numeric)+@($stages|ForEach-Object{"builder-metric,1,$_,1,0,0,8,0,-2"})+@('builder-metric,1,total,5,0,0,40,0,-10','builder-shape,1,1,1,0,0,4,1,1,0,4','builder-end,1,complete','alloc-end,1,complete')
$valid=($lines-join "`n")+"`n"
if($Only-eq 'All'){
$dir=Fixture valid $valid;Run $dir
if(@(Import-Csv (Join-Path $dir 'builder-allocations.csv')|Where-Object complete -eq True).Count-ne 6-or @(Import-Csv (Join-Path $dir 'builder-summary.csv')).Count-ne 36){throw 'Completed partition lost'}
Run (Fixture crlf ($valid.Replace("`n","`r`n")))
foreach($case in @(
 @('partition','children,1,0,0,8','children,2,0,0,8'),@('signed','total,5,0,0,40,0,-10','total,5,0,0,40,0,0'),
 @('orphan','builder-metric,1,children','builder-metric,2,children'),@('order','builder-metric,1,children','builder-metric,1,other'),
 @('negative','children,1,0,0,8','children,-1,0,0,8'),@('shape','builder-shape,1,1,1,0,0,4','builder-shape,1,1,2,0,0,4'),
 @('missing',"builder-end,1,complete`n",''),@('outside',"alloc-begin,1,streaming`n",''))){Run (Fixture $case[0] (Change $valid $case[1] $case[2])) $true}
Run (Fixture duplicate ($valid+$valid)) $true
$partial="alloc-begin,1,streaming`n$numeric`nbuilder-metric,1,children,1,0,0,8,0,-2`n"
$dir=Fixture partial $partial timeout False;Run $dir
if(@(Import-Csv (Join-Path $dir 'builder-summary.csv')).Count-or @(Import-Csv (Join-Path $dir 'builder-censored.csv')).Count-ne 1){throw 'Partial entered summary/lost censor'}
foreach($pair in @(@(3,6),@(4,1),@(5,1),@(6,41),@(7,1))){
 $parts='builder-metric,1,children,1,0,0,8,0,-2'-split ',';$parts[$pair[0]]=[string]$pair[1]
 Run (Fixture ('bound-'+$pair[0]) ("alloc-begin,1,streaming`n$numeric`n"+($parts-join ',')+"`n") timeout False) $true
}
$next=[regex]::Replace($valid,'(?m)^((?:alloc-begin|alloc-metric|builder-(?:metric|shape|end)|alloc-end)),1,','${1},2,')
foreach($tag in @('builder-metric','builder-shape','builder-end')){
 $match=[regex]::Match($next,"(?m)^$tag,[^\n]*\n");$cut=($valid+$next.Substring(0,$match.Index+$match.Length-1)).Replace("`n","`r`n")+"`r"
 $dir=Fixture ('cut-'+$tag) $cut timeout
 Add-Content (Join-Path $dir 'allocation-parse.csv') 'f,sample,1,edit,2,syntax_and_parser_drop,False,5,0,0,40,0,-10'
 Run $dir
 if(@(Import-Csv (Join-Path $dir 'builder-allocations.csv')|Where-Object complete -eq True).Count-ne 6-or @(Import-Csv (Join-Path $dir 'builder-censored.csv')).Count-ne 1){throw 'Earlier complete frame lost at CR cut'}
}
foreach($tail in @('builder-','builder-metric,1,child','builder-metric,1,children,1,','builder-end,1,comp')){
 $prefix=if($tail.StartsWith('builder-end')){($valid-split 'builder-end')[0]}else{"alloc-begin,1,streaming`n$numeric`n"}
 Run (Fixture ('tail-'+$cases) ($prefix+$tail) timeout False)
}
$dir=Fixture pending "alloc-begin,1,streaming`n" timeout False
 "fixture,kind,sample,phase,call,stage,complete,allocations,deallocations,reallocations,bytes_allocated,bytes_deallocated,bytes_reallocated`n"|Set-Content (Join-Path $dir 'allocation-parse.csv') -NoNewline
 "scope,fixture,kind,sample,phase,call,stage,reason`nparse,f,sample,0,edit,1,syntax_and_parser_drop,timeout`n"|Set-Content (Join-Path $dir 'allocation-censored.csv') -NoNewline
 Run $dir
 if(@(Import-Csv (Join-Path $dir 'builder-censored.csv')).Count-ne 1){throw 'Known pending builder identity lost'}
}
$late=($valid.Replace($numeric+"`n",'')).Replace("alloc-end,1,complete`n",$numeric+"`nalloc-end,1,complete`n")
$ended=($valid-split 'alloc-end')[0]
$stateCases=@(
 @('before-parent',$late,'completed','True'),
 @('tail-before-parent',"alloc-begin,1,streaming`nbuilder-metric,1,children,1,",'timeout','False'),
 @('duplicate-tail',($ended+'builder-metric,1,children,1,'),'timeout','False'),
 @('duplicate-short-tail',($ended+'bu'),'timeout','False'),
 @('parent-values',(Change $valid $numeric 'alloc-metric,1,syntax_and_parser_drop,6,0,0,40,0,-10'),'completed','True'),
 @('parent-duplicate',(Change $valid ($numeric+"`n") ($numeric+"`n"+$numeric+"`n")),'completed','True'))
$errors=@()
foreach($case in $stateCases){try{Run (Fixture $case[0] $case[1] $case[2] $case[3]) $true}catch{$errors+=@($_.Exception.Message)}}
if($errors.Count){throw ($errors-join "`n")}
Write-Output "PASS: $cases builder extraction cases ($root)"
