#Requires -Version 7.0
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'phase8-storage-models.ps1')
function Stats($allocations,$bytes){@{allocations=$allocations;deallocations=0;reallocations=0;bytes_allocated=$bytes;bytes_deallocated=0;bytes_reallocated=0}}
function Copy-Model($value){$value|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable}
$before=@{
 shape=@{nodes=10;node_bytes=48;metadata_nodes=4;metadata_bytes=88;metadata_heap_bytes=352;child_slots=12}
 outer=(Stats 20 1200);children=(Stats 5 576);payload=(Stats 4 352);strings=(Stats 0 0)
 metadata=@(@{category='heading_empty';nodes=2;boxes=2;bytes=176},@{category='list_unordered';nodes=1;boxes=1;bytes=88},@{category='code';nodes=1;boxes=1;bytes=88})
 child_categories=@(@{category='paragraph_math';nodes=1;elements=1;slots=4;one=1;wide=0},@{category='other';nodes=9;elements=8;slots=8;one=8;wide=0})
}
$before.outer.bytes_deallocated=272;$before.strings.output_capacity=0
$after=Copy-Model $before
$after.shape.child_slots=9;$after.shape.metadata_heap_bytes=88
$after.children.bytes_allocated=432;$after.payload.allocations=1;$after.payload.bytes_allocated=88
$after.outer.allocations=17;$after.outer.bytes_allocated=792
$after.metadata[0].boxes=0;$after.metadata[0].bytes=0;$after.metadata[1].boxes=0;$after.metadata[1].bytes=0
$after.child_categories[0].slots=1
$saving=Test-Phase8StorageRetention $before $after
if($saving.children-ne 144-or $saving.metadata-ne 264-or $saving.boxes-ne 3){throw 'Valid canonical/capacity model rejected'}
$cases=1
foreach($case in @('node-size','category-node','category-backing','category-inventory','unselected-backing','other-slots','math-wide','children-net','payload-allocation','payload-cancel','outer-request','outer-retention','strings','shape-heap','shape-slots')){
 $b=Copy-Model $after
 switch($case){
  node-size{$b.shape.node_bytes++}
  category-node{$b.metadata[0].nodes++}
  category-backing{$b.metadata[0].boxes=1;$b.metadata[0].bytes=88}
  category-inventory{$b.metadata=$b.metadata[0..1]}
  unselected-backing{$b.metadata[2].boxes=0;$b.metadata[2].bytes=0}
  other-slots{$b.child_categories[1].slots++;$b.child_categories[0].slots--}
  math-wide{$b.child_categories[0].one=0;$b.child_categories[0].wide=1}
  children-net{$b.children.bytes_deallocated++}
  payload-allocation{$b.payload.allocations++}
  payload-cancel{$b.payload.bytes_allocated++;$b.children.bytes_allocated--}
  outer-request{$b.outer.reallocations++}
  outer-retention{$b.outer.bytes_deallocated++}
  strings{$b.strings.output_capacity++}
  shape-heap{$b.shape.metadata_heap_bytes++}
  shape-slots{$b.shape.child_slots++}
 }
 $failed=$false;try{$null=Test-Phase8StorageRetention $before $b}catch{$failed=$true}
 if(-not $failed){throw "Invalid storage model accepted: $case"};$cases++
}
# No selected values/math children is a valid unchanged control.
$control=Copy-Model $before
$control.metadata=@(@{category='code';nodes=4;boxes=4;bytes=352})
$control.child_categories=@(@{category='other';nodes=10;elements=9;slots=12;one=9;wide=0})
$same=Test-Phase8StorageRetention $control (Copy-Model $control)
if($same.children-ne 0-or $same.metadata-ne 0-or $same.boxes-ne 0){throw 'Unchanged control rejected'}
$cases++
$fixedA=Stats 2 100;$fixedA.stage='tree_nodes'
$fixedB=Stats 3 200;$fixedB.stage='other'
$fixed=@($fixedA,$fixedB)
Test-Phase8UnchangedCounters $fixed @((Copy-Model $fixedA),(Copy-Model $fixedB))
$cases++
foreach($case in @('cancelling','inventory','duplicate')){
 $changed=@((Copy-Model $fixedA),(Copy-Model $fixedB))
 switch($case){
  cancelling{$changed[0].allocations++;$changed[1].allocations--}
  inventory{$changed=$changed[0..0]}
  duplicate{$changed[1].stage=$changed[0].stage}
 }
 $failed=$false;try{Test-Phase8UnchangedCounters $fixed $changed}catch{$failed=$true}
 if(-not $failed){throw "Invalid unchanged partition accepted: $case"};$cases++
}
$invalid=Copy-Model $control
$invalid.child_categories[0].one=0
$failed=$false;try{$null=Test-Phase8StorageRetention $invalid (Copy-Model $invalid)}catch{$failed=$true}
if(-not $failed){throw 'Child elements without one/wide owners accepted'};$cases++
$builder=@{paragraphs=1;paragraph_one=1;paragraph_two=0;paragraph_many=0;paragraph_slots=4;list_items=0;list_one=0;list_two=0;list_slots=0}
$rows=@(@{category='paragraph_other';nodes=1;elements=1;slots=4;one=1;wide=0},@{category='other';nodes=2;elements=1;slots=1;one=1;wide=0})
Test-Phase8StorageBuilderShape $rows $builder
$cases++
foreach($field in @('paragraphs','paragraph_one','paragraph_two','paragraph_many','paragraph_slots','list_items','list_one','list_two','list_slots')){
 $bad=Copy-Model $builder;$bad[$field]++
 $failed=$false;try{Test-Phase8StorageBuilderShape $rows $bad}catch{$failed=$true}
 if(-not $failed){throw "Builder/storage contradiction accepted: $field"};$cases++
}
Write-Output "PASS: $cases storage request/category/capacity models"
