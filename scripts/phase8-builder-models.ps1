function Test-Phase8BuilderRetention($BeforeShape,$AfterShape,$BeforeOuter,$AfterOuter,$BeforeChildren,$AfterChildren,$BeforeStrings,$AfterStrings){
 foreach($field in @('nodes','node_bytes','metadata_nodes','metadata_bytes','metadata_heap_bytes')){
  if($BeforeShape.$field-cne $AfterShape.$field){throw 'Syntax storage changed outside child capacity'}
 }
 foreach($pair in @(@($BeforeShape,$BeforeChildren),@($AfterShape,$AfterChildren))){
  if([decimal]$pair[1].bytes_allocated-[decimal]$pair[1].bytes_deallocated-ne [decimal]$pair[0].child_slots*[decimal]$pair[0].node_bytes){throw 'Child retained requests differ from slots'}
 }
 $saved=([decimal]$BeforeShape.child_slots-[decimal]$AfterShape.child_slots)*[decimal]$BeforeShape.node_bytes
 $strings=[decimal]$BeforeStrings.output_capacity-[decimal]$AfterStrings.output_capacity
 $netBefore=[decimal]$BeforeOuter.bytes_allocated-[decimal]$BeforeOuter.bytes_deallocated
 $netAfter=[decimal]$AfterOuter.bytes_allocated-[decimal]$AfterOuter.bytes_deallocated
 if($netBefore-$netAfter-ne $saved+$strings){throw 'Actual builder retained-capacity model differs'}
 foreach($field in @('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')){
  if([decimal]$BeforeOuter.$field-[decimal]$AfterOuter.$field-ne [decimal]$BeforeChildren.$field-[decimal]$AfterChildren.$field+[decimal]$BeforeStrings.$field-[decimal]$AfterStrings.$field){throw 'Actual builder request delta differs'}
 }
 return $saved
}
