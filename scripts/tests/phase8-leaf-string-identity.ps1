#Requires -Version 7.3
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-leaf-string-evidence.ps1)
$id='a'*32
$process=@{schema=1;run_id=$id;pid=0;process_creation_100ns='0';process_exit_100ns=$null;done=$false;exit_available=$false;exit_code=$null;stderr_complete=$false;status='failed';error='start failure'}
$errorText='Second-pass failed attempt retained: start failure'
$modes=[ordered]@{'leaf-cpu'='cpu';cpu='cpu';native='cpu';'native-control'='cpu';'child-requests'='allocation';'parse-allocation'='allocation';'constructor-growth'='growth'}
$cases=0
foreach($kind in $modes.Keys){
 $route=switch -CaseSensitive($kind){'leaf-cpu'{'string'}{$_-cin @('native','native-control')}{'build'}'child-requests'{'assembly'}'constructor-growth'{'constructor'}default{'parse'}}
 $capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=0;kind=$kind;route=$route;mode=$modes[$kind];policy='optimized'}
 # No verification sidecar exists when a collector fails before process creation.
 Assert-Phase8LeafStringFailedVerification 'unused' $capture $process $null $errorText
 $cases++
 foreach($fault in 'mode','policy','both','missing-mode','missing-policy','mode-type','policy-type','mode-case','policy-case'){
  $badCapture=$capture.Clone()
  switch($fault){
   mode{$badCapture.mode=if($modes[$kind]-ceq 'cpu'){'allocation'}else{'cpu'}}
   policy{$badCapture.policy='baseline'}
   both{$badCapture.mode='allocation';$badCapture.policy='baseline'}
   'missing-mode'{$badCapture.Remove('mode')}
   'missing-policy'{$badCapture.Remove('policy')}
   'mode-type'{$badCapture.mode=@($modes[$kind])}
   'policy-type'{$badCapture.policy=@('optimized')}
   'mode-case'{$badCapture.mode=$modes[$kind].ToUpperInvariant()}
   'policy-case'{$badCapture.policy='Optimized'}
  }
  $rejected=$false
  try{Assert-Phase8LeafStringFailedVerification 'unused' $badCapture $process $null $errorText}catch{$rejected=$true}
  if(-not $rejected){throw "Accepted failed-history $kind/$fault"}
  $cases++
 }
}
foreach($kind in 'unknown',$null,@('leaf-cpu')){
 $capture=@{schema=1;protocol=1;formal=$true;run_id=$id;pid=0;kind=$kind;route='string';mode='cpu';policy='optimized'}
 $rejected=$false
 try{Assert-Phase8LeafStringFailedVerification 'unused' $capture $process $null $errorText}catch{$rejected=$true}
 if(-not $rejected){throw 'Accepted unknown/non-string failed-history kind'}
 $cases++
}
"PASS: $cases failed collector mode/policy/kind admission cases"
