#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$root=Join-Path $repo ('target/phase-08-canonical-metadata/extraction-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Force $root|Out-Null
$extractor=Join-Path $repo 'scripts/extract-phase8-storage.ps1';$cases=0
function Fixture($name,$trace,$status='completed',$complete='True'){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 "fixture,status`nf,$status`n"|Set-Content (Join-Path $dir 'processes.csv') -NoNewline
 "kind,stage,items`nmeta-setup,allocation_detail,1`n"|Set-Content (Join-Path $dir 'f.csv') -NoNewline
 "fixture,kind,sample,phase,call,stage,complete,allocations,deallocations,reallocations,bytes_allocated,bytes_deallocated,bytes_reallocated`nf,sample,0,edit,1,syntax_and_parser_drop,$complete,0,0,0,0,0,0`n"|Set-Content (Join-Path $dir 'allocation-parse.csv') -NoNewline
 "fixture,kind,sample,phase,call,complete,nodes,child_slots,metadata_nodes,node_bytes,metadata_bytes,metadata_heap_bytes`nf,sample,0,edit,1,$complete,4,8,2,48,88,176`n"|Set-Content (Join-Path $dir 'allocation-shape.csv') -NoNewline
 [IO.File]::WriteAllText((Join-Path $dir 'f.stages.log'),$trace);return $dir
}
function Run($dir,$reject=$false){$failure=$null;try{& $extractor -Directory $dir|Out-Null}catch{$failure=$_.Exception.Message};if(($null-ne $failure)-ne $reject){throw "Unexpected $dir rejection=$failure expected=$reject"};$script:cases++}
function Change($text,$from,$to){$result=$text.Replace($from,$to);if($result-ceq $text){throw 'Mutation did not apply'};return $result}
$prefix=@('alloc-begin,1,streaming','alloc-metric,1,syntax_and_parser_drop,0,0,0,0,0,0','alloc-shape,1,4,8,2,48,88,176','builder-end,1,complete')-join "`n"
$block=@('storage-begin,1,2,2','storage-meta,1,heading_empty,1,1,88','storage-meta,1,quote_plain,1,1,88','storage-children,1,paragraph_math,1,1,4,1,0','storage-children,1,other,3,2,4,0,1','storage-end,1,complete')-join "`n"
$valid=$prefix+"`n"+$block+"`nalloc-end,1,complete`n"
$dir=Fixture valid $valid;Run $dir
if(@(Import-Csv (Join-Path $dir 'storage-meta.csv')|Where-Object complete -eq True).Count-ne 2-or @(Import-Csv (Join-Path $dir 'storage-children.csv')|Where-Object complete -eq True).Count-ne 2){throw 'Complete storage rows lost'}
Run (Fixture crlf ($valid.Replace("`n","`r`n")))
foreach($case in @(
 @('count','storage-begin,1,2,2','storage-begin,1,1,2'),@('box','heading_empty,1,1,88','heading_empty,1,2,176'),@('bytes','heading_empty,1,1,88','heading_empty,1,1,87'),
 @('capacity','paragraph_math,1,1,4','paragraph_math,1,5,4'),@('membership','quote_plain,1,1,88','heading_empty,1,1,88'),@('category','quote_plain','unknown'),
 @('sum','other,3,2,4','other,3,2,5'),@('wide','other,3,2,4,0,1','other,3,2,4,2,1'),@('parent',"alloc-metric,1,syntax_and_parser_drop,0,0,0,0,0,0`n",''),
 @('shape',"alloc-shape,1,4,8,2,48,88,176`n",''),@('builder',"builder-end,1,complete`n",''),@('missing',"storage-end,1,complete`n",''))){Run (Fixture $case[0] (Change $valid $case[1] $case[2])) $true}
Run (Fixture early ($block+"`n"+$prefix+"`nalloc-end,1,complete`n")) $true
Run (Fixture duplicate ($prefix+"`n"+$block+"`n"+$block+"`nalloc-end,1,complete`n")) $true
Run (Fixture duplicate-tail ($prefix+"`n"+$block+"`nstorage-m") timeout False) $true
foreach($tail in @('s','storage-begin,1,','storage-meta,1,head','storage-children,1,paragraph_m','storage-end,1,comp',
 'storage-begin,1,0','storage-begin,1,2,0','storage-meta,1,heading_empty,1,1,8','storage-meta,1,heading_empty,1,1,08',
 'storage-children,1,paragraph_math,1,1,0','storage-children,1,paragraph_math,1,1,4,1,0')){
 $head=if($tail.StartsWith('storage-end')){($valid-split 'storage-end')[0]}elseif($tail.StartsWith('storage-children')){$prefix+"`nstorage-begin,1,2,2`nstorage-meta,1,heading_empty,1,1,88`nstorage-meta,1,quote_plain,1,1,88`n"}elseif($tail.StartsWith('storage-meta')){$prefix+"`nstorage-begin,1,2,2`n"}else{$prefix+"`n"}
 $dir=Fixture ('tail-'+$cases) ($head+$tail) timeout False;Run $dir
 if(@(Import-Csv (Join-Path $dir 'storage-meta.csv')|Where-Object complete -eq True).Count){throw 'Unconfirmed storage entered complete data'}
}
$next=[regex]::Replace($valid,'(?m)^((?:alloc-(?:begin|metric|shape|end)|builder-end|storage-(?:begin|meta|children|end))),1,','${1},2,')
foreach($tag in @('storage-begin','storage-meta','storage-children','storage-end')){
 $m=[regex]::Match($next,"(?m)^$tag,[^\n]*\n");$trace=($valid+$next.Substring(0,$m.Index+$m.Length-1)).Replace("`n","`r`n")+"`r"
 $dir=Fixture ('cr-'+$tag) $trace timeout
 Add-Content (Join-Path $dir 'allocation-parse.csv') 'f,sample,1,edit,2,syntax_and_parser_drop,False,0,0,0,0,0,0'
 Add-Content (Join-Path $dir 'allocation-shape.csv') 'f,sample,1,edit,2,False,4,8,2,48,88,176'
 Run $dir
 if(@(Import-Csv (Join-Path $dir 'storage-meta.csv')|Where-Object complete -eq True).Count-ne 2-or @(Import-Csv (Join-Path $dir 'storage-censored.csv')).Count-ne 1){throw 'CR cut lost earlier completed call'}
}
Run (Fixture partial-bound ($prefix+"`nstorage-begin,1,2,2`nstorage-meta,1,heading_empty,3,3,264`n") timeout False) $true
foreach($case in @(
 @('tail-meta-count','storage-begin,1,17,'),@('tail-child-count','storage-begin,1,2,5'),
 @('tail-boxes',"storage-begin,1,2,2`nstorage-meta,1,heading_empty,1,2,176`r"),
 @('tail-bytes',"storage-begin,1,2,2`nstorage-meta,1,heading_empty,1,1,9"),
 @('tail-meta-parent',"storage-begin,1,2,2`nstorage-meta,1,heading_empty,3,"),
 @('tail-child-parent',"storage-begin,1,0,1`nstorage-children,1,other,5,"),
 @('tail-child-bounds',"storage-begin,1,2,2`nstorage-meta,1,heading_empty,1,1,88`nstorage-meta,1,quote_plain,1,1,88`nstorage-children,1,paragraph_math,1,5,4,"),
 @('tail-no-owner',"storage-begin,1,2,2`nstorage-meta,1,heading_empty,1,1,88`nstorage-meta,1,quote_plain,1,1,88`nstorage-children,1,paragraph_math,1,1,4,0,0")
)){Run (Fixture $case[0] ($prefix+"`n"+$case[1]) timeout False) $true}
foreach($case in @(
 @('no-wide-owner','paragraph_math,1,1,4,1,0','paragraph_math,1,1,4,0,0'),
 @('math-empty-node','paragraph_math,1,1,4,1,0','paragraph_math,2,1,4,1,0'),
 @('nonmath-no-owner','other,3,2,4,0,1','other,3,2,4,0,0')
)){
 $bad=Change $valid $case[1] $case[2]
 if($case[0]-eq 'math-empty-node'){$bad=Change $bad 'other,3,2,4' 'other,2,2,4'}
 Run (Fixture $case[0] $bad) $true
}
Write-Output "PASS: $cases storage extraction cases ($root)"
