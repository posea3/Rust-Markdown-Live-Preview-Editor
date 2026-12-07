#Requires -Version 7.3
param([string]$CpuDirectory=$PSScriptRoot,[string]$AllocationDirectory=(Join-Path (Split-Path $PSScriptRoot -Parent) '2026-12-06-parser-storage-allocation'),[string]$DiagnosticDirectory=(Join-Path (Split-Path $PSScriptRoot -Parent) '2026-12-06-parser-storage-diagnostics'))
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo scripts/phase8-parser-storage-diagnostics.ps1)
$left=Assert-Phase8EditCostOwnedRoot $CpuDirectory cpu $repo -Protocol 4;$right=Assert-Phase8EditCostOwnedRoot $AllocationDirectory allocation $repo -Protocol 4
if($left-ceq $right-or $left.StartsWith($right+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)-or $right.StartsWith($left+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Edit-cost parser storage archive roots overlap'}
$dirs=@($left,$right)
try{
 Remove-Phase8EditCostCertificates $dirs
 $null=Test-Phase8ParserStorageDiagnostics $DiagnosticDirectory $repo
 Assert-Phase8ParserStoragePrimaryIdentity $left $right $DiagnosticDirectory
 Assert-Phase8ParserStorageStandalone $DiagnosticDirectory (Join-Path $repo docs/performance/2026-12-06-parser-storage-standalone.csv)
 $r=Invoke-Phase8EditCostAudit $left $right $repo -Protocol 4
 Assert-Phase8TraversalPublishedVerdict $r
 Write-Output "Parser storage audit: $($r.cohorts) cohorts; accepted=$($r.optimization_accepted); CPU speedup claim=$($r.cpu_speedup_claim)"
}catch{Remove-Phase8EditCostCertificates $dirs -BestEffort;throw}
