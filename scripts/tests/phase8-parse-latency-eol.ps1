#Requires -Version 7.0
$ErrorActionPreference='Stop';$PSNativeCommandUseErrorActionPreference=$false
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent;$root=Join-Path $repo 'target/phase-08-parse-latency';New-Item -ItemType Directory -Force $root|Out-Null
$suite=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'phase8-parse-latency.ps1')).Replace("`r`n","`n");$runtime=(Get-Command pwsh).Source
foreach($eol in @('LF','CRLF')){$name=Join-Path $root ('eol-'+$eol+'-'+[guid]::NewGuid().ToString('N'));$text=if($eol-ceq 'LF'){$suite}else{$suite.Replace("`n","`r`n")};[IO.File]::WriteAllText(($name+'.ps1'),$text);& $runtime -NoProfile -File ($name+'.ps1') *> ($name+'.log');if($LASTEXITCODE-ne 0){Get-Content ($name+'.log') -Tail 8;throw 'Latency EOL suite failed'};Write-Output "$eol`: $(Get-Content ($name+'.log') -Tail 1)"}
