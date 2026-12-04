#Requires -Version 7.3
param([string]$CpuDirectory=$PSScriptRoot,[string]$AllocationDirectory=(Join-Path (Split-Path $PSScriptRoot -Parent) '2026-12-04-edit-source-allocation'))
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
$result=Invoke-Phase8EditCostAudit -CpuDirectory $CpuDirectory -AllocationDirectory $AllocationDirectory -Repository $repo
Write-Output ("Edit-cost audit: $($result.cohorts) cohorts; allocation candidate=$($result.optimization_accepted); CPU speedup claim=$($result.cpu_speedup_claim)")
