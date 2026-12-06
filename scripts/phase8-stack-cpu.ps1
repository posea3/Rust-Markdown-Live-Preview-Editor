#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-owned-payload.ps1)
. (Join-Path $PSScriptRoot phase8-diagnostic-scratch.ps1)
. (Join-Path $PSScriptRoot phase8-stack-safety.ps1)
function Get-Phase8StackArtifact {
 param([string[]]$Lines,[ValidateSet('parse-cpu','parse-allocation','constructor-cpu','symbol-parse','symbol-constructor')][string]$Kind)
 $symbol=$Kind.StartsWith('symbol-',[StringComparison]::Ordinal)
 $mapped=if($Kind-ceq 'symbol-parse'){'parse-cpu'}elseif($Kind-ceq 'symbol-constructor'){'constructor-cpu'}else{$Kind}
 $example=if($symbol){'stack_cpu_profile'}else{'owned_payload_profile'}
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json -AsHashtable})
 foreach($r in $rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-cin @($example,'mdedit_markdown','mdedit_core','pulldown_cmark')}){
  if($null-eq $r.profile.debuginfo-or $r.profile.debuginfo-is [bool]-or [string]$r.profile.debuginfo-cne [string][int]$symbol){throw 'Stack producer debug recipe differs'}
  if($r.profile.overflow_checks-isnot [bool]-or $r.profile.overflow_checks){throw 'Stack producer overflow recipe differs'}
  if($r.target.name-ceq $example){$r.target.name='owned_payload_profile'}
 }
 Get-Phase8OwnedPayloadArtifact @($rows|ForEach-Object {$_|ConvertTo-Json -Depth 20 -Compress}) $mapped
}
function Get-Phase8StackSourceArchive {
 param([string]$Repository,[string]$Commit)
 $roots=@(git -C $Repository ls-tree --name-only $Commit -- Cargo.toml rust-toolchain.toml .cargo crates examples vendor)
 if($LASTEXITCODE-or @('Cargo.toml','rust-toolchain.toml','crates','examples','vendor'|Where-Object {$_-cnotin $roots}).Count){throw 'Stack source roots unavailable'}
 Read-Phase8GitBytes $Repository (@('-c','core.autocrlf=false','-c','core.eol=lf','archive','--format=tar',$Commit,'--')+$roots) 'Stack runtime archive unavailable'
}
function Get-Phase8StackRuntimePins {
 param([string]$Repository,[string]$Commit)
 if($Commit-cnotmatch '^[a-f0-9]{40}$'){throw 'Stack runtime revision invalid'}
 $bytes=Get-Phase8StackSourceArchive $Repository $Commit
 $reader=[System.Formats.Tar.TarReader]::new([IO.MemoryStream]::new($bytes,$false),$false);$pins=@{}
 try{while($null-ne ($e=$reader.GetNextEntry())){if($e.EntryType-notin @([System.Formats.Tar.TarEntryType]::RegularFile,[System.Formats.Tar.TarEntryType]::V7RegularFile)){continue};$data=[IO.MemoryStream]::new();if($null-ne $e.DataStream){$e.DataStream.CopyTo($data)};$pins[$e.Name]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data.ToArray()));$data.Dispose()}}finally{$reader.Dispose()}
 $pins
}
function Get-Phase8StackCpuSchedule {
 param([string]$Baseline='pre42',[string]$Candidate='pr42')
 $seq=0
 foreach($fixture in 'mixed-1mb','mixed-10mb'){foreach($cycle in 1..3){foreach($variant in @($Baseline,$Candidate,$Candidate,$Baseline)){
  $seq++;[pscustomobject][ordered]@{sequence=$seq;fixture=$fixture;cycle=$cycle;variant=$variant;iterations=16;warmups=1;directory=('repro-{0:d2}-{1}-{2}'-f $seq,$variant,$fixture)}
 }}}
}
function Get-Phase8StackRuntime {
 param([ValidateSet('pre42','pr42','candidate')][string]$Variant,[string]$CandidateCommit)
 switch($Variant){
  pre42{'f0d77895f7180d4babab8b58004e70ea565a90c8'}
  pr42{'5fc1d2781f4ec4de957caa97497dd0b3caba33d8'}
  candidate{if($CandidateCommit-cnotmatch '^[a-f0-9]{40}$'){throw 'Candidate requires frozen full source revision'};$CandidateCommit}
 }
}
function Get-Phase8StackAllocationSchedule {
 $sequence=0
 foreach($fixture in Get-Phase8OwnedPayloadFixtures){foreach($variant in 'pr42','candidate'){
  $sequence++;[pscustomobject]@{sequence=$sequence;fixture=$fixture;variant=$variant;iterations=1;warmups=1;directory=('allocation-{0:d2}-{1}-{2}'-f $sequence,$variant,$fixture)}
 }}
}
function Get-Phase8StackPdbIdentity {
 param([byte[]]$Image,[byte[]]$Pdb)
 # PE CodeView RSDS and MSF7 stream1 must name the same GUID and age.
 if($Image.Length-lt 64-or [Text.Encoding]::ASCII.GetString($Image,0,2)-cne 'MZ'){throw 'PE signature differs'}
 $pe=[BitConverter]::ToUInt32($Image,60);if($pe+264-gt $Image.Length-or [BitConverter]::ToUInt32($Image,$pe)-ne 0x4550){throw 'PE header differs'}
 $sections=[BitConverter]::ToUInt16($Image,$pe+6);$opt=$pe+24;$optSize=[BitConverter]::ToUInt16($Image,$pe+20)
 if([BitConverter]::ToUInt16($Image,$opt)-ne 0x20b){throw 'PE64 optional header differs'}
 $rva=[BitConverter]::ToUInt32($Image,$opt+160);$size=[BitConverter]::ToUInt32($Image,$opt+164);$raw=-1
 for($i=0;$i-lt $sections;$i++){$s=$opt+$optSize+40*$i;if($s+40-gt $Image.Length){throw 'PE sections truncated'};$va=[BitConverter]::ToUInt32($Image,$s+12);$n=[BitConverter]::ToUInt32($Image,$s+16);if($rva-ge $va-and $rva+$size-le $va+$n){$raw=[long][BitConverter]::ToUInt32($Image,$s+20)+$rva-$va}}
 if($raw-lt 0-or $size-lt 28-or $size%28-or $raw+$size-gt $Image.Length){throw 'PE debug directory differs'}
 $ids=@();for($i=0;$i-lt $size;$i+=28){if([BitConverter]::ToUInt32($Image,$raw+$i+12)-ne 2){continue};$p=[BitConverter]::ToUInt32($Image,$raw+$i+24);if($p+24-gt $Image.Length-or [Text.Encoding]::ASCII.GetString($Image,$p,4)-cne 'RSDS'){throw 'PE CodeView differs'};$ids+=@(([Convert]::ToHexString($Image[($p+4)..($p+19)]))+'-'+[BitConverter]::ToUInt32($Image,$p+20))}
 if($ids.Count-ne 1-or $Pdb.Length-lt 56-or [Text.Encoding]::ASCII.GetString($Pdb,0,32)-cne "Microsoft C/C++ MSF 7.00`r`n$([char]26)DS`0`0`0"){throw 'PDB MSF signature differs'}
 $block=[BitConverter]::ToUInt32($Pdb,32);$num=[BitConverter]::ToUInt32($Pdb,40);$dirSize=[BitConverter]::ToUInt32($Pdb,44);$map=[BitConverter]::ToUInt32($Pdb,52)
 if($block-lt 512-or $block-gt 65536-or ($block-band ($block-1))-ne 0-or [long]$num*$block-ne $Pdb.Length-or $dirSize-lt 12-or $dirSize-gt $Pdb.Length){throw 'PDB block layout differs'}
 $directory=[IO.MemoryStream]::new()
 try{for($i=0;$i-lt [Math]::Ceiling($dirSize/[double]$block);$i++){$at=[long]$map*$block+4*$i;if($at+4-gt $Pdb.Length){throw 'PDB map truncated'};$b=[BitConverter]::ToUInt32($Pdb,$at);if($b-ge $num){throw 'PDB directory block differs'};$directory.Write($Pdb,$b*$block,[Math]::Min($block,$dirSize-$directory.Length))};$d=$directory.ToArray()}finally{$directory.Dispose()}
 $streams=[BitConverter]::ToUInt32($d,0);if($streams-lt 2-or 4+4*$streams-gt $d.Length){throw 'PDB streams differ'}
 $s0=[BitConverter]::ToUInt32($d,4);$s1=[BitConverter]::ToUInt32($d,8);$index=4+4*$streams+$(if($s0-eq [uint32]::MaxValue){0}else{4*[Math]::Ceiling($s0/[double]$block)})
 if($s1-lt 28-or $index+4-gt $d.Length){throw 'PDB identity stream missing'};$b=[BitConverter]::ToUInt32($d,$index)
 if($b-ge $num){throw 'PDB identity block differs'};$p=[long]$b*$block
 $id=([Convert]::ToHexString($Pdb[($p+12)..($p+27)]))+'-'+[BitConverter]::ToUInt32($Pdb,$p+8)
 if($id-cne $ids[0]){throw 'PE/PDB GUID or age differs'}
 ([guid]::new([byte[]]$Pdb[($p+12)..($p+27)])).ToString('N').ToUpperInvariant()+'-'+[BitConverter]::ToUInt32($Pdb,$p+8)
}
function ConvertTo-Phase8StackWeight {
 param([string]$Text)
 [decimal]$n=0
 if($Text-cnotmatch '^(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?$'-or -not [decimal]::TryParse($Text,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$n)-or $n-lt 0){throw 'Stack sample weight invalid'}
 $n
}
function Read-Phase8StackSamples {
 param([string[]]$Symbols,[string[]]$Counts,[string[]]$Stacks,[ValidateSet('parse','constructor')][string]$Route,[string]$Module)
 $map=@{}
 foreach($line in $Symbols){
  if($line-cnotmatch '^(0x[0-9a-fA-F]+) "((?:[^"\\]|\\.)*)" "((?:[^"\\]|\\.)*)" "((?:[^"\\]|\\.)*)" ([0-9]+)$'){throw 'Stack symbol framing invalid'}
  $a=$Matches[1].ToLowerInvariant();if($map.ContainsKey($a)){throw 'Duplicate stack symbol'}
  $map[$a]=[pscustomobject]@{address=$a;module=(('"'+$Matches[2]+'"')|ConvertFrom-Json);name=(('"'+$Matches[3]+'"')|ConvertFrom-Json);file=(('"'+$Matches[4]+'"')|ConvertFrom-Json);line=[int]$Matches[5]}
 }
 if($Counts.Count-lt 2){throw 'Stack IP counts missing'};$total=ConvertTo-Phase8StackWeight $Counts[0];$ips=@{};$sum=0D
 foreach($line in $Counts|Select-Object -Skip 1){$p=$line-split ' ';if($p.Count-ne 2-or $p[0]-cnotmatch '^0x[0-9a-fA-F]+$'){throw 'Stack IP framing invalid'};$a=$p[0].ToLowerInvariant();if(-not $map.ContainsKey($a)-or $ips.ContainsKey($a)){throw 'Stack IP identity invalid'};$w=ConvertTo-Phase8StackWeight $p[1];$ips[$a]=$w;$sum+=$w}
 # wxTextOutputStream stores rounded decimal weights. Never infer exact CPU.
 $tolerance=0.000001D*[Math]::Max(1D,$total)*[Math]::Max(1,$Counts.Count+$Stacks.Count)
 if($total-le 0-or [Math]::Abs($sum-$total)-gt $tolerance){throw 'Stack IP total differs'}
 $work=0D;$other=0D;$growth=0D;$heap=0D;$copy=0D;$unknown=0D;$stackSum=0D;$byIp=@{};$rows=@()
 $tag='mdedit_stack_'+$(if($Route-ceq 'parse'){'parse'}else{'constructor'})+'_work'
 foreach($line in $Stacks){
  $p=$line-split ' ';if($p.Count-lt 2){throw 'Stack row framing invalid'};$w=ConvertTo-Phase8StackWeight $p[0];$frames=@()
  foreach($a0 in $p[1..($p.Count-1)]){$a=$a0.ToLowerInvariant();if(-not $map.ContainsKey($a)){throw 'Unknown stack address'};$frames+=@($map[$a])}
  $ip=$frames[0].address;if(-not $ips.ContainsKey($ip)){throw 'Stack top IP missing'};if(-not $byIp.ContainsKey($ip)){$byIp[$ip]=0D};$byIp[$ip]+=$w;$stackSum+=$w
  $tagged=@($frames|Where-Object {$_.module-ceq $Module-and $_.name.Contains($tag)}).Count-gt 0
  if($tagged){
   $work+=$w;$names=($frames.name-join '|')
   if($names-cmatch 'raw_vec|RawVec|reserve(_|::|$)|grow_(one|amortized|exact)'){$growth+=$w}
   if($names-cmatch 'Rtl[^|]*Heap|HeapAlloc|HeapFree'){$heap+=$w}
   if($names-cmatch 'memcpy|memmove|RtlMoveMemory|RtlCopyMemory|copy_nonoverlapping|copy_to_nonoverlapping|clone|to_vec'){$copy+=$w}
   if(@($frames|Where-Object {$_.module-ceq $Module-and $_.name-cmatch '^(0x|\?|unknown|<unknown|\[?[0-9A-Fa-f]{8,}\]?)'}).Count){$unknown+=$w}
  }else{$other+=$w}
  $rows+=[pscustomobject]@{weight=$w;tagged=$tagged;top_module=$frames[0].module;top_name=$frames[0].name;frames=($frames.name-join ' -> ')}
 }
 if([Math]::Abs($stackSum-$total)-gt $tolerance-or $byIp.Count-ne $ips.Count){throw 'Stack/IP partition differs'}
 foreach($ip in $ips.Keys){if(-not $byIp.ContainsKey($ip)-or [Math]::Abs($byIp[$ip]-$ips[$ip])-gt $tolerance){throw 'Stack/IP weight differs'}}
 if($work-le 0){throw 'No tagged workload stack'}
 [pscustomobject]@{total_weight=$total;work_weight=$work;other_weight=$other;growth_weight=$growth;heap_weight=$heap;copy_weight=$copy;unresolved_weight=$unknown;rows=$rows;symbols=$map;tolerance=$tolerance}
}
function Get-Phase8StackCpuComparison {
 param([object[]]$Schedule,[hashtable]$Results,[string]$Baseline='pre42',[string]$Candidate='pr42')
 $expected=@(Get-Phase8StackCpuSchedule);$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 if($Schedule.Count-ne 24-or $Results.Count-ne 24){throw 'CPU comparison coverage differs'}
 for($i=0;$i-lt 24;$i++){
  $s=$Schedule[$i];$e=$expected[$i];$v=if($e.variant-ceq 'pre42'){$Baseline}else{$Candidate}
  if([int]$s.sequence-ne $i+1-or $s.fixture-cne $e.fixture-or [int]$s.cycle-ne $e.cycle-or $s.variant-cne $v-or [int]$s.iterations-ne 16-or [int]$s.warmups-ne 1-or -not $seen.Add([string]$s.directory)-or -not $Results.ContainsKey([string]$s.directory)){throw 'CPU comparison schedule/order differs'}
  $r=$Results[[string]$s.directory];if($r.fixture-cne $s.fixture-or $r.mode-cne 'cpu'-or $r.route-cne 'parse'-or $r.iterations-ne 16-or $r.warmups-ne 1){throw 'CPU comparison workload differs'}
  foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){$null=ConvertTo-Phase8EditCostNumber ([string]$r.$m)}
  if($r.process_ns-le 0-or $r.process_ns-ne $r.user_ns+$r.kernel_ns){throw 'CPU comparison total differs'}
 }
 $deltas=@();$gates=@()
 foreach($f in 'mixed-1mb','mixed-10mb'){
  $proofs=@($Schedule|Where-Object fixture -CEQ $f|ForEach-Object {$Results[[string]$_.directory].syntax_digest}|Sort-Object -Unique)
  if($proofs.Count-ne 1){throw 'CPU syntax proof differs'}
  $improvements=@()
  foreach($c in 1..3){foreach($m in 'user_ns','kernel_ns','process_ns','work_wall_ns','collector_elapsed_ns','observed_peak_working_set_bytes'){
   $a=@($Schedule|Where-Object {$_.fixture-ceq $f-and [int]$_.cycle-eq $c-and $_.variant-ceq $Baseline}|ForEach-Object {[decimal]$Results[[string]$_.directory].$m})
   $b=@($Schedule|Where-Object {$_.fixture-ceq $f-and [int]$_.cycle-eq $c-and $_.variant-ceq $Candidate}|ForEach-Object {[decimal]$Results[[string]$_.directory].$m})
   if($a.Count-ne 2-or $b.Count-ne 2){throw 'CPU pair occurrence differs'};$av=($a[0]+$a[1])/2D;$bv=($b[0]+$b[1])/2D
   $deltas+=@([pscustomobject]@{fixture=$f;cycle=$c;metric=$m;baseline=$av;candidate=$bv;delta=$bv-$av;percent=$(if($av){100D*($bv/$av-1D)}else{$null})})
   if($m-ceq 'process_ns'){$improvements+=@(100D*(1D-$bv/$av))}
  }}
  $median=@($improvements|Sort-Object)[1];$wins=@($improvements|Where-Object {$_-gt 0}).Count
  $gates+=@([pscustomobject]@{fixture=$f;median_paired_cpu_reduction_percent=$median;favorable_cycles=$wins;accepted=($median-ge 3D-and $wins-ge 2)})
 }
 [pscustomobject]@{cpu_accepted=(@($gates|Where-Object {-not $_.accepted}).Count-eq 0);gates=$gates;deltas=$deltas;increases=@($deltas|Where-Object delta -GT 0)}
}
