#Requires -Version 7.3
function Assert-Phase8MetadataEnvelope { param($Capture,$Process)
 $c=$Capture;$p=$Process
 foreach($key in 'schema','protocol','pid','iterations','warmups'){
  if($c[$key]-isnot[int]-and $c[$key]-isnot[long]){throw 'Metadata capture integer type differs'}
 }
 $version=$null
 if($c.schema-ne1-or $c.protocol-ne1-or $c.pid-le0-or $c.formal-isnot[bool]-or -not$c.formal-or $c.collector_version-cne'metadata-cpu-v1'-or $p.collector_version-cne$c.collector_version-or $c.powershell_version-isnot[string]-or -not[version]::TryParse($c.powershell_version,[ref]$version)-or $version-lt[version]'7.3'){throw 'Metadata collector/schema/PowerShell version differs'}
 if($c.kind-cnotin@(Get-Phase8MetadataKinds)-or $c.mode-cne(Assert-Phase8MetadataWork $c.kind $c.fixture $c.route $c.iterations)-or $c.policy-cne'optimized'){throw 'Metadata producer/mode/policy differs'}
 if($c.warmups-ne(Get-Phase8MetadataWarmups $c.kind)){throw 'Metadata producer/capture warmup count differs'}
 foreach($key in 'process_started','stdout_complete','stderr_complete','exit_available'){if($p[$key]-isnot[bool]-or -not$p[$key]){throw 'Metadata process/stream completion differs'}}
 if($p.stdout_truncated-isnot[bool]-or $p.stdout_truncated-or $p.stdout_limit_bytes-ne1048576-or [string]$p.cleanup_error){throw 'Metadata raw stream bound/cleanup differs'}
 $bytes=ConvertTo-Phase8EditCostNumber ([string]$p.stdout_bytes)
 if($bytes-le0-or $bytes-gt1048576){throw 'Metadata raw stdout byte count differs'}
}
function Read-Phase8MetadataProtocol { param([string[]]$Lines,$Capture,[object[]]$Cpu,$Process)
 Assert-Phase8MetadataEnvelope $Capture $Process
 $c=$Capture;$id=$c.run_id;$request=$c.kind-ceq'metadata-requests'
 if($id-isnot[string]-or $id-cnotmatch'\A[a-f0-9]{32}\z'-or $c.kind-cnotin@('metadata-cpu','metadata-requests')-or $c.mode-cne$(if($request){'allocation'}else{'cpu'})-or $c.policy-cne'optimized'){throw 'Metadata identity/mode/policy differs'}
 if($Process.exit_available-isnot[bool]-or -not$Process.exit_available-or $Process.stderr_complete-isnot[bool]-or -not$Process.stderr_complete-or [string]$Process.cleanup_error-or [decimal]$Process.process_creation_100ns-le0){throw 'Metadata process completion differs'}
 $f=Get-Phase8OwnedPayloadFixture $c.fixture;$s=Get-Phase8MetadataShape $c.fixture;$op=Get-Phase8LeafStringOperationProfile $c.fixture
 $n=if($request){if($c.route-cne'all'-or $c.iterations-ne1){throw 'Metadata request work differs'};1}else{Get-Phase8MetadataBatch $c.fixture $c.route}
 if($c.iterations-ne$n-or $Lines.Count-ne$(if($request){9}else{5})){throw 'Metadata window coverage differs'}
 $count=[long]$s.metadata_count*$n
 if(-not$request-and $count-le0){throw 'Metadata CPU work is empty'}
 $digest=if($request){$s.metadata_fingerprint}else{$s.($c.route+'_digest')}
 $h=$Lines[0]-split',';$e=$Lines[2]-split','
 if($h.Count-ne$(if($request){26}else{28})){throw 'Metadata header field coverage differs'}
 $null=ConvertTo-Phase8EditCostDigest $h[14]
 $prefix=if($request){'METAREQUESTS'}else{'METACPU'}
 $header=@($prefix,'1',$id,[string]$c.pid,$c.fixture,$c.route,'optimized',[string]$n,[string]$f[0],[string]$f[1],'36254',$op.events,$op.ends,$op.digest,$h[14],$s.metadata_count,$s.metadata_fingerprint,[string]$count,$digest,$s.borrowed,$s.inlined,$s.boxed,$s.input_bytes,$s.boxed_nodes,$s.text_bytes,'104')
 if(-not$request){$header+=@([string]$count,[string]$(if($c.route-ceq'drop'){0}else{$count}))}
 if($Lines[0]-cne($header-join',')-or $Lines[1]-cne"READY,1,$id"-or $Lines[-1]-cne"DONE,1,$id"-or $Lines[-2]-cne"PROOF,1,$id,$($f[1]),$($h[14]),$digest,$count,$($f[0])"){throw 'Metadata source/fields/representation proof differs'}
 if($e.Count-ne$(if($request){7}else{10})-or ($e[0..3]-join',')-cne"END,1,$id,$n"){throw 'Metadata END framing differs'}
 $wall=ConvertTo-Phase8EditCostNumber $e[4]
 if($wall-le0-or $e[5]-cne[string]$count){throw 'Metadata operation count/timing differs'}
 if($request){if($e[6]-cne$digest){throw 'Metadata request fingerprint differs'}}
 else{
  $inputLength=if($c.route-ceq'clone'){$count}else{0};$outputLength=if($c.route-ceq'drop'){0}else{$count}
  $tail=@([string]$inputLength,[string]$outputLength,$header[26],$header[27])-join','
  if(($e[6..9]-join',')-cne$tail){throw 'Metadata ownership/capacity differs'}
 }
 $metrics=@()
 if($request){
  $routes=@('assemble','transfer','clone','drop')
  for($i=0;$i-lt4;$i++){
   $p=$Lines[$i+3]-split',';$route=$routes[$i]
   if($p.Count-ne15-or ($p[0..3]-join',')-cne"SCOPE,1,$id,$route"-or $p[4]-cne[string]$count){throw 'Metadata scope order/count differs'}
   $row=[ordered]@{scope=$route;operations=$count}
   $fields=@('allocations','deallocations','reallocations','bytes_allocated','bytes_deallocated','bytes_reallocated')
   for($j=0;$j-lt6;$j++){$row[$fields[$j]]=if($j-eq5){ConvertTo-Phase8LeafStringSigned $p[$j+5]}else{ConvertTo-Phase8EditCostNumber $p[$j+5]}}
   $inputLength=if($route-ceq'clone'){$count}else{0};$outputLength=if($route-ceq'drop'){0}else{$count}
   $capacity=if($route-ceq'drop'){0}else{$count}
   if(($p[11..14]-join',')-cne"$inputLength,$outputLength,$count,$capacity"){throw 'Metadata scope retained state differs'}
   if($route-ceq'transfer'-and @($fields|Where-Object {$row[$_]-ne0}).Count){throw 'Metadata transfer has allocator activity'}
   if($route-ceq'drop'-and ($row.allocations-ne0-or $row.reallocations-ne0-or $row.bytes_allocated-ne0-or $row.bytes_reallocated-ne0-or $row.bytes_deallocated-lt[decimal]$s.boxed_nodes*88)){throw 'Metadata drop scope differs'}
   if($count-eq0-and @($fields|Where-Object {$row[$_]-ne0}).Count){throw 'Empty metadata scope has allocator activity'}
   $metrics+=@([pscustomobject]$row)
  }
 }
 # Normalize only the inherited CPU/lifetime envelope. Never rewrite raw wire.
 $cc=$c.Clone();$cc.route='parse';$cc.iterations=1;$cc.kind='cpu';$cc.mode='cpu'
 $wire=@("PAYLOAD,1,$id,$($c.pid),$($c.fixture),parse,optimized,1,1,$($f[0]),$($f[1]),0,0",$Lines[1],"END,1,$id,1,$($e[4]),0,0,0,0,0,0,$($f[1])","PROOF,1,$id,$($f[1]),$($h[14]),$($f[0])",$Lines[-1])
 $r=Read-Phase8OwnedPayload $wire $cc $Cpu $Process
 $r.route=$c.route;$r.mode=$c.mode;$r.iterations=$n;$r.warmups=[int](-not$request)
 $r|Add-Member variant $c.variant
 $r|Add-Member event_proof (ConvertTo-Phase8ConsumerEventProof ($h[10..13]-join','))
 $r|Add-Member operation_count $count
 $r|Add-Member profile_operation_count $(if($request){$count*4}else{$count})
 $r|Add-Member metadata_fingerprint ([string]$digest)
 $r|Add-Member metadata_source_fingerprint ([string]$s.metadata_fingerprint)
 $r|Add-Member metrics $metrics
 if($request){
  $requests=0D;$allocated=0D
  foreach($row in $metrics){$requests+=$row.allocations+$row.reallocations;$allocated+=$row.bytes_allocated}
  $r.requests=$requests;$r.bytes_allocated=$allocated
  $r|Add-Member request_scope_sum $true
 }
 $r|Add-Member process_ns_per_operation $(if(-not$request-and $count){[decimal]$r.process_ns/$count}else{$null})
 $r|Add-Member work_wall_ns_per_operation $(if(-not$request-and $count){[decimal]$r.work_wall_ns/$count}else{$null})
 $r
}
function Read-Phase8MetadataWorkload { param([string]$Directory)
 $c=Get-Content -LiteralPath (Join-Path $Directory capture.json) -Raw|ConvertFrom-Json -AsHashtable
 $p=Get-Content -LiteralPath (Join-Path $Directory process.json) -Raw|ConvertFrom-Json -AsHashtable
 Assert-Phase8MetadataEnvelope $c $p
 if((Get-Item -LiteralPath (Join-Path $Directory stdout.log)).Length-ne$p.stdout_bytes){throw 'Metadata raw stdout stream length differs'}
 if($c.kind-cnotin@('metadata-cpu','metadata-requests')){return Read-Phase8LeafStringWorkload $Directory}
 if([IO.File]::ReadAllText((Join-Path $Directory stderr.log)).Length){throw 'Metadata successful workload has stderr'}
 Read-Phase8MetadataProtocol ([IO.File]::ReadAllLines((Join-Path $Directory stdout.log))) $c @(Import-Csv -LiteralPath (Join-Path $Directory cpu.csv)) $p
}
