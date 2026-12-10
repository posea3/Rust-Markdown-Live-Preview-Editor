#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-secondpass-evidence.ps1)
$authority=@{files=@{'sleepy/app/sleepy.exe'=('A'*64);'sleepy/app/dbghelp.dll'=('B'*64);'sources.zip'=('C'*64)}}
$sample=@{exit_available=$true;cleanup_error='';tool_files=@{'sleepy.exe'=('A'*64);'dbghelp.dll'=('B'*64)}}
Assert-Phase8SecondpassSamplerTools $sample $authority;$cases=1
foreach($fault in 'missing','extra','hash','exit','boolean','cleanup'){
 $bad=$sample|ConvertTo-Json -Depth 5|ConvertFrom-Json -AsHashtable
 switch($fault){missing{$bad.tool_files.Remove('dbghelp.dll')}extra{$bad.tool_files['foreign.dll']='C'*64}hash{$bad.tool_files['dbghelp.dll']='0'*64}exit{$bad.exit_available=$false}boolean{$bad.exit_available='true'}cleanup{$bad.cleanup_error='sampler exit unavailable'}}
 $failed=$false;try{Assert-Phase8SecondpassSamplerTools $bad $authority}catch{$failed=$true};if(-not $failed){throw "Sampler certificate accepted $fault"};$cases++
}
"PASS: $cases second-pass sampler DLL/exit certificate cases"
