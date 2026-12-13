#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo scripts/phase8-child-payload-evidence.ps1)
Test-Phase8ChildPayloadPublication $PSScriptRoot $repo
