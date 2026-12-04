#Requires -Version 7.0
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$workspace=Join-Path $repo 'target/phase-08-metadata-ownership'
New-Item -ItemType Directory -Force $workspace|Out-Null
$suite=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'phase8-ownership-extraction.ps1')).Replace("`r`n","`n")
$runtime=(Get-Command pwsh).Source
foreach($eol in @('LF','CRLF')){
 $name='eol-'+$eol+'-'+[guid]::NewGuid().ToString('N')
 $file=Join-Path $workspace ($name+'.ps1');$log=Join-Path $workspace ($name+'.log')
 $text=if($eol-eq 'CRLF'){$suite.Replace("`n","`r`n")}else{$suite}
 [IO.File]::WriteAllText($file,$text)
 & $runtime -NoProfile -File $file *> $log
 if($LASTEXITCODE-ne 0){Get-Content $log -Tail 15;throw "$eol ownership suite failed"}
 Write-Output "$eol script: $(Get-Content $log -Tail 1)"
}
