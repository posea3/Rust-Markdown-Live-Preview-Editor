#Requires -Version 7.0
param([string]$Directory=$PSScriptRoot,[string]$Repository=([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))))
$ErrorActionPreference='Stop'
$cohorts=@('profile-before-warmed','profile-before-10mb','normal-before-warmed','normal-before-10mb','registry-control','vendor-control','normal-after-warmed','normal-after-10mb','profile-after-warmed','profile-after-10mb','normal-before-core','normal-after-core','profile-censored','confirm-a1','confirm-b1','confirm-b2','confirm-a2','kernel-warmed','kernel-10mb','kernel-core','normal-final-warmed','normal-final-10mb','normal-final-core','profile-final-warmed','profile-final-10mb','kernel-final-warmed','kernel-final-10mb','kernel-final-core')
$cohorts+=@('confirm-final-a1','confirm-final-b1','confirm-final-b2','confirm-final-a2','normal-adaptive-warmed','normal-adaptive-10mb','normal-adaptive-core','profile-adaptive-warmed','profile-adaptive-10mb','kernel-adaptive-warmed','kernel-adaptive-10mb','kernel-adaptive-core','confirm-adaptive-a1','confirm-adaptive-b1','confirm-adaptive-b2','confirm-adaptive-a2')
$cohorts+=@('normal-default-warmed','normal-default-10mb','normal-default-core','profile-default-warmed','profile-default-10mb','kernel-default-warmed','kernel-default-10mb','kernel-default-core','confirm-default-a1','confirm-default-b1','confirm-default-b2','confirm-default-a2')
$expected=@{parse=@('source_text','parser_init','decode_events','build_tree');parser=@('init_total','init_setup','block_scan','line_scan','event_next','inline_pass1','emphasis','emit_event')}
$outerGroups=0;$innerGroups=0;$files=0;$outerCalls=0;$workMatches=0;$censors=0;$kernelPairs=@()
function Audit-Summary($rows,$summary,$censored=@()){
 $excluded=@{}
 foreach($phase in $censored){$excluded[(@($phase.fixture,$phase.kind,$phase.sample,$phase.phase,$phase.call,$phase.segment)-join '|')]=$true}
 $groups=@($rows|Where-Object{
  $_.kind-eq 'sample'-and -not $excluded.ContainsKey((@($_.fixture,$_.kind,$_.sample,$_.phase,$_.call,$_.segment)-join '|'))
 }|Group-Object fixture,phase,stage)
 if($groups.Count-ne $summary.Count){throw 'Summary group count differs'}
 foreach($group in $groups){
  $a=$group.Group[0];$b=@($summary|Where-Object{$_.fixture-eq $a.fixture-and $_.phase-eq $a.phase-and $_.stage-eq $a.stage})
  $v=@($group.Group|ForEach-Object{[double]$_.ns/1e6}|Sort-Object);$m=[int][Math]::Floor($v.Count/2)
  $median=if($v.Count%2){$v[$m]}else{($v[$m-1]+$v[$m])/2}
  if($b.Count-ne 1-or [int]$b[0].completed_samples-ne $v.Count-or [Math]::Abs([double]$b[0].min_ms-$v[0])-gt 1e-8-or [Math]::Abs([double]$b[0].median_ms-$median)-gt 1e-8-or [Math]::Abs([double]$b[0].max_ms-$v[-1])-gt 1e-8){throw ('Summary differs: '+$group.Name)}
  if($b[0].PSObject.Properties['min_calls']){
   $calls=@($group.Group|ForEach-Object{[long]$_.calls}|Sort-Object)
   if([long]$b[0].min_calls-ne $calls[0]-or [long]$b[0].max_calls-ne $calls[-1]){throw 'Metric call counts differ'}
  }
 }
 return $groups.Count
}
foreach($cohort in $cohorts){
 $dir=Join-Path $Directory $cohort;$processes=@(Import-Csv (Join-Path $dir 'processes.csv'));$rows=@()
 foreach($process in $processes){
  if($cohort-ne 'profile-censored'-and $process.status-ne 'completed'){throw 'Unexpected incomplete cohort'}
  $raw=@(Import-Csv (Join-Path $dir ($process.fixture+'.csv')))
  if(@($raw|Group-Object fixture,kind,sample,phase,stage|Where-Object Count -gt 1).Count){throw 'Duplicate outer identity'}
  if(@($raw|Where-Object{$_.stage-eq 'raw_fallback'-and [long]$_.items-ne 0}).Count){throw 'Projection raw fallback'}
  if($cohort-notlike 'kernel-*'-and $process.status-eq 'completed'-and @($raw|Where-Object{$_.stage-eq 'parse'-and $_.kind-in @('sample','warmup')}).Count-ne 2*([int]$process.samples_requested+[int]$process.warmups)){throw 'Incomplete load/edit/warmup protocol'}
  if($cohort-notlike 'profile-*'-and (Select-String -LiteralPath (Join-Path $dir ($process.fixture+'.stages.log')) -Pattern '^(parser|parse|projection|extension)-')){throw 'Normal build emitted internal markers'}
  $rows+=$raw;$files++
  if($cohort-like 'kernel-*'){
   if([int]$process.samples_requested%2-or $process.layout-ne 'False'){throw 'Kernel cohort must counterbalance an even sample count without layout'}
   $setup=@($raw|Where-Object kind -eq 'meta-setup')
   if(@($setup|Where-Object{$_.stage-eq 'options_bits'-and $_.items-eq '36254'}).Count-ne 1-or @($setup|Where-Object{$_.stage-eq 'edited'-and $_.items-eq '1'}).Count-ne 1){throw 'Kernel option/edit protocol differs'}
   if($cohort-like 'kernel-default*'-and @($setup|Where-Object{$_.stage-eq 'vector_feature'-and $_.items-eq '0'}).Count-ne 1){throw 'Default kernel unexpectedly enabled vector scans'}
   foreach($kind in @('warmup','sample')){
    $count=if($kind-eq 'warmup'){[int]$process.warmups}else{[int]$process.samples_requested}
    for($sample=0;$sample-lt $count;$sample++){
     foreach($variant in @('reference','vendor')){
      $timed=@($raw|Where-Object{$_.kind-eq $kind-and [int]$_.sample-eq $sample-and $_.phase-eq $variant})
      if(($timed.stage-join '|')-ne 'parser_init|decode_events'){throw 'Incomplete kernel timing pair'}
      $order=@($raw|Where-Object{$_.kind-eq ('meta-'+$kind)-and [int]$_.sample-eq $sample-and $_.phase-eq $variant-and $_.stage-eq 'order_index'})
      $first=if($sample%2){'vendor'}else{'reference'}
      if($order.Count-ne 1-or [int]$order[0].items-ne $(if($variant-eq $first){0}else{1})){throw 'Kernel first-position counterbalance differs'}
     }
     $ref=@($raw|Where-Object{$_.kind-eq ('meta-'+$kind)-and [int]$_.sample-eq $sample-and $_.phase-eq 'reference'-and $_.stage-ne 'order_index'}|Select-Object stage,items|ConvertTo-Csv -NoTypeInformation)
     $vendor=@($raw|Where-Object{$_.kind-eq ('meta-'+$kind)-and [int]$_.sample-eq $sample-and $_.phase-eq 'vendor'-and $_.stage-ne 'order_index'}|Select-Object stage,items|ConvertTo-Csv -NoTypeInformation)
     if($ref.Count-ne 4-or (Compare-Object $ref $vendor)){throw 'Kernel event diagnostics differ/missing'}
     if($kind-eq 'sample'){
      foreach($stage in @('parser_init','decode_events')){
       $a=@($raw|Where-Object{$_.kind-eq $kind-and [int]$_.sample-eq $sample-and $_.phase-eq 'reference'-and $_.stage-eq $stage})
       $b=@($raw|Where-Object{$_.kind-eq $kind-and [int]$_.sample-eq $sample-and $_.phase-eq 'vendor'-and $_.stage-eq $stage})
       $kernelPairs+=[pscustomobject]@{cohort=$cohort;fixture=$process.fixture;sample=$sample;first=$first;stage=$stage;reference_ms=[double]$a[0].ns/1e6;vendor_ms=[double]$b[0].ns/1e6;vendor_over_reference=if([double]$a[0].ns-gt 0){[double]$b[0].ns/[double]$a[0].ns}else{$null}}
      }
     }
    }
   }
  }
 }
 $outerGroups+=Audit-Summary $rows @(Import-Csv (Join-Path $dir 'summary.csv'))
 if($cohort-like 'profile-*'){
  & (Join-Path $Repository 'scripts/extract-phase8-parser.ps1') -Directory $dir|Out-Null
  & (Join-Path $Repository 'scripts/extract-phase8-stages.ps1') -Directory $dir -Subsystem parse|Out-Null
  foreach($scope in @('parser','parse')){
   $file=if($scope-eq 'parser'){'parser-metrics.csv'}else{'parse-stages.csv'}
   $inner=@(Import-Csv (Join-Path $dir $file))
   $excluded=if($scope-eq 'parser'){@(Import-Csv (Join-Path $dir 'parser-censored.csv'))}else{@()}
   $innerGroups+=Audit-Summary $inner @(Import-Csv (Join-Path $dir ($scope+'-summary.csv'))) $excluded
   foreach($outer in ($rows|Where-Object{$_.stage-eq 'parse'-and $_.kind-in @('warmup','sample')})){
    $matching=@($inner|Where-Object{$_.fixture-eq $outer.fixture-and $_.kind-eq $outer.kind-and $_.sample-eq $outer.sample-and $_.phase-eq $outer.phase})
    if(@($matching|Group-Object call).Count-ne 1-or ($matching.stage-join '|')-ne ($expected[$scope]-join '|')){throw 'Completed outer missing ordered inner call'}
    $outerCalls++
   }
  }
  $censored=@(Import-Csv (Join-Path $dir 'parser-censored.csv'))
  if($cohort-eq 'profile-censored'){
   if($processes[0].status-ne 'timeout'-or $censored.Count-ne 1){throw 'Actual interrupted phase not preserved'}
   $censors+=$censored.Count
  }elseif($censored.Count){throw 'Unexpected parser censor'}
 }
}
$metaMatches=0
function Compare-Meta($left,$right,$fixture){
 $a=@(Import-Csv (Join-Path $Directory "$left/$fixture.csv")|Where-Object kind -like 'meta-*'|Select-Object fixture,kind,sample,phase,stage,items|ConvertTo-Csv -NoTypeInformation)
 $b=@(Import-Csv (Join-Path $Directory "$right/$fixture.csv")|Where-Object kind -like 'meta-*'|Select-Object fixture,kind,sample,phase,stage,items|ConvertTo-Csv -NoTypeInformation)
 if(Compare-Object $a $b){throw "Metadata differs: $left/$right/$fixture"}
 return $a.Count-1
}
$pairs=@(@('normal-before-warmed','normal-after-warmed'),@('normal-before-10mb','normal-after-10mb'),@('normal-before-core','normal-after-core'),@('profile-before-warmed','profile-after-warmed'),@('profile-before-10mb','profile-after-10mb'),@('registry-control','vendor-control'),@('normal-before-warmed','normal-final-warmed'),@('normal-before-10mb','normal-final-10mb'),@('normal-before-core','normal-final-core'),@('profile-before-warmed','profile-final-warmed'),@('profile-before-10mb','profile-final-10mb'),@('confirm-a1','confirm-b1'),@('confirm-a2','confirm-b2'),@('confirm-final-a1','confirm-final-b1'),@('confirm-final-a2','confirm-final-b2'),@('normal-before-warmed','normal-adaptive-warmed'),@('normal-before-10mb','normal-adaptive-10mb'),@('normal-before-core','normal-adaptive-core'),@('profile-before-warmed','profile-adaptive-warmed'),@('profile-before-10mb','profile-adaptive-10mb'),@('confirm-adaptive-a1','confirm-adaptive-b1'),@('confirm-adaptive-a2','confirm-adaptive-b2'))
$pairs+=@(@('normal-before-warmed','normal-default-warmed'),@('normal-before-10mb','normal-default-10mb'),@('normal-before-core','normal-default-core'),@('profile-before-warmed','profile-default-warmed'),@('profile-before-10mb','profile-default-10mb'),@('confirm-default-a1','confirm-default-b1'),@('confirm-default-a2','confirm-default-b2'))
$comparison=@(foreach($pair in $pairs){
 foreach($p in (Import-Csv (Join-Path $Directory ($pair[0]+'/processes.csv')))){$metaMatches+=Compare-Meta $pair[0] $pair[1] $p.fixture}
 foreach($scope in @('outer','parse','parser')){
  if($scope-ne 'outer'-and $pair[0]-notlike 'profile-*'){continue}
  $file=if($scope-eq 'outer'){'summary.csv'}else{$scope+'-summary.csv'}
  $left=@(Import-Csv (Join-Path $Directory ($pair[0]+'/'+$file)));$right=@(Import-Csv (Join-Path $Directory ($pair[1]+'/'+$file)))
  if($left.Count-ne $right.Count){throw 'Paired group count differs'}
  foreach($a in $left){
   $b=@($right|Where-Object{$_.fixture-eq $a.fixture-and $_.phase-eq $a.phase-and $_.stage-eq $a.stage})
   if($b.Count-ne 1-or $a.completed_samples-ne $b[0].completed_samples){throw 'Unmatched group/sample count'}
   [pscustomobject]@{scope=$scope;cohort_before=$pair[0];cohort_after=$pair[1];fixture=$a.fixture;phase=$a.phase;stage=$a.stage;samples_before=$a.completed_samples;samples_after=$b[0].completed_samples;before_ms=$a.median_ms;after_ms=$b[0].median_ms;before_over_after=if([double]$b[0].median_ms-gt 0){[double]$a.median_ms/[double]$b[0].median_ms}else{$null}}
  }
  if($scope-eq 'parser'){
   $a=@(Import-Csv (Join-Path $Directory ($pair[0]+'/parser-metrics.csv'))|Select-Object fixture,kind,sample,phase,stage,calls|ConvertTo-Csv -NoTypeInformation)
   $b=@(Import-Csv (Join-Path $Directory ($pair[1]+'/parser-metrics.csv'))|Select-Object fixture,kind,sample,phase,stage,calls|ConvertTo-Csv -NoTypeInformation)
   if(Compare-Object $a $b){throw 'Parser measured work count changed'}
   $workMatches+=$a.Count-1
  }
 }
})
foreach($pair in @(@('normal-before-warmed','profile-before-warmed'),@('normal-before-10mb','profile-before-10mb'),@('normal-after-warmed','profile-after-warmed'),@('normal-after-10mb','profile-after-10mb'),@('normal-final-warmed','profile-final-warmed'),@('normal-final-10mb','profile-final-10mb'),@('normal-adaptive-warmed','profile-adaptive-warmed'),@('normal-adaptive-10mb','profile-adaptive-10mb'),@('normal-default-warmed','profile-default-warmed'),@('normal-default-10mb','profile-default-10mb'))){
 foreach($p in (Import-Csv (Join-Path $Directory ($pair[0]+'/processes.csv')))){$metaMatches+=Compare-Meta $pair[0] $pair[1] $p.fixture}
}
$comparison|Export-Csv (Join-Path $Directory 'comparison.csv') -NoTypeInformation -Encoding utf8
$kernelPairs|Export-Csv (Join-Path $Directory 'kernel-pairs.csv') -NoTypeInformation -Encoding utf8
function Median($values){$sorted=@($values|Sort-Object);$m=[int][Math]::Floor($sorted.Count/2);if($sorted.Count%2){return $sorted[$m]}else{return ($sorted[$m-1]+$sorted[$m])/2}}
$kernelComparison=@(foreach($g in ($kernelPairs|Group-Object cohort,fixture,stage)){
 $f=$g.Group[0]
 [pscustomobject]@{cohort=$f.cohort;fixture=$f.fixture;stage=$f.stage;pairs=$g.Count;reference_median_ms=(Median @($g.Group.reference_ms));vendor_median_ms=(Median @($g.Group.vendor_ms));median_paired_vendor_over_reference=(Median @($g.Group.vendor_over_reference))}
})
$kernelComparison|Export-Csv (Join-Path $Directory 'kernel-comparison.csv') -NoTypeInformation -Encoding utf8
[pscustomobject]@{outer_summary_groups=$outerGroups;internal_summary_groups=$innerGroups;unique_fixture_files=$files;validated_outer_links_including_warmups=$outerCalls;matching_metadata_rows=$metaMatches;matching_parser_work_rows=$workMatches;timing_comparisons=$comparison.Count;kernel_paired_stage_observations=$kernelPairs.Count;kernel_comparison_groups=$kernelComparison.Count;censored_vendor_phases=$censors}|ConvertTo-Json|Set-Content (Join-Path $Directory 'verification.json') -Encoding utf8
Get-Content (Join-Path $Directory 'verification.json')
$comparison|Where-Object{$_.scope-eq 'outer'-and $_.cohort_before-like 'normal-*'-and $_.phase-eq 'edit'-and $_.stage-eq 'parse'}|Format-Table fixture,before_ms,after_ms,before_over_after -AutoSize
