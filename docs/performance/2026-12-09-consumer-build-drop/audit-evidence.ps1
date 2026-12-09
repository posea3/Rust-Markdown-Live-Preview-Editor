#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo scripts/phase8-consumer-evidence.ps1)
Test-Phase8ConsumerPublication $PSScriptRoot $repo
