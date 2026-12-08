#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot ../../..))
. (Join-Path $repo scripts/phase8-secondpass-evidence.ps1)
Test-Phase8SecondpassPublication $PSScriptRoot $repo
