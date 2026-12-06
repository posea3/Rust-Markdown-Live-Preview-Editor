#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo scripts/phase8-owned-payload-audit.ps1)
Test-Phase8OwnedPayloadPublication $PSScriptRoot $repo
