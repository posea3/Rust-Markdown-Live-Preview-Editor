function Test-Phase8StorageChildDistribution($Row){
 $nodes=[decimal]$Row.nodes;$elements=[decimal]$Row.elements;$slots=[decimal]$Row.slots;$one=[decimal]$Row.one;$wide=[decimal]$Row.wide
 if($nodes-lt 1-or $elements-lt 0-or $slots-lt 0-or $one-lt 0-or $wide-lt 0-or $elements-gt $slots-or $one+$wide-gt $nodes-or $one+2*$wide-gt $elements-or ($wide-eq 0-and $elements-ne $one)-or ($Row.category-ceq 'paragraph_math'-and $one+$wide-ne $nodes)){throw 'Invalid storage child shape'}
}

function Test-Phase8StorageBuilderShape($Rows,$Builder){
 $index=@{}
 foreach($row in $Rows){if($index.ContainsKey($row.category)){throw 'Duplicate storage builder category'};$index[$row.category]=$row}
 foreach($name in @('paragraph_math','paragraph_other','list_item')){if(-not $index.ContainsKey($name)){$index[$name]=[pscustomobject]@{nodes=0;one=0;wide=0;slots=0}}}
 $math=$index.paragraph_math;$paragraph=$index.paragraph_other;$list=$index.list_item
 if([decimal]$math.nodes+[decimal]$paragraph.nodes-ne [decimal]$Builder.paragraphs-or
    [decimal]$math.one+[decimal]$paragraph.one-ne [decimal]$Builder.paragraph_one-or
    [decimal]$math.wide+[decimal]$paragraph.wide-ne [decimal]$Builder.paragraph_two+[decimal]$Builder.paragraph_many-or
    [decimal]$math.slots+[decimal]$paragraph.slots-ne [decimal]$Builder.paragraph_slots-or
    [decimal]$list.nodes-ne [decimal]$Builder.list_items-or [decimal]$list.one-ne [decimal]$Builder.list_one-or
    [decimal]$list.wide-lt [decimal]$Builder.list_two-or [decimal]$list.slots-ne [decimal]$Builder.list_slots){throw 'Storage categories differ from builder census'}
}

function Test-Phase8UnchangedCounters($BeforeRows,$AfterRows){
 $indexes=@()
 foreach($rows in @($BeforeRows,$AfterRows)){
  $index=@{}
  foreach($row in $rows){if($index.ContainsKey($row.stage)){throw 'Duplicate unchanged counter stage'};$index[$row.stage]=$row}
  if($index.Count-eq 0){throw 'Missing unchanged counter partition'}
  $indexes+=,$index
 }
 if($indexes[0].Count-ne $indexes[1].Count){throw 'Unchanged counter membership differs'}
 foreach($stage in $indexes[0].Keys){
  if(-not $indexes[1].ContainsKey($stage)){throw 'Unchanged counter membership differs'}
  foreach($metric in @('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')){
   if([decimal]$indexes[0][$stage].$metric-ne [decimal]$indexes[1][$stage].$metric){throw 'Unchanged parse/constructor component differs'}
  }
 }
}

function Test-Phase8StorageRetention([hashtable]$Before,[hashtable]$After){
 $metrics=@('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
 $canonical=@('heading_empty','quote_plain','list_unordered')
 foreach($field in @('nodes','node_bytes','metadata_nodes','metadata_bytes')){
  if($Before.shape.$field-cne $After.shape.$field){throw 'Syntax storage changed outside selected policies'}
 }
 $metaIndexes=@();$childIndexes=@()
 foreach($model in @($Before,$After)){
  $meta=@{};$children=@{};$metaNodes=0L;$heap=0L;$nodes=0L;$slots=0L;$elements=0L
  foreach($row in $model.metadata){
   if($meta.ContainsKey($row.category)){throw 'Duplicate metadata category'};$meta[$row.category]=$row
   if([decimal]$row.bytes-ne [decimal]$row.boxes*[decimal]$model.shape.metadata_bytes){throw 'Metadata category backing differs'}
   $metaNodes+=[long]$row.nodes;$heap+=[long]$row.bytes
  }
  foreach($row in $model.child_categories){
   if($children.ContainsKey($row.category)){throw 'Duplicate child category'};$children[$row.category]=$row
   Test-Phase8StorageChildDistribution $row
   $nodes+=[long]$row.nodes;$slots+=[long]$row.slots;$elements+=[long]$row.elements
  }
  if($metaNodes-ne [long]$model.shape.metadata_nodes-or $heap-ne [long]$model.shape.metadata_heap_bytes){throw 'Metadata categories differ from syntax shape'}
  if($nodes-ne [long]$model.shape.nodes-or $slots-ne [long]$model.shape.child_slots-or $elements-ne $nodes-1){throw 'Child categories differ from syntax shape'}
  if([decimal]$model.children.bytes_allocated-[decimal]$model.children.bytes_deallocated-ne [decimal]$slots*[decimal]$model.shape.node_bytes){throw 'Child retained requests differ from slots'}
  $metaIndexes+=,$meta;$childIndexes+=,$children
 }
 if($metaIndexes[0].Count-ne $metaIndexes[1].Count-or $childIndexes[0].Count-ne $childIndexes[1].Count){throw 'Storage category inventory differs'}
 $boxes=0L;$metadataBytes=0L;$childSlots=0L
 foreach($key in $metaIndexes[0].Keys){
  $a=$metaIndexes[0][$key];$b=$metaIndexes[1][$key]
  if($null-eq $b-or $a.nodes-cne $b.nodes){throw 'Metadata category input differs'}
  if([long]$a.boxes-ne [long]$a.nodes){throw 'Before metadata category backing differs'}
  $expectedBoxes=if($key-in $canonical){0L}else{[long]$a.boxes}
  if([long]$b.boxes-ne $expectedBoxes){throw 'Metadata category backing changed outside selected values'}
  $boxes+=[long]$a.boxes-[long]$b.boxes;$metadataBytes+=[long]$a.bytes-[long]$b.bytes
 }
 foreach($key in $childIndexes[0].Keys){
  $a=$childIndexes[0][$key];$b=$childIndexes[1][$key]
  if($null-eq $b){throw 'Child category inventory differs'}
  foreach($field in @('nodes','elements','one','wide')){if($a.$field-cne $b.$field){throw 'Child category input differs'}}
  if($key-eq 'paragraph_math'){
   # The captured gate has only single-child math paragraphs. Do not infer
   # exact capacity savings for a different, wider corpus from this model.
   if([long]$a.one-ne [long]$a.nodes-or [long]$a.wide-ne 0-or [long]$a.slots-ne 4*[long]$a.nodes-or [long]$b.slots-ne [long]$b.nodes){throw 'Math paragraph capacity differs from measured one-child gate'}
  }elseif($a.slots-cne $b.slots){throw 'Child slot change outside selected math policy'}
  $childSlots+=[long]$a.slots-[long]$b.slots
 }
 $childBytes=[decimal]$childSlots*[decimal]$Before.shape.node_bytes
 foreach($metric in $metrics){
  $payloadDelta=switch($metric){allocations{$boxes}bytes_allocated{$metadataBytes}default{0L}}
  if([decimal]$Before.payload.$metric-[decimal]$After.payload.$metric-ne $payloadDelta){throw 'Metadata payload request delta differs from eliminated boxes'}
  $childDelta=if($metric-eq 'bytes_allocated'){$childBytes}else{0L}
  if([decimal]$Before.children.$metric-[decimal]$After.children.$metric-ne $childDelta){throw 'Child request delta differs from measured capacity'}
  if($Before.strings.$metric-cne $After.strings.$metric){throw 'Unchanged metadata strings differ'}
  if([decimal]$Before.outer.$metric-[decimal]$After.outer.$metric-ne $payloadDelta+$childDelta){throw 'Actual storage request delta differs'}
 }
 if($Before.strings.output_capacity-cne $After.strings.output_capacity){throw 'Unchanged metadata string capacity differs'}
 $netBefore=[decimal]$Before.outer.bytes_allocated-[decimal]$Before.outer.bytes_deallocated
 $netAfter=[decimal]$After.outer.bytes_allocated-[decimal]$After.outer.bytes_deallocated
 if($netBefore-$netAfter-ne $childBytes+$metadataBytes){throw 'Actual storage retained-capacity model differs'}
 [pscustomobject]@{children=$childBytes;metadata=$metadataBytes;boxes=$boxes}
}
