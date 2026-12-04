#Requires -Version 7.0
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))) ('target/parser-trace-regressions-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force | Out-Null
$init=@('init_total','init_setup','block_scan','line_scan')
$decode=@('event_next','inline_pass1','emphasis','emit_event')
$outer='begin,mixed-1mb,sample,0,load,parse'
$initLines=@('parser-begin,1,init')+@($init|ForEach-Object{'parser-metric,1,'+$_+',10,1'})+@('parser-end,1,init,complete')
$full=@($outer)+$initLines+@('parser-begin,1,decode')+@($decode|ForEach-Object{'parser-metric,1,'+$_+',20,2'})+@('parser-end,1,decode,complete')
$partialDecode=@($full[0..($full.Count-2)])
$cases=@(
 @{Name='complete';Lines=$full;Status='completed';Outer=$true;Rows=8;Censors=0;Newline=$true},
 @{Name='pending-decode';Lines=@($outer)+$initLines+@('parser-begin,1,decode');Status='timeout';Rows=4;Censors=1;Newline=$true},
 @{Name='pending-init';Lines=@($outer,'parser-begin,1,init');Status='memory_limit';Rows=0;Censors=1;Newline=$true},
 @{Name='complete-begin-no-newline';Lines=@($outer,'parser-begin,1,init');Status='timeout';Rows=0;Censors=1;Newline=$false},
 @{Name='vendor-complete-outer-open';Lines=$full+@('parse-begin,1,build_tree');Status='timeout';Rows=8;Censors=0;Newline=$true},
 @{Name='reject-orphan-vendor-before-later-timeout';Lines=$full+@('begin,mixed-1mb,sample,0,edit,parse','parser-begin,2,init');Status='timeout';Reject=$true;Newline=$true},
 @{Name='torn-end';Lines=@($outer)+$initLines+@('parser-begin,1,decode','parser-end,1,decode,com');Status='timeout';Rows=4;Censors=1;Newline=$false},
 @{Name='torn-foreign';Lines=$full+@('begin,mixed-1mb,sample,0,load,projection','p');Status='timeout';Outer=$true;Rows=8;Censors=0;Newline=$false},
 @{Name='torn-outer-after-complete';Lines=$full+@('begin,mixed-1');Status='timeout';Outer=$true;Rows=8;Censors=0;Unknown=1;Newline=$false},
 @{Name='torn-outer-tag-after-complete';Lines=$full+@('beg');Status='timeout';Outer=$true;Rows=8;Censors=0;Unknown=1;Newline=$false},
 @{Name='reject-interior-malformed-outer';Lines=$full+@('begin,mixed-1','begin,mixed-1mb,sample,0,load,projection');Status='timeout';Outer=$true;Reject=$true;Newline=$true},
 @{Name='reject-torn-outer-fixture';Lines=$full+@('begin,other');Status='timeout';Outer=$true;Reject=$true;Newline=$false},
 @{Name='torn-dropped-end';Lines=$partialDecode+@('parser-end,1,decode,drop');Status='failed';Rows=8;SummaryRows=4;Censors=1;Newline=$false},
 @{Name='dropped-decode';Lines=$partialDecode+@('parser-end,1,decode,dropped');Status='failed';Rows=8;SummaryRows=4;Censors=1;Newline=$true},
 @{Name='torn-init-end';Lines=@($outer)+@($initLines[0..($initLines.Count-2)])+@('parser-end,1,init,com');Status='timeout';Rows=4;SummaryRows=0;Censors=1;Newline=$false},
 @{Name='mixed-complete-and-dropped';Lines=$full+@('begin,mixed-1mb,sample,1,load,parse')+@($initLines|ForEach-Object{$_-replace ',1,',',2,'})+@('parser-begin,2,decode')+@($decode|ForEach-Object{'parser-metric,2,'+$_+',999999,2'})+@('parser-end,2,decode,dropped');Status='failed';Outer=$true;Rows=16;SummaryRows=8;InitSamples=2;DecodeSamples=1;Censors=1;Newline=$true},
 @{Name='reject-torn-dropped-init';Lines=@($outer)+@($initLines[0..($initLines.Count-2)])+@('parser-end,1,init,drop');Status='failed';Reject=$true;Newline=$false},
 @{Name='reject-missing-warmup';Lines=$full;Status='completed';Outer=$true;Warmup=$true;Reject=$true;Newline=$true},
 @{Name='reject-missing-metric';Lines=@($full|Where-Object{$_-notlike 'parser-metric,1,line_scan,*'});Status='completed';Outer=$true;Reject=$true;Newline=$true},
 @{Name='reject-changed-id';Lines=@($outer)+$initLines+@('parser-begin,2,decode');Status='timeout';Reject=$true;Newline=$true},
 @{Name='reject-early-drop';Lines=@($outer)+$initLines+@('parser-begin,1,decode')+@($decode|ForEach-Object{'parser-metric,1,'+$_+',20,2'})+@('parser-end,1,decode,dropped');Status='completed';Outer=$true;Reject=$true;Newline=$true},
 @{Name='reject-negative-metric';Lines=@($full|ForEach-Object{$_-replace 'parser-metric,1,line_scan,10,1','parser-metric,1,line_scan,-1,1'});Status='completed';Outer=$true;Reject=$true;Newline=$true}
)
$failures=@()
foreach($case in $cases){
 $dir=Join-Path $root $case.Name
 New-Item -ItemType Directory -Path $dir | Out-Null
 [pscustomobject]@{fixture='mixed-1mb';status=$case.Status}|Export-Csv (Join-Path $dir 'processes.csv') -NoTypeInformation
 $rows=@()
 if($case.Outer){$rows+=[pscustomobject]@{fixture='mixed-1mb';kind='sample';sample=0;phase='load';stage='parse';ns=100;items=0}}
 if($case.Warmup){$rows+=[pscustomobject]@{fixture='mixed-1mb';kind='warmup';sample=0;phase='load';stage='parse';ns=100;items=0}}
 if($rows.Count){$rows|Export-Csv (Join-Path $dir 'mixed-1mb.csv') -NoTypeInformation}else{'fixture,kind,sample,phase,stage,ns,items'|Set-Content (Join-Path $dir 'mixed-1mb.csv')}
 $log=$case.Lines -join "`n"
 if($case.Newline){$log+="`n"}
 [IO.File]::WriteAllText((Join-Path $dir 'mixed-1mb.stages.log'),$log)
 try{
  $rejected=$false
  try{$result=& (Join-Path $PSScriptRoot '../extract-phase8-parser.ps1') -Directory $dir|ConvertFrom-Json}catch{$rejected=$true;$reason=$_.Exception.Message}
  if($case.Reject){if(-not $rejected){throw 'Invalid transcript accepted'}}else{
   if($rejected){throw ('Valid transcript rejected: '+$reason)}
   if(@(Import-Csv (Join-Path $dir 'parser-metrics.csv')).Count-ne $case.Rows){throw 'Lost/fabricated metric rows'}
   if(@(Import-Csv (Join-Path $dir 'parser-censored.csv')).Count-ne $case.Censors){throw 'Lost/fabricated censor'}
   $summary=@(Import-Csv (Join-Path $dir 'parser-summary.csv'))
   $expectedSummary=if($case.ContainsKey('SummaryRows')){$case.SummaryRows}else{$case.Rows}
   if($summary.Count-ne $expectedSummary){throw 'Incomplete segments entered completed summary or completed metrics were lost'}
   if($case.ContainsKey('Unknown')-and $result.unidentified_tails-ne $case.Unknown){throw 'Torn marker invented/lost an identity'}
   foreach($item in $summary){
    if($case.ContainsKey('InitSamples')-and $item.stage-in $init-and [int]$item.completed_samples-ne $case.InitSamples){throw 'Completed initialization count differs'}
    if($case.ContainsKey('DecodeSamples')-and $item.stage-in $decode-and ([int]$item.completed_samples-ne $case.DecodeSamples-or [double]$item.median_ms-ne 0.00002)){throw 'Partial decoder biased completed statistics'}
   }
  }
  'PASS: '+$case.Name
 }catch{$failures+=$case.Name+': '+$_.Exception.Message;'FAIL: '+$failures[-1]}
}
if($failures.Count){throw ($failures-join "`n")}
'Parser extraction regressions passed; evidence: '+$root
