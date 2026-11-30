#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
# Builder-aware parents preserve the frozen historical extractor and its pins.
& (Join-Path $PSScriptRoot 'extract-phase8-builder-parents.ps1') -Directory $Directory
& (Join-Path $PSScriptRoot 'extract-phase8-init-allocations.ps1') -Directory $Directory
& (Join-Path $PSScriptRoot 'extract-phase8-ownership.ps1') -Directory $Directory
& (Join-Path $PSScriptRoot 'extract-phase8-builder.ps1') -Directory $Directory
