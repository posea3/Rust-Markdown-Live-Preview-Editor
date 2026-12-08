#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-secondpass-evidence.ps1)
$hashA='A'*64;$hashB='B'*64;$policy=@{schema=1;files=@{'a.log'=$hashA;'b.log'=$hashB}};$manifest=@{schema=1;files=@{'a.log'=$hashA;'b.log'=$hashB}};$hashes=@{'a.log'=$hashA;'b.log'=$hashB}
Assert-Phase8SecondpassFileIdentity @('a.log','b.log') $manifest $policy $hashes;$cases=1
foreach($fault in 'extra','missing','duplicate','case','manifest-byte','actual-byte','schema'){
 $files=@('a.log','b.log');$m=$manifest|ConvertTo-Json|ConvertFrom-Json -AsHashtable;$h=$hashes.Clone()
 switch($fault){extra{$files+=@('extra.log')}missing{$files=@('a.log')}duplicate{$files+=@('a.log')}case{$files[0]='A.log'}'manifest-byte'{$m.files['a.log']='0'*64}'actual-byte'{$h['a.log']='0'*64}schema{$m.schema=2}}
 $failed=$false;try{Assert-Phase8SecondpassFileIdentity $files $m $policy $h}catch{$failed=$true};if(-not $failed){throw "Archive identity accepted $fault"};$cases++
}
$text='{"schema":1,"files":{"a.log":"'+$hashA+'"}}'
$parsed=ConvertFrom-Phase8SecondpassRawManifest $text
if($parsed.files['a.log']-cne $hashA){throw 'Raw manifest identity lost'};$cases++
foreach($fault in 'duplicate-root','duplicate-file','unknown-root','string-schema','lower-hash'){
 $bad=switch($fault){'duplicate-root'{$text.Replace('"schema":1,','"schema":1,"schema":1,')}'duplicate-file'{$text.Replace('"a.log":',('"a.log":"'+$hashA+'","a.log":'))}'unknown-root'{$text.Replace('"schema":1,','"schema":1,"extra":0,')}'string-schema'{$text.Replace('"schema":1','"schema":"1"')}'lower-hash'{$text.Replace($hashA,$hashA.ToLowerInvariant())}}
 $failed=$false;try{ConvertFrom-Phase8SecondpassRawManifest $bad|Out-Null}catch{$failed=$true};if(-not $failed){throw "Raw manifest accepted $fault"};$cases++
}
$d=New-Phase8SecondpassDelta controls single-line parse 0 process_ns 0 1
if($d.delta-ne 1-or $null-ne $d.percent-or ($d.PSObject.Properties.Name-join ',')-cne 'group,fixture,route,cycle,metric,baseline,candidate,delta,percent'){throw 'Zero baseline positive delta/null/schema lost'};$cases++
"PASS: $cases second-pass raw identity/duplicate/typed manifest/delta models"
