#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
$run='0123456789abcdef0123456789abcdef'
$args5=@{Line="HELLO,5,$run,42,mixed-10kb,stages,baseline,cpu,10000,13394546266712931192,1,0";RunId=$run;ProcessId=42;Fixture='mixed-10kb';Role='stages';Policy='baseline';Measurement='cpu';Samples=1;Warmups=0;SourceBytes=10000;SourceDigest='13394546266712931192';Protocol=5}
Assert-Phase8EditCostHello @args5
$cases=1
foreach($v in 1,2,3,4){$bad=$args5.Clone();$bad.Line=$bad.Line.Replace('HELLO,5,',"HELLO,$v,");$failed=$false;try{Assert-Phase8EditCostHello @bad}catch{$failed=$true};if(-not $failed){throw 'Historical producer relabelled as V5'};$cases++}
foreach($v in 1,2,3,4,5){
 $s=New-Phase8EditCostScopeState
 Assert-Phase8EditCostBoundary $s begin 1 0 edit_total -Protocol $v
 Assert-Phase8EditCostBoundary $s begin 2 1 parse -Protocol $v
 $failed=$false;try{Assert-Phase8EditCostBoundary $s begin 3 2 parse.stream_build -Protocol $v}catch{$failed=$true}
 if($failed-ne ($v-lt 3)){throw 'Streaming graph version changed'};$cases++
}
if(@(Get-Phase8EditCostStageColumns -Protocol 5).Count-ne 44){throw 'V5 literal stage column count differs'};$cases++
foreach($policy in 'baseline','optimized'){
 if((Get-Phase8EditCostScanSlots 1 $policy -Protocol 5)-ne 1){throw 'V5 failed to keep PR39 compact scan policy'};$cases++
 $row=@{seq=1;parent=0;stage='edit_total';kind='sample';sample=0;source_calls=5;source_input_bytes=50;source_chunks=5;work_generation=1;work_overflowed=0;grapheme_passes=1;grapheme_bytes=9;boundary_emits=10;owner_queries=4;reveal_groups=2;reveal_slots=3;inline_groups=1;markdown_generation=1;markdown_overflowed=0;parse_events=5;parse_nodes=4;scan_candidates=1;scan_accepted=1;scan_match_slots=1}
 $proof=[pscustomobject]@{kind='sample';sample=0;point='edit';display_bytes=9;stops=10;reveal_heap_bytes=116;extension_heap_bytes=72}
 Assert-Phase8TraversalWork @($row) @($proof) @{policy=$policy} -Protocol 5;$cases++
}
if((Get-Phase8EditCostScanSlots 1 baseline -Protocol 3)-ne 4){throw 'V3 baseline scan storage was changed'};$cases++
Write-Output "PASS: $cases parser copy text version/PR40 baseline cases"
