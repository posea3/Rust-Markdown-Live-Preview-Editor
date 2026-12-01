#Requires -Version 7.3
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
$process=Get-Content -LiteralPath (Join-Path $Directory 'process.json') -Raw|ConvertFrom-Json
if($process.status-cne 'completed'-or $process.exit_code-ne 0-or -not $process.done){throw 'Native smoke did not complete and exit naturally'}
& (Join-Path (Split-Path $PSScriptRoot -Parent) 'extract-phase8-native.ps1') -Directory $Directory|Out-Null
Write-Output 'PASS native window edit/render/counter/exit integration'
