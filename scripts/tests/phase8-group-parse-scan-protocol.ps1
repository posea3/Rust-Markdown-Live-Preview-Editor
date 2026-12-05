#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs.ps1)
$run='0123456789abcdef0123456789abcdef'
$r=@{Line="HELLO,3,$run,42,mixed-10kb,stages,baseline,cpu,10000,13394546266712931192,1,0";RunId=$run;ProcessId=42;Fixture='mixed-10kb';Role='stages';Policy='baseline';Measurement='cpu';SourceBytes=10000;SourceDigest='13394546266712931192';Samples=1;Warmups=0;Protocol=3}
Assert-Phase8EditCostHello @r
$cases=1
foreach($version in @(1,2)){$bad=$r.Clone();$bad.Line=$bad.Line.Replace('HELLO,3,',"HELLO,$version,");$failed=$false;try{Assert-Phase8EditCostHello @bad}catch{$failed=$true};if(-not $failed){throw 'Old wire accepted as V3'};$cases++}
foreach($version in @(1,2,3)){
 $s=New-Phase8EditCostScopeState
 Assert-Phase8EditCostBoundary $s begin 1 0 edit_total -Protocol $version
 Assert-Phase8EditCostBoundary $s begin 2 1 parse -Protocol $version
 $failed=$false;try{Assert-Phase8EditCostBoundary $s begin 3 2 parse.stream_build -Protocol $version}catch{$failed=$true}
 if($failed-ne ($version-ne 3)){throw 'Streaming detail graph version differs'};$cases++
}
$scope=@{seq=1;parent=0;stage='edit_total';kind='sample';sample=0;work_generation=1;work_overflowed=0;grapheme_passes=1;grapheme_bytes=9;boundary_emits=10;owner_queries=4;reveal_groups=2;reveal_slots=4;inline_groups=0;markdown_generation=1;markdown_overflowed=0;parse_events=5;parse_nodes=4;scan_candidates=1;scan_accepted=1;scan_match_slots=4}
$proof=[pscustomobject]@{kind='sample';sample=0;point='edit';display_bytes=9;stops=10;reveal_heap_bytes=128;extension_heap_bytes=288}
Assert-Phase8TraversalWork @($scope) @($proof) @{policy='baseline'} -Protocol 3
$cases++
$md=[Collections.Generic.List[object]]::new()
foreach($row in @(@(1,0,'edit_total'),@(2,1,'parse'),@(3,2,'parse.stream_build'),@(4,2,'parse.parser_init'),@(5,1,'scan'),@(6,5,'scan.scanner.0'),@(7,5,'scan.conflict_merge'))){
 $s=@{seq=$row[0];parent=$row[1];stage=$row[2];kind='sample';sample=0;markdown_generation=1;markdown_overflowed=0;parse_events=0;parse_nodes=0;scan_candidates=0;scan_accepted=0;scan_match_slots=0}
 if($row[0]-in @(1,2,3)){$s.parse_events=5;$s.parse_nodes=4}
 if($row[0]-in @(1,5,6)){$s.scan_candidates=1}
 if($row[0]-in @(1,5,7)){$s.scan_accepted=1;$s.scan_match_slots=4}
 $md.Add($s)
}
Assert-Phase8MarkdownWork $md @($proof) @{policy='baseline'};$cases++
foreach($fault in @('parse-leaf','candidate-leaf','accepted-leaf','epoch','overflow','sum','heap')){
 $bad=($md|ConvertTo-Json -Depth 5)|ConvertFrom-Json -AsHashtable
 $p=$proof.PSObject.Copy()
 switch($fault){
  parse-leaf{$bad[3].parse_events=5;$bad[3].parse_nodes=4;$bad[2].parse_events=0;$bad[2].parse_nodes=0}
  candidate-leaf{$bad[6].scan_candidates=1;$bad[5].scan_candidates=0}
  accepted-leaf{$bad[5].scan_accepted=1;$bad[5].scan_match_slots=4;$bad[6].scan_accepted=0;$bad[6].scan_match_slots=0}
  epoch{$bad[0].markdown_generation=2}overflow{$bad[0].markdown_overflowed=1}sum{$bad[0].parse_events=6}heap{$p.extension_heap_bytes=0}
 }
 $failed=$false;try{Assert-Phase8MarkdownWork $bad @($p) @{policy='baseline'}}catch{if($_.Exception.Message-notlike '*Edit-cost*'){throw};$failed=$true}
 if(-not $failed){throw "Markdown work mutation accepted: $fault"};$cases++
}
Write-Output "PASS: $cases group parse scan identity/detail version cases"
