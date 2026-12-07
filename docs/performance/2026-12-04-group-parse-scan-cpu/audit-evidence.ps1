#Requires -Version 7.3
param([string]$CpuDirectory=$PSScriptRoot,[string]$AllocationDirectory=(Join-Path (Split-Path $PSScriptRoot -Parent) '2026-12-04-group-parse-scan-allocation'))
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
. (Join-Path $repo scripts/phase8-group-parse-scan-diagnostics.ps1)
$null=Test-Phase8GroupParseScanDiagnostics (Join-Path $PSScriptRoot '../2026-12-04-group-parse-scan-diagnostics') $repo
$r=Invoke-Phase8EditCostAudit $CpuDirectory $AllocationDirectory $repo -Protocol 3
Assert-Phase8TraversalPublishedVerdict $r
Write-Output "Group parse scan audit: $($r.cohorts) cohorts; accepted=$($r.optimization_accepted); CPU speedup claim=$($r.cpu_speedup_claim)"
