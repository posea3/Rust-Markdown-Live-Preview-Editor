#Requires -Version 7.0
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))) ('target/allocation-trace-regressions-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force|Out-Null
$outer='begin,mixed-1mb,sample,0,load,parse'
$counts=@(
 'alloc-metric,1,source_text,1,0,0,100,0,0',
 'alloc-metric,1,parser_init,2,0,1,200,0,20',
 'alloc-metric,1,decode_events,3,1,1,300,10,-5',
 'alloc-metric,1,syntax_and_parser_drop,4,2,2,400,20,30',
 'alloc-metric,1,source_drop,0,1,0,0,100,0',
 'alloc-metric,1,total,10,4,4,1000,130,45')
$shape='alloc-shape,1,10,15,3,128,80,0'
$outerCount='alloc-outer,mixed-1mb,sample,0,load,parse,10,4,4,1000,130,45'
$pending=@($outer,'alloc-begin,1,streaming')
$partial=$pending+$counts+@($shape)
$full=$partial+@('alloc-end,1,complete',$outerCount)
$warmup=@($full|ForEach-Object{($_-replace '^alloc-(begin|metric|shape|end),1,','alloc-$1,2,')-replace ',sample,0,',',warmup,0,'})
$cases=@(
 @{Name='complete';Lines=$full;Status='completed';Outer=$true;ParseRows=6;OuterRows=1;Censors=0;Summary=42;Newline=$true},
 @{Name='outer-only';Lines=@($outer,$outerCount);Status='completed';Outer=$true;Inner=$false;ParseRows=0;OuterRows=1;Censors=0;Summary=6;Newline=$true},
 @{Name='warmup-and-sample';Lines=$warmup+$full;Status='completed';Outer=$true;Warmup=$true;ParseRows=12;OuterRows=2;Censors=0;Summary=42;Newline=$true},
 @{Name='pending-call';Lines=$pending;Status='timeout';ParseRows=0;OuterRows=0;Censors=2;Summary=0;Newline=$true},
 @{Name='partial-counts';Lines=$partial;Status='memory_limit';ParseRows=6;OuterRows=0;Censors=2;Summary=0;Newline=$true},
 @{Name='dropped-call';Lines=$partial+@('alloc-end,1,dropped');Status='failed';ParseRows=6;OuterRows=0;Censors=2;Summary=0;Newline=$true},
 @{Name='torn-metric';Lines=$pending+@($counts[0],'alloc-metric,1,parser_init,2,');Status='timeout';ParseRows=1;OuterRows=0;Censors=2;Summary=0;Newline=$false},
 @{Name='torn-end';Lines=$partial+@('alloc-end,1,com');Status='timeout';ParseRows=6;OuterRows=0;Censors=2;Summary=0;Newline=$false},
 @{Name='known-begin-no-newline';Lines=$pending;Status='timeout';ParseRows=0;OuterRows=0;Censors=2;Summary=0;Newline=$false},
 @{Name='unknown-begin-prefix';Lines=@($outer,'alloc-begin,1,st');Status='timeout';ParseRows=0;OuterRows=0;Censors=1;Summary=0;Unknown=1;Newline=$false},
 @{Name='torn-later-outer';Lines=$full+@('begin,mixed-1');Status='timeout';Outer=$true;ParseRows=6;OuterRows=1;Censors=0;Summary=42;Unknown=1;Newline=$false},
 @{Name='torn-outer-stage-empty';Lines=$full+@('begin,mixed-1mb,sample,0,edit,');Status='timeout';Outer=$true;ParseRows=6;OuterRows=1;Censors=0;Summary=42;Unknown=1;Newline=$false},
 @{Name='torn-outer-stage-prefix';Lines=$full+@('begin,mixed-1mb,sample,0,edit,pa');Status='timeout';Outer=$true;ParseRows=6;OuterRows=1;Censors=0;Summary=42;Unknown=1;Newline=$false},
 @{Name='known-outer-stage-no-newline';Lines=$full+@('begin,mixed-1mb,sample,0,edit,parse');Status='timeout';Outer=$true;ParseRows=6;OuterRows=1;Censors=1;Summary=42;Unknown=0;Newline=$false},
 @{Name='reject-torn-outer-stage';Lines=$full+@('begin,mixed-1mb,sample,0,edit,wut');Status='timeout';Outer=$true;Reject=$true;Newline=$false},
 @{Name='reject-interior-stage-prefix';Lines=$full+@('begin,mixed-1mb,sample,0,edit,pa');Status='completed';Outer=$true;Reject=$true;Newline=$true},
 @{Name='torn-stdout-stage';Lines=$full+@('begin,mixed-1mb,sample,0,edit,parse');Status='timeout';Outer=$true;CsvTail='mixed-1mb,sample,0,edit,par';ParseRows=6;OuterRows=1;Censors=1;Summary=42;Unknown=1;Newline=$true},
 @{Name='torn-stdout-duration';Lines=$full+@('begin,mixed-1mb,sample,0,edit,parse');Status='timeout';Outer=$true;CsvTail='mixed-1mb,sample,0,edit,parse,12';ParseRows=6;OuterRows=1;Censors=1;Summary=42;Unknown=1;Newline=$true},
 @{Name='torn-stdout-full-row';Lines=$full+@('begin,mixed-1mb,sample,0,edit,parse');Status='timeout';Outer=$true;CsvTail='mixed-1mb,sample,0,edit,parse,100,0';ParseRows=6;OuterRows=1;Censors=1;Summary=42;Unknown=1;Newline=$true},
 @{Name='interrupted-setup-mode';Lines=$full;Status='completed';Outer=$true;ExtraSetup='mode';ParseRows=6;OuterRows=1;Censors=0;Summary=42;Unknown=1;Newline=$true},
 @{Name='interrupted-setup-header';Lines=$full;Status='completed';Outer=$true;ExtraSetup='header';ParseRows=6;OuterRows=1;Censors=0;Summary=42;Unknown=1;Newline=$true},
 @{Name='interrupted-setup-before-mode';Lines=$full;Status='completed';Outer=$true;ExtraSetup='before-mode';ParseRows=6;OuterRows=1;Censors=0;Summary=42;Unknown=1;Newline=$true},
 @{Name='torn-foreign';Lines=$full+@('begin,mixed-1mb,sample,0,load,projection','p');Status='timeout';Outer=$true;ParseRows=6;OuterRows=1;Censors=1;Summary=42;Newline=$false},
 @{Name='inner-complete-outer-open';Lines=$partial+@('alloc-end,1,complete');Status='timeout';ParseRows=6;OuterRows=0;Censors=1;Summary=36;Newline=$true},
 @{Name='reject-missing-warmup';Lines=$full;Status='completed';Outer=$true;Warmup=$true;Reject=$true;Newline=$true},
 @{Name='reject-missing-stage';Lines=@($full|Where-Object{$_-notlike 'alloc-metric,1,parser_init,*'});Status='completed';Outer=$true;Reject=$true;Newline=$true},
 @{Name='reject-counter-sum';Lines=@($full|ForEach-Object{$_-replace 'total,10,4,4,1000','total,10,4,4,999'});Status='completed';Outer=$true;Reject=$true;Newline=$true},
 @{Name='reject-negative-allocation';Lines=@($full|ForEach-Object{$_-replace 'source_text,1,','source_text,-1,'});Status='completed';Outer=$true;Reject=$true;Newline=$true},
 @{Name='reject-changed-id';Lines=@($full|ForEach-Object{$_-replace '^alloc-metric,1,decode_events,','alloc-metric,2,decode_events,'});Status='completed';Outer=$true;Reject=$true;Newline=$true},
 @{Name='reject-orphan-before-later-stage';Lines=$full+@('begin,mixed-1mb,sample,0,load,projection');Status='timeout';Reject=$true;Newline=$true},
 @{Name='reject-completed-process-partial';Lines=$partial;Status='completed';Outer=$true;Reject=$true;Newline=$true},
 @{Name='reject-torn-fixture';Lines=$full+@('begin,other');Status='timeout';Outer=$true;Reject=$true;Newline=$false},
 @{Name='reject-uncalibrated-mode';Lines=$full;Status='completed';Outer=$true;Counter=$false;Reject=$true;Newline=$true},
 @{Name='reject-duplicate-outer';Lines=$full+@($outerCount);Status='completed';Outer=$true;Reject=$true;Newline=$true}
)
$failures=@()
foreach($case in $cases){
 $dir=Join-Path $root $case.Name;New-Item -ItemType Directory -Path $dir|Out-Null
 [pscustomobject]@{fixture='mixed-1mb';status=$case.Status}|Export-Csv (Join-Path $dir 'processes.csv') -NoTypeInformation
 $counter=if($case.ContainsKey('Counter')){[int]$case.Counter}else{1}
 $inner=if($case.ContainsKey('Inner')){[int]$case.Inner}else{1}
 $rows=@([pscustomobject]@{fixture='mixed-1mb';kind='meta-setup';sample=0;phase='setup';stage='allocation_counter';ns=0;items=$counter},[pscustomobject]@{fixture='mixed-1mb';kind='meta-setup';sample=0;phase='setup';stage='allocation_detail';ns=0;items=$inner})
 if($case.Outer){$rows+=[pscustomobject]@{fixture='mixed-1mb';kind='sample';sample=0;phase='load';stage='parse';ns=100;items=0}}
 if($case.Warmup){$rows+=[pscustomobject]@{fixture='mixed-1mb';kind='warmup';sample=0;phase='load';stage='parse';ns=100;items=0}}
 $rows|Export-Csv (Join-Path $dir 'mixed-1mb.csv') -NoTypeInformation
 if($case.ContainsKey('CsvTail')){[IO.File]::AppendAllText((Join-Path $dir 'mixed-1mb.csv'),$case.CsvTail)}
 $log=$case.Lines-join "`n";if($case.Newline){$log+="`n"};[IO.File]::WriteAllText((Join-Path $dir 'mixed-1mb.stages.log'),$log)
 if($case.ContainsKey('ExtraSetup')){
  @([pscustomobject]@{fixture='mixed-1mb';status=$case.Status},[pscustomobject]@{fixture='mixed-10mb';status='timeout'})|Export-Csv (Join-Path $dir 'processes.csv') -NoTypeInformation
  $header="fixture,kind,sample,phase,stage,ns,items`n"
  $setup=switch($case.ExtraSetup){'mode'{$header+'mixed-10mb,meta-setup,0,setup,allocation_counter,0,1'}'header'{'fixture,kind,sam'}'before-mode'{$header+"mixed-10mb,meta-setup,0,setup,schema_version,0,2`n"}}
  [IO.File]::WriteAllText((Join-Path $dir 'mixed-10mb.csv'),$setup)
  [IO.File]::WriteAllText((Join-Path $dir 'mixed-10mb.stages.log'),'')
 }
 try{
  $rejected=$false
  try{$result=& (Join-Path $PSScriptRoot '../extract-phase8-allocations.ps1') -Directory $dir|ConvertFrom-Json}catch{$rejected=$true;$reason=$_.Exception.Message}
  if($case.Reject){if(-not $rejected){throw 'Invalid trace accepted'}}else{
   if($rejected){throw ('Valid trace rejected: '+$reason)}
   $parse=@(Import-Csv (Join-Path $dir 'allocation-parse.csv'));$outerRows=@(Import-Csv (Join-Path $dir 'allocation-outer.csv'));$summary=@(Import-Csv (Join-Path $dir 'allocation-summary.csv'))
   if($parse.Count-ne $case.ParseRows-or $outerRows.Count-ne $case.OuterRows){throw 'Lost/fabricated raw counter rows'}
   if(@(Import-Csv (Join-Path $dir 'allocation-censored.csv')).Count-ne $case.Censors){throw 'Lost/fabricated censor'}
   if($summary.Count-ne $case.Summary){throw 'Incomplete calls biased completed summaries or complete counts were lost'}
   if($case.ContainsKey('Unknown')-and $result.unidentified_tails-ne $case.Unknown){throw 'Incomplete marker invented/lost an identity'}
   if($summary|Where-Object{[int]$_.completed_samples-ne 1}){throw 'Warmups or incomplete calls entered sample counts'}
   $negative=@($summary|Where-Object{$_.scope-eq 'parse'-and $_.stage-eq 'decode_events'-and $_.metric-eq 'bytes_reallocated'})
   if($negative.Count-and [double]$negative[0].median-ne -5){throw 'Signed shrink delta lost'}
  }
  'PASS: '+$case.Name
 }catch{$failures+=$case.Name+': '+$_.Exception.Message;'FAIL: '+$failures[-1]}
}
if($failures.Count){throw ($failures-join "`n")}
'Allocation extraction regressions passed; evidence: '+$root
