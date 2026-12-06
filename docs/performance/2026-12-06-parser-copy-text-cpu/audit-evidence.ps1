#Requires -Version 7.3
param([string]$CpuDirectory=$PSScriptRoot,[string]$AllocationDirectory=(Join-Path (Split-Path $PSScriptRoot -Parent) '2026-12-06-parser-copy-text-allocation'),[string]$DiagnosticDirectory=(Join-Path (Split-Path $PSScriptRoot -Parent) '2026-12-06-parser-copy-text-diagnostics'))
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo scripts/phase8-parser-copy-text-diagnostics.ps1)
$left=Assert-Phase8EditCostOwnedRoot $CpuDirectory cpu $repo -Protocol 5;$right=Assert-Phase8EditCostOwnedRoot $AllocationDirectory allocation $repo -Protocol 5
if($left-ceq $right-or $left.StartsWith($right+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)-or $right.StartsWith($left+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Parser copy archive roots overlap'}
$dirs=@($left,$right)
try{
 Remove-Phase8EditCostCertificates $dirs
 Assert-Phase8ParserCopyTextPrimaryIdentity $left $right $DiagnosticDirectory
 $null=Test-Phase8ParserCopyTextDiagnostics $DiagnosticDirectory $repo
 $ordinary=Join-Path (Split-Path $DiagnosticDirectory -Parent) '2026-12-06-parser-copy-text-ordinary'
 $null=Test-Phase8ParserCopyOrdinaryArchive $ordinary $repo $DiagnosticDirectory
 $r=Invoke-Phase8EditCostAudit $left $right $repo -Protocol 5
 Assert-Phase8ParserCopyTextTable @(Get-Phase8ParserCopyTextKernels $DiagnosticDirectory) (Join-Path $repo docs/performance/2026-12-06-parser-copy-text-kernels.csv)
 Assert-Phase8ParserCopyTextTable @(Get-Phase8ParserCopyTextOwnedFields $DiagnosticDirectory) (Join-Path $repo docs/performance/2026-12-06-parser-copy-text-owned-fields.csv)
 Assert-Phase8ParserCopyTextTable @(Get-Phase8ParserCopyOrdinaryRows $ordinary) (Join-Path $repo docs/performance/2026-12-06-parser-copy-text-ordinary.csv)
 Assert-Phase8ParserStorageStandalone $DiagnosticDirectory (Join-Path $repo docs/performance/2026-12-06-parser-copy-text-standalone.csv)
 Assert-Phase8ParserCopyTextTable @(Get-Phase8ParserCopyTextRegressions $DiagnosticDirectory $left $right) (Join-Path $repo docs/performance/2026-12-06-parser-copy-text-regressions.csv)
 Assert-Phase8ParserCopyTextTable @(Get-Phase8ParserCopyTextRejectedObservations $DiagnosticDirectory) (Join-Path $repo docs/performance/2026-12-06-parser-copy-text-rejected-a.csv)
 Assert-Phase8TraversalPublishedVerdict $r
 Write-Output "Parser copy text audit: $($r.cohorts) cohorts; accepted=$($r.optimization_accepted); CPU speedup claim=$($r.cpu_speedup_claim)"
}catch{Remove-Phase8EditCostCertificates $dirs -BestEffort;throw}
