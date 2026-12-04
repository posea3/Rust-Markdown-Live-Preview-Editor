#Requires -Version 7.3
# Portable strict wire models. CPU counters are queried only by the runner.
function ConvertTo-Phase8EditCostNumber {
 param([string]$Value)
 $number=0L
 if($Value-cnotmatch '^(0|[1-9][0-9]*)$'-or -not [long]::TryParse($Value,[ref]$number)){throw 'Edit-cost integer differs or overflows'}
 return $number
}
function ConvertTo-Phase8EditCostDigest {
 param([string]$Value)
 $number=0UL
 if($Value-cnotmatch '^(0|[1-9][0-9]*)$'-or -not [ulong]::TryParse($Value,[ref]$number)){throw 'Edit-cost digest differs or overflows'}
 return $number
}
function Assert-Phase8EditCostHello {
 param([string]$Line,[string]$RunId,[long]$ProcessId,[string]$Fixture,[string]$Role,[string]$Policy,[string]$Measurement,[int]$Samples,[int]$Warmups,[long]$SourceBytes,[string]$SourceDigest)
 if($RunId-cnotmatch '^[a-f0-9]{32}$'-or $ProcessId-le 0-or $Fixture-cnotin @('mixed-10kb','mixed-100kb','mixed-1mb')-or $Role-cnotin @('total','stages')-or $Policy-cnotin @('baseline','optimized')-or $Measurement-cnotin @('cpu','allocation')-or $Samples-lt 1-or $Samples-gt 10-or $Warmups-lt 0-or $Warmups-gt 3){throw 'Edit-cost expected identity differs'}
 $null=ConvertTo-Phase8EditCostDigest $SourceDigest
 $expected=@('HELLO','1',$RunId,[string]$ProcessId,$Fixture,$Role,$Policy,$Measurement,[string]$SourceBytes,$SourceDigest,[string]$Samples,[string]$Warmups)-join ','
 if($Line-cne $expected){throw 'Edit-cost observed HELLO identity differs'}
}
function New-Phase8EditCostScopeState {
 @{last=0L;stack=[Collections.Generic.List[object]]::new()}
}
function Assert-Phase8EditCostBoundary {
 param([hashtable]$State,[string]$Kind,[long]$Seq,[long]$Parent,[string]$Stage)
 $roots=@('control_empty','control_busy','control_heap','flatten','edit_total')
 $children=@('source_release','parse','scan','blocks','delimiters','projection','caret_stops','frame_copy','display_copy','overlay_match')
 if($Kind-cnotin @('begin','end')-or $Seq-le 0-or $Parent-lt 0){throw 'Edit-cost boundary fields differ'}
 if($Kind-ceq 'begin'){
  $expectedParent=if($State.stack.Count){$State.stack[-1].seq}else{0L}
  if($Seq-ne $State.last+1-or $Parent-ne $expectedParent-or $State.stack.Count-gt 2){throw 'Edit-cost scope order/parent/depth differs'}
  $projectionStages=@('validation','source_text','owner_index','reveal_grouping','reveal_materialize','conceal_spans','structural_padding','builtin_candidates','extension_candidates','normalize_ownership','shadow_filter','overlap_check','map','materialize','project_blocks','project_styles','project_widgets')|ForEach-Object {'projection.'+$_}
  $validStage=if($State.stack.Count-eq 0){$Stage-cin $roots}elseif($State.stack.Count-eq 1){$State.stack[0].stage-ceq 'edit_total'-and $Stage-cin $children}else{$State.stack[-1].stage-ceq 'projection'-and $Stage-cin $projectionStages}
  if(-not $validStage){throw 'Edit-cost scope stage differs'}
  $State.stack.Add([pscustomobject]@{seq=$Seq;parent=$Parent;stage=$Stage});$State.last=$Seq
 }else{
  if($State.stack.Count-eq 0){throw 'Edit-cost scope has no open begin'}
  $open=$State.stack[-1]
  if($open.seq-ne $Seq-or $open.parent-ne $Parent-or $open.stage-cne $Stage){throw 'Edit-cost scope close differs'}
  $State.stack.RemoveAt($State.stack.Count-1)
 }
}
function Get-Phase8EditCostCpuDelta {
 param($Before,$After,[decimal]$ObserverNs,[int]$LogicalProcessors)
 if($ObserverNs-lt 0-or $LogicalProcessors-lt 1-or $LogicalProcessors-gt 1024){throw 'Edit-cost observer bounds differ'}
 $beforeUser=ConvertTo-Phase8EditCostNumber ([string]$Before.user_100ns)
 $beforeKernel=ConvertTo-Phase8EditCostNumber ([string]$Before.kernel_100ns)
 $afterUser=ConvertTo-Phase8EditCostNumber ([string]$After.user_100ns)
 $afterKernel=ConvertTo-Phase8EditCostNumber ([string]$After.kernel_100ns)
 if($afterUser-lt $beforeUser-or $afterKernel-lt $beforeKernel){throw 'Edit-cost CPU counter moved backward'}
 $user=([decimal]$afterUser-$beforeUser)*100;$kernel=([decimal]$afterKernel-$beforeKernel)*100
 if($user+$kernel-gt $ObserverNs*$LogicalProcessors+31250000){throw 'Edit-cost CPU exceeds observer/process bound'}
 [pscustomobject]@{user_ns=$user;kernel_ns=$kernel;process_ns=($user+$kernel)}
}
