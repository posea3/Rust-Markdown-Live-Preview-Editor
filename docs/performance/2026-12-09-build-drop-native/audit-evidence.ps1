#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo scripts/phase8-build-drop-evidence.ps1)
Test-Phase8BuildDropPublication $PSScriptRoot $repo
