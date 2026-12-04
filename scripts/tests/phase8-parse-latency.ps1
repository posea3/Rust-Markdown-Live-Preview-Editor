#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$root=Join-Path $repo ('target/phase-08-parse-latency/collector-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $root|Out-Null
$collector=Join-Path $repo 'scripts/extract-phase8-parse-latency.ps1'
$normal="meta,1,mixed-10kb,normal,10001,123,456,2,1`nlayout,48,10`ntiming,warmup,0,10000,1000`ntiming,sample,0,10000,1000`ntiming,sample,1,12000,2000`n"
$markers=@('begin,verify,0','begin,warmup,0','begin,sample,0','begin,sample,1')
$stage=$normal.Replace(',normal,',',stage,')
$stageLog=(@(for($i=0;$i-lt 4;$i++){$markers[$i];"stream-parse,$($i+1),1,2,6,1,10"})-join "`n")+"`n"
function Fixture($name,$csv,$log,$mode='normal'){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 [pscustomobject]@{fixture='mixed-10kb';role=$mode;samples=2;warmups=1;status='completed';exit_code=0;elapsed_ms=100;cpu_ms=10;cpu_complete='True';observed_peak_working_set_bytes=1000;binary_sha256=('A'*64)}|Export-Csv (Join-Path $dir 'process.csv') -NoTypeInformation
 [IO.File]::WriteAllText((Join-Path $dir 'kernel.csv'),$csv);[IO.File]::WriteAllText((Join-Path $dir 'kernel.log'),$log);return $dir
}
function Run($dir,$reject=$false){$failure=$null;try{& $collector -Directory $dir|Out-Null}catch{$failure=$_.Exception.Message};if(($null-ne $failure)-ne $reject){throw "Unexpected $dir rejection=$failure expected=$reject"};$script:cases++}
$cases=0;$normalLog=($markers-join "`n")+"`n"
$good=Fixture normal $normal $normalLog;Run $good
$summary=@(Import-Csv (Join-Path $good 'latency-summary.csv'))
if($summary.Count-ne 2-or $summary[0].samples-ne 2-or [decimal]$summary[0].median_ns-ne 11000){throw 'Valid medians differ'}
Run (Fixture stage $stage $stageLog stage)
Run (Fixture crlf ($stage.Replace("`n","`r`n")) ($stageLog.Replace("`n","`r`n")) stage)
Run (Fixture batch ($normal.Replace('meta,1,','meta,2,').Replace(',2,1',',2,1,batch')) $normalLog)
Run (Fixture output-mode ($normal.Replace('meta,1,','meta,2,').Replace(',2,1',',2,1,unknown')) $normalLog) $true
foreach($case in @(
 @('missing',$normal.Replace("timing,sample,1,12000,2000`n",''),$normalLog),
 @('duplicate',$normal.Replace('timing,sample,1,','timing,sample,0,'),$normalLog),
 @('nan',$normal.Replace('12000','NaN'),$normalLog),@('negative',$normal.Replace('12000','-1'),$normalLog),
 @('torn',$normal.TrimEnd("`n"),$normalLog),@('bytes',$normal.Replace('10001','10000'),$normalLog),
 @('layout',$normal.Replace('layout,48','layout,0'),$normalLog),
 @('header',($normal+"meta,1,mixed-10kb,normal,10001,123,456,2,1`n"),$normalLog),
 @('extra-log',$normal,($normalLog+"unexpected`n")),
 @('missing-begin',$normal,$normalLog.Replace("begin,sample,1`n",'')),
 @('mode',$normal.Replace(',normal,',',stage,'),$normalLog)
)){Run (Fixture $case[0] $case[1] $case[2]) $true}
foreach($case in @(
 @('stage-sum',$stageLog.Replace(',1,2,6,1,10',',1,2,6,1,11')),
 @('stage-id',$stageLog.Replace('stream-parse,4,','stream-parse,3,')),
 @('stage-missing',$stageLog.Replace("stream-parse,4,1,2,6,1,10`n",'')),
 @('stage-outer',$stageLog.Replace(',1,2,6,1,10',',10000,20000,60000,10000,100000'))
)){Run (Fixture $case[0] $stage $case[1] stage) $true}
$pinned=Fixture pinned $normal $normalLog;$p=Import-Csv (Join-Path $pinned 'process.csv');$p|Add-Member affinity_mask 1;$p|Add-Member observed_affinity_mask 1;$p|Add-Member affinity_applied_ms '0.001';$p|Export-Csv (Join-Path $pinned 'process.csv') -NoTypeInformation;Run $pinned
$p.observed_affinity_mask=2;$p|Export-Csv (Join-Path $pinned 'process.csv') -NoTypeInformation;Run $pinned $true
$p.observed_affinity_mask=1;$p.affinity_applied_ms='100';$p|Export-Csv (Join-Path $pinned 'process.csv') -NoTypeInformation;Run $pinned $true
$p.affinity_applied_ms='0';$p|Add-Member affinity_mode inherited;$p|Add-Member launcher_affinity_before 15;$p|Add-Member launcher_affinity_after 15;$p|Export-Csv (Join-Path $pinned 'process.csv') -NoTypeInformation;Run $pinned
$p.launcher_affinity_after=1;$p|Export-Csv (Join-Path $pinned 'process.csv') -NoTypeInformation;Run $pinned $true
$p=Import-Csv (Join-Path $good 'process.csv');$p.status='timeout';$p.exit_code=-1;$p|Export-Csv (Join-Path $good 'process.csv') -NoTypeInformation;Run $good $true
if(Test-Path (Join-Path $good 'latency-summary.csv')){throw 'Failed reanalysis left a completed summary'}
Write-Output "PASS: $cases parse latency protocol cases ($root)"
