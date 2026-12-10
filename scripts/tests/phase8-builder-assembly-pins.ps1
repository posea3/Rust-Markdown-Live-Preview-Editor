#Requires -Version 7.3
$ErrorActionPreference='Stop';$scripts=Split-Path $PSScriptRoot -Parent;. (Join-Path $scripts phase8-builder-assembly-evidence.ps1)
$source=[IO.File]::ReadAllText((Join-Path $scripts phase8-builder-assembly-evidence.ps1))
$updated=Update-Phase8BuilderAssemblyPolicyPin $source ('1'*64)
if(-not $updated.Contains(".Hash-cne '"+('1'*64)+"'")-or -not $updated.Contains('BFA331F7D6A8B4D9795096009CE9EA849318D9F06FCA73CE75571717C59E6954')){throw 'Policy update changed native tool authority'}
$cases=1
foreach($fault in 'hash','missing','duplicate'){
 $text=$source;$hash='1'*64
 switch($fault){hash{$hash='a'*64}missing{$text=$text.Replace('Consumer fixed policy differs','missing authority')}duplicate{$text+="`n"+(@($source-split "`n"|Where-Object {$_-match "throw 'Consumer fixed policy differs'"})[0])}}
 $failed=$false;try{$null=Update-Phase8BuilderAssemblyPolicyPin $text $hash}catch{$failed=$true};if(-not $failed){throw "Accepted policy pin $fault"};$cases++
}
"PASS: $cases policy-only pin/independent tool authority regressions"
