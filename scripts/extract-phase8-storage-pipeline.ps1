#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
& (Join-Path $PSScriptRoot 'extract-phase8-builder-pipeline.ps1') -Directory $Directory
& (Join-Path $PSScriptRoot 'extract-phase8-storage.ps1') -Directory $Directory
