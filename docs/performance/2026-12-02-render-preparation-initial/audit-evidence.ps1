#Requires -Version 7.3
param([string]$Directory=$PSScriptRoot,[string]$Repository=([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))))
$ErrorActionPreference='Stop'
& (Join-Path $Repository 'docs/performance/2026-12-02-render-preparation/audit-evidence.ps1') -Directory $Directory -Repository $Repository