#Requires -Version 7.3
param([string]$CpuDirectory=$PSScriptRoot,[string]$AllocationDirectory=(Join-Path (Split-Path $PSScriptRoot -Parent) '2026-12-04-grapheme-reveal-allocation'))
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
. (Join-Path $repo scripts/phase8-grapheme-reveal-diagnostics.ps1)
$null=Test-Phase8TraversalDiagnostics (Join-Path $PSScriptRoot '../2026-12-04-grapheme-reveal-diagnostics') $repo
$r=Invoke-Phase8EditCostAudit -CpuDirectory $CpuDirectory -AllocationDirectory $AllocationDirectory -Repository $repo -Protocol 2
Assert-Phase8TraversalPublishedVerdict $r
Write-Output "Grapheme reveal audit: $($r.cohorts) cohorts; accepted=$($r.optimization_accepted); CPU speedup claim=$($r.cpu_speedup_claim)"
