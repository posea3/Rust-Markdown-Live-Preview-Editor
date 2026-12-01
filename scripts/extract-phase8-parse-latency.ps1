#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
foreach($file in @('latency-timings.csv','latency-summary.csv','latency-identity.json')){Remove-Item -LiteralPath (Join-Path $Directory $file) -Force -ErrorAction SilentlyContinue}
function Integer($text){$value=0L;if($text-cnotmatch '^[0-9]+$'-or -not [long]::TryParse($text,[ref]$value)){throw 'Invalid latency integer'};return $value}
function Digest($text){$value=0UL;if($text-cnotmatch '^[0-9]+$'-or -not [UInt64]::TryParse($text,[ref]$value)){throw 'Invalid latency digest'};return $text}
function Lines($name){$text=[IO.File]::ReadAllText((Join-Path $Directory $name));if(-not $text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'Unconfirmed latency tail'};$text=$text.Replace("`r`n","`n");return ,@($text.Substring(0,$text.Length-1)-split "`n")}
function Median($values){$sorted=@($values|Sort-Object);$mid=[int][Math]::Floor($sorted.Count/2);if($sorted.Count%2){return $sorted[$mid]};return ([decimal]$sorted[$mid-1]+[decimal]$sorted[$mid])/2}
$processes=@(Import-Csv (Join-Path $Directory 'process.csv'));if($processes.Count-ne 1){throw 'One latency process required'};$process=$processes[0]
if($process.status-cne 'completed'-or $process.exit_code-cne '0'){throw 'Incomplete latency process; raw records retained'}
$samples=Integer $process.samples;$warmups=Integer $process.warmups
if($samples-lt 1-or $samples-gt 50-or $warmups-gt 10-or $process.role-cnotin @('normal','stage')-or $process.binary_sha256-cnotmatch '^[a-fA-F0-9]{64}$'){throw 'Invalid latency process identity'}
$elapsed=0.0;if(-not [double]::TryParse($process.elapsed_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$elapsed)-or -not [double]::IsFinite($elapsed)-or $elapsed-le 0){throw 'Invalid process elapsed time'}
if($process.cpu_complete-ceq 'True'){$cpu=0.0;if(-not [double]::TryParse($process.cpu_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$cpu)-or -not [double]::IsFinite($cpu)-or $cpu-lt 0){throw 'Invalid process CPU time'}}elseif($process.cpu_complete-cne 'False'-or $process.cpu_ms-cne ''){throw 'Unknown CPU observation status'}
$lines=Lines kernel.csv
if($lines.Count-ne 2+$samples+$warmups){throw 'Latency stdout membership differs'}
$meta=$lines[0]-split ',';$layout=$lines[1]-split ','
if($meta[0]-cne 'meta'-or ($meta[1]-ceq '1'-and $meta.Count-ne 9)-or ($meta[1]-ceq '2'-and ($meta.Count-ne 10-or $meta[9]-cnotin @('batch','between')))-or $meta[1]-cnotin @('1','2')-or $meta[2]-cne $process.fixture-or $meta[3]-cne $process.role-or (Integer $meta[7])-ne $samples-or (Integer $meta[8])-ne $warmups){throw 'Latency header differs'}
$expectedBytes=switch($meta[2]){mixed-10kb{10001}mixed-100kb{100001}mixed-1mb{1000001}mixed-10mb{10000001}single-line{2666666}metadata-dense{1000011}default{throw 'Unknown latency fixture'}}
if((Integer $meta[4])-ne $expectedBytes){throw 'Latency source byte count differs'}
$sourceDigest=Digest $meta[5];$syntaxDigest=Digest $meta[6]
if($layout.Count-ne 3-or $layout[0]-cne 'layout'-or (Integer $layout[1])-notin @(28,48)-or (Integer $layout[2])-lt 1){throw 'Invalid latency layout'}
$rows=@();$expectedMarkers=@('begin,verify,0');$offset=2;$sum=[decimal]0
foreach($kind in @('warmup','sample')){$count=if($kind-ceq 'warmup'){$warmups}else{$samples};for($index=0;$index-lt $count;$index++){
 $p=$lines[$offset++]-split ','
 if($p.Count-ne 5-or $p[0]-cne 'timing'-or $p[1]-cne $kind-or $p[2]-cne [string]$index){throw 'Latency timing identity differs'}
 $parse=Integer $p[3];$drop=Integer $p[4];if($parse-le 0){throw 'Empty parse interval'};$sum+=$parse+$drop
 $rows+=[pscustomobject][ordered]@{fixture=$meta[2];role=$meta[3];kind=$kind;sample=$index;parse_ns=$parse;drop_ns=$drop;source_text='';parser_init='';stream_tree='';source_drop='';total=''}
 $expectedMarkers+=@("begin,$kind,$index")
}}
if($sum-gt [decimal]$elapsed*1000000){throw 'Latency intervals exceed process wall time'}
if($process.affinity_mask-notin @($null,'','0')){
 $mask=Integer $process.affinity_mask
 if((Integer $process.observed_affinity_mask)-ne $mask){throw 'Requested child affinity was not observed'}
 $applied=0.0;if(-not [double]::TryParse($process.affinity_applied_ms,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$applied)-or -not [double]::IsFinite($applied)-or $applied-lt 0){throw 'Invalid affinity application time'}
 $warm=[decimal]0;foreach($row in ($rows|Where-Object kind -CEQ warmup)){$warm+=$row.parse_ns+$row.drop_ns}
 if($process.affinity_mode-ceq 'inherited'){
  if($applied-ne 0-or (Integer $process.launcher_affinity_before)-ne (Integer $process.launcher_affinity_after)){throw 'Inherited launcher affinity was not restored'}
 }elseif($process.affinity_mode-notin @($null,'')){throw 'Unknown affinity mode'}elseif($warm-eq 0-or [decimal]$applied*1000000-ge $warm){throw 'Affinity not proven before measured samples'}
}
$log=Lines kernel.log;$cursor=0;$stageFields=@('source_text','parser_init','stream_tree','source_drop','total')
for($index=0;$index-lt $expectedMarkers.Count;$index++){
 if($cursor-ge $log.Count-or $log[$cursor++]-cne $expectedMarkers[$index]){throw 'Latency begin marker differs'}
 if($process.role-ceq 'stage'){
  if($cursor-ge $log.Count){throw 'Missing streaming stage record'};$p=$log[$cursor++]-split ','
  if($p.Count-ne 7-or $p[0]-cne 'stream-parse'-or $p[1]-cne [string]($index+1)){throw 'Streaming stage identity differs'}
  $values=@(foreach($field in 2..6){Integer $p[$field]})
  if([decimal]$values[0]+$values[1]+$values[2]+$values[3]-ne $values[4]){throw 'Streaming stages do not partition total'}
  if($index){if($values[4]-gt $rows[$index-1].parse_ns){throw 'Streaming total exceeds outer interval'};for($n=0;$n-lt 5;$n++){$rows[$index-1].($stageFields[$n])=$values[$n]}}
 }
}
if($cursor-ne $log.Count){throw 'Unexpected latency stderr records'}
$summary=@();$fields=@('parse_ns','drop_ns');if($process.role-ceq 'stage'){$fields+=$stageFields}
foreach($field in $fields){$values=@($rows|Where-Object kind -CEQ sample|ForEach-Object {[decimal]$_.$field});$summary+=[pscustomobject]@{fixture=$meta[2];role=$meta[3];stage=$field;samples=$values.Count;min_ns=($values|Measure-Object -Minimum).Minimum;median_ns=(Median $values);max_ns=($values|Measure-Object -Maximum).Maximum}}
$rows|Export-Csv (Join-Path $Directory 'latency-timings.csv') -NoTypeInformation
$summary|Export-Csv (Join-Path $Directory 'latency-summary.csv') -NoTypeInformation
[ordered]@{fixture=$meta[2];role=$meta[3];source_bytes=$meta[4];source_digest=$sourceDigest;syntax_digest=$syntaxDigest;node_bytes=$layout[1];root_children=$layout[2];samples=$samples;warmups=$warmups;output_mode=$(if($meta[1]-ceq '1'){'between'}else{$meta[9]})}|ConvertTo-Json|Set-Content (Join-Path $Directory 'latency-identity.json')
Write-Output "Latency extraction: $($rows.Count) complete timing pairs, $($summary.Count) sample groups"
